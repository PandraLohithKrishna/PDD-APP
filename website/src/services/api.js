import {
  saveCachedDocuments,
  getMergedOfflineDocuments,
  clearOfflineDocVault,
  syncPendingUploads
} from '../utils/offlineDocVault';

const LOCAL_API_URL = '/api';
const PRODUCTION_API_URL = 'https://borderpass-backend.onrender.com/api';

const isProduction = typeof window !== 'undefined' && window.location.hostname.includes('netlify.app');
const API_BASE_URL = isProduction ? PRODUCTION_API_URL : LOCAL_API_URL;

// Authentication uses server-issued HttpOnly, SameSite=Lax cookies (`bp_session`) sent via
// `credentials: 'include'`. No auth tokens or passwords are stored in browser JS storage.
const fetchWithTimeout = async (url, options = {}, timeout = 45000) => {
  const controller = new AbortController();
  const id = setTimeout(() => controller.abort(), timeout);
  try {
    const response = await fetch(url, {
      credentials: 'include',
      ...options,
      signal: controller.signal
    });
    clearTimeout(id);
    return response;
  } catch (e) {
    clearTimeout(id);
    throw e;
  }
};

export const getSessionMe = async () => {
  try {
    const response = await fetchWithTimeout(`${API_BASE_URL}/auth/me`, {}, 8000);
    if (!response.ok) return { authenticated: false, session: null };
    return await response.json();
  } catch {
    return { authenticated: false, session: null };
  }
};

export const apiLogout = async () => {
  try {
    await fetchWithTimeout(`${API_BASE_URL}/auth/logout`, { method: 'POST' }, 5000);
  } catch {
    // Proceed with client state & metadata cleanup even if backend is unreachable
  }
  clearOfflineDocVault();
};

export const clearAllAuthTokens = () => {
  clearOfflineDocVault();
};

export const getCompliance = async (vehicleNo) => {
  try {
    const response = await fetchWithTimeout(`${API_BASE_URL}/compliance/${encodeURIComponent(vehicleNo)}`);
    if (!response.ok) throw new Error('Request failed');
    const data = await response.json();
    localStorage.setItem(`dashboard_${vehicleNo}`, JSON.stringify(data));
    return data;
  } catch {
    const cached = localStorage.getItem(`dashboard_${vehicleNo}`);
    return cached ? JSON.parse(cached) : { status: 'error' };
  }
};

export const issueQrPass = async (vehicleNo) => {
  try {
    const response = await fetchWithTimeout(`${API_BASE_URL}/qr/issue/${encodeURIComponent(vehicleNo)}`, {
      method: 'POST',
    });
    return await response.json();
  } catch {
    return { status: 'error', error: 'Could not issue single-use QR pass.' };
  }
};

export const verifyCheckpostPass = async (vehicleNo, passToken = '') => {
  try {
    const q = passToken ? `?token=${encodeURIComponent(passToken)}` : '';
    const response = await fetchWithTimeout(`${API_BASE_URL}/checkpost/verify/${encodeURIComponent(vehicleNo)}${q}`);
    return await response.json();
  } catch {
    return { status: 'error', error: 'Checkpost verification failed.' };
  }
};

export const getDocumentFileUrl = (docId) => `${API_BASE_URL}/documents/file/${docId}`;

export const fetchDocumentFile = async (docId) => {
  return await fetchWithTimeout(getDocumentFileUrl(docId));
};

export const getNetworkInfo = async () => {
  try {
    const response = await fetchWithTimeout(`${API_BASE_URL}/network-info`, {}, 3000);
    if (!response.ok) return null;
    return await response.json();
  } catch {
    return null;
  }
};

export const getDocuments = async (vehicleNo) => {
  if (typeof navigator !== 'undefined' && !navigator.onLine) {
    const merged = await getMergedOfflineDocuments(vehicleNo);
    return {
      status: 'success',
      source: 'offline_metadata',
      offline: true,
      documents: merged.documents,
      pendingSyncCount: 0
    };
  }

  try {
    const response = await fetchWithTimeout(`${API_BASE_URL}/documents/${encodeURIComponent(vehicleNo)}`, {}, 8000);
    if (!response.ok) throw new Error('Request failed');
    const data = await response.json();
    const serverDocs = data.documents || [];
    await saveCachedDocuments(vehicleNo, serverDocs);
    return {
      ...data,
      offline: false,
      documents: serverDocs,
      pendingSyncCount: 0
    };
  } catch {
    const merged = await getMergedOfflineDocuments(vehicleNo);
    return {
      status: 'success',
      source: 'offline_metadata',
      offline: true,
      documents: merged.documents,
      pendingSyncCount: 0
    };
  }
};

export const getWallet = getDocuments;

export const analyzeRoute = async (start, destination, vehicleNo, truckType = 'Heavy Wheeler') => {
  try {
    const response = await fetchWithTimeout(`${API_BASE_URL}/route/analyze`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ start, destination, vehicleNo, truckType }),
    });
    return await response.json();
  } catch {
    return { status: 'error' };
  }
};

export const startJourney = async (vehicleNo, start, destination) => {
  try {
    const response = await fetchWithTimeout(`${API_BASE_URL}/trips/start`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ vehicleNo, start, destination }),
    });
    return await response.json();
  } catch {
    return { status: 'error' };
  }
};

export const getVehicles = async () => {
  try {
    const response = await fetchWithTimeout(`${API_BASE_URL}/vehicles`);
    return await response.json();
  } catch {
    return { status: 'success', vehicles: [] };
  }
};

export const registerVehicle = async (name, phone, vehicleNo, type) => {
  const response = await fetchWithTimeout(`${API_BASE_URL}/vehicles`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ name, phone, vehicleNo, type }),
  });
  return await response.json();
};

export const extractDocumentDates = async (file) => {
  try {
    const formData = new FormData();
    formData.append('file', file);
    const response = await fetchWithTimeout(`${API_BASE_URL}/documents/extract-dates`, {
      method: 'POST',
      body: formData,
    });
    return await response.json();
  } catch (error) {
    return { status: 'error', error: error.message };
  }
};

export const uploadDocument = async (vehicleNo, docType, expiryDate, file, fromDate = null) => {
  if (typeof navigator !== 'undefined' && !navigator.onLine) {
    return {
      status: 'error',
      error: 'Upload requires an active connection. Document files are not stored unencrypted in offline browser storage.'
    };
  }

  try {
    const formData = new FormData();
    formData.append('vehicleNo', vehicleNo);
    formData.append('docType', docType);
    if (expiryDate) formData.append('expiryDate', expiryDate);
    if (fromDate) formData.append('fromDate', fromDate);
    if (file) formData.append('file', file);
    const response = await fetchWithTimeout(`${API_BASE_URL}/documents/upload`, {
      method: 'POST',
      body: formData,
    }, 15000);
    const data = await response.json();
    if (!response.ok) {
      return { status: 'error', error: data.error || 'Upload failed.' };
    }
    return data;
  } catch (error) {
    return { status: 'error', error: error.message || 'Upload failed.' };
  }
};

export const syncOfflineDocuments = async (vehicleNo) => {
  return await syncPendingUploads(vehicleNo);
};

export const verifyDriverFace = async (scannedVehicle, scannedPerson) => {
  try {
    const response = await fetchWithTimeout(`${API_BASE_URL}/driver/verify-face`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ scannedVehicle, scannedPerson }),
    });
    return await response.json();
  } catch {
    return { status: 'error', message: 'Driver verification check failed or server unreachable.' };
  }
};

export const apiLogin = async (phone, password, vehicleNo) => {
  try {
    const response = await fetchWithTimeout(`${API_BASE_URL}/auth/login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ phone, password, vehicleNo }),
    });
    const data = await response.json();
    if (!response.ok) {
      throw new Error(data.error || 'Login failed');
    }
    return data;
  } catch (error) {
    if (error.name === 'AbortError' || error.message.includes('fetch')) {
      throw new Error('Could not reach backend server. Check your connection and try again.', { cause: error });
    }
    throw error;
  }
};

export const apiSignup = async (userData) => {
  try {
    const response = await fetchWithTimeout(`${API_BASE_URL}/auth/signup`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(userData),
    });

    const data = await response.json();
    if (!response.ok) {
      throw new Error(data.error || 'Signup failed');
    }
    return data;
  } catch (error) {
    if (error.name === 'AbortError' || error.message.includes('fetch')) {
      throw new Error('Could not reach BorderPass backend server. Check your connection.', { cause: error });
    }
    throw error;
  }
};

export const requestPasswordReset = async (phone) => {
  try {
    const response = await fetchWithTimeout(`${API_BASE_URL}/auth/reset-password`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ phone }),
    });
    const data = await response.json();
    return { ok: response.ok, statusCode: response.status, ...data };
  } catch {
    return {
      ok: false,
      error: 'Automated password reset is unavailable because no SMS/OTP provider is configured.'
    };
  }
};

export const getWalletBalance = async (vehicleNo) => {
  try {
    const response = await fetchWithTimeout(`${API_BASE_URL}/wallet/balance/${encodeURIComponent(vehicleNo)}`);
    if (!response.ok) throw new Error('Request failed');
    return await response.json();
  } catch {
    return { status: 'error' };
  }
};

export const topupWallet = async (vehicleNo, amount, idempotencyKey = '') => {
  const response = await fetchWithTimeout(`${API_BASE_URL}/wallet/demo-credit`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ vehicleNo, amount, ...(idempotencyKey ? { idempotencyKey } : {}) }),
  });
  return await response.json();
};

export const deductToll = async (vehicleNo, amount, location, idempotencyKey = '') => {
  const response = await fetchWithTimeout(`${API_BASE_URL}/toll/deduct`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ vehicleNo, amount, location, ...(idempotencyKey ? { idempotencyKey } : {}) }),
  });
  return await response.json();
};

export const adminLogin = async (username, password) => {
  const response = await fetchWithTimeout(`${API_BASE_URL}/admin/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ username, password }),
  });
  const data = await response.json();
  return { ok: response.ok, statusCode: response.status, ...data };
};

export const getAdminDashboardStats = async () => {
  try {
    const response = await fetchWithTimeout(`${API_BASE_URL}/admin/dashboard/stats`);
    if (!response.ok) return { status: 'error', statusCode: response.status };
    return await response.json();
  } catch {
    return { status: 'error' };
  }
};

export const getAdminVehicles = async () => {
  try {
    const response = await fetchWithTimeout(`${API_BASE_URL}/admin/vehicles/all`);
    if (!response.ok) return { status: 'error', statusCode: response.status, vehicles: [] };
    return await response.json();
  } catch {
    return { status: 'error', vehicles: [] };
  }
};

export const adminVehicleAction = async (vehicleNo, action, adminName, remarks = '') => {
  const response = await fetchWithTimeout(
    `${API_BASE_URL}/admin/vehicles/${encodeURIComponent(vehicleNo)}/action`,
    {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        action,
        adminName,
        ...(remarks && remarks.trim() ? { remarks: remarks.trim(), rejectionReason: remarks.trim() } : {})
      }),
    }
  );
  const data = await response.json();
  return { ok: response.ok, statusCode: response.status, ...data };
};

export const getAdminTaxRates = async () => {
  try {
    const response = await fetchWithTimeout(`${API_BASE_URL}/admin/tax-rates`);
    if (!response.ok) return { status: 'error', rates: [] };
    return await response.json();
  } catch {
    return { status: 'error', rates: [] };
  }
};

export const updateAdminTaxRate = async ({ state_name, vehicle_type, tax_amount, adminName }) => {
  const response = await fetchWithTimeout(`${API_BASE_URL}/admin/tax-rates`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ state_name, vehicle_type, tax_amount, adminName }),
  });
  const data = await response.json();
  return { ok: response.ok, statusCode: response.status, ...data };
};

export const getAdminAuditLogs = async () => {
  try {
    const response = await fetchWithTimeout(`${API_BASE_URL}/admin/audit-logs`);
    if (!response.ok) return { status: 'error', logs: [] };
    return await response.json();
  } catch {
    return { status: 'error', logs: [] };
  }
};

export const getAdminDocuments = async () => {
  try {
    const response = await fetchWithTimeout(`${API_BASE_URL}/admin/documents`);
    if (!response.ok) return { status: 'error', statusCode: response.status, documents: [] };
    return await response.json();
  } catch {
    return { status: 'error', documents: [] };
  }
};

export const reviewAdminDocument = async (docId, action, rejectionReason = '', adminName = '') => {
  try {
    const response = await fetchWithTimeout(`${API_BASE_URL}/admin/documents/${docId}/action`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ action, rejectionReason, ...(adminName ? { adminName } : {}) }),
    });
    const data = await response.json();
    return { ok: response.ok, statusCode: response.status, ...data };
  } catch (error) {
    return { ok: false, status: 'error', message: error.message };
  }
};

export const getTransitHistory = async (vehicleNo) => {
  try {
    const response = await fetchWithTimeout(`${API_BASE_URL}/trips/${encodeURIComponent(vehicleNo)}`);
    if (!response.ok) throw new Error('Request failed');
    return await response.json();
  } catch {
    return { status: 'success', trips: [] };
  }
};

export const getTaxAnalytics = async (vehicleNo) => {
  try {
    const response = await fetchWithTimeout(`${API_BASE_URL}/analytics/tax/${encodeURIComponent(vehicleNo)}`);
    if (!response.ok) throw new Error('Request failed');
    return await response.json();
  } catch {
    return { status: 'error', analytics: [] };
  }
};

export const getStateTaxDatasetUrl = () => `${API_BASE_URL}/tax-rates/dataset`;
