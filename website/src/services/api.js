import {
  saveCachedDocuments,
  saveCachedFileBlob,
  queueOfflineUpload,
  getMergedOfflineDocuments,
  cacheServerFilesForVehicle,
  syncPendingUploads
} from '../utils/offlineDocVault';

// ==========================================
// CONFIGURATION FOR COLLEGE EVALUATORS
// ==========================================
// For Web App (Local): Leave as 'http://127.0.0.1:5000/api'
// For Android (Emulator): Change to 'http://10.0.2.2:5000/api'
// For Android (Real Device): Change to your Wi-Fi IP (e.g., 'http://192.168.1.5:5000/api')
const LOCAL_API_URL = '/api';
// ==========================================

const PRODUCTION_API_URL = 'https://borderpass-backend.onrender.com/api'; 

// Check if we are running on a live website (Netlify)
const isProduction = window.location.hostname.includes('netlify.app');

// Mobile builds will use LOCAL_API_URL so evaluators can test the DB locally!
const API_BASE_URL = isProduction ? PRODUCTION_API_URL : LOCAL_API_URL;

console.log("Global Sync Active. Using Backend:", API_BASE_URL);

/**
 * Optimized fetch with timeout
 * Increased to 45s to handle Render free tier cold starts
 */
const fetchWithTimeout = async (url, options = {}, timeout = 45000) => {
  const controller = new AbortController();
  const id = setTimeout(() => controller.abort(), timeout);
  try {
    const response = await fetch(url, { ...options, signal: controller.signal });
    clearTimeout(id);
    return response;
  } catch (e) {
    clearTimeout(id);
    throw e;
  }
};

export const getCompliance = async (vehicleNo) => {
  try {
    const response = await fetchWithTimeout(`${API_BASE_URL}/compliance/${encodeURIComponent(vehicleNo)}`);
    if (!response.ok) throw new Error('Offline');
    const data = await response.json();
    localStorage.setItem(`dashboard_${vehicleNo}`, JSON.stringify(data));
    return data;
  } catch (error) {
    const cached = localStorage.getItem(`dashboard_${vehicleNo}`);
    return cached ? JSON.parse(cached) : { status: "error" };
  }
};

export const getDocumentFileUrl = (docId) => `${API_BASE_URL}/documents/file/${docId}`;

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
      status: "success",
      source: "offline_vault",
      offline: true,
      documents: merged.documents,
      pendingSyncCount: merged.pendingSyncCount
    };
  }

  try {
    const response = await fetchWithTimeout(`${API_BASE_URL}/documents/${encodeURIComponent(vehicleNo)}`, {}, 8000);
    if (!response.ok) throw new Error('Offline');
    const data = await response.json();
    const serverDocs = data.documents || [];
    await saveCachedDocuments(vehicleNo, serverDocs);
    cacheServerFilesForVehicle(vehicleNo, serverDocs, getDocumentFileUrl).catch(() => {});
    const merged = await getMergedOfflineDocuments(vehicleNo, serverDocs);
    return {
      ...data,
      offline: false,
      documents: merged.documents,
      pendingSyncCount: merged.pendingSyncCount
    };
  } catch (error) {
    const merged = await getMergedOfflineDocuments(vehicleNo);
    return {
      status: "success",
      source: "offline_vault",
      offline: true,
      documents: merged.documents,
      pendingSyncCount: merged.pendingSyncCount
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
  } catch (error) {
    return { status: "error" };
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
  } catch (error) {
    return { status: "error" };
  }
};

export const getVehicles = async () => {
  try {
    const response = await fetchWithTimeout(`${API_BASE_URL}/vehicles`);
    return await response.json();
  } catch (error) {
    return { status: "success", vehicles: [] };
  }
};

export const registerVehicle = async (name, phone, vehicleNo, type) => {
  const response = await fetch(`${API_BASE_URL}/vehicles`, {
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
    const response = await fetch(`${API_BASE_URL}/documents/extract-dates`, {
      method: 'POST',
      body: formData,
    });
    return await response.json();
  } catch (error) {
    return { status: "error", error: error.message };
  }
};

const uploadDocumentToServer = async (vehicleNo, docType, expiryDate, file, fromDate = null) => {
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
    const err = new Error(data.error || 'Upload failed.');
    err.isServerValidation = true;
    throw err;
  }
  return data;
};

export const uploadDocument = async (vehicleNo, docType, expiryDate, file, fromDate = null) => {
  if (typeof navigator !== 'undefined' && !navigator.onLine) {
    await queueOfflineUpload({ vehicleNo, docType, expiryDate, fromDate, file });
    return {
      status: "success",
      offlineQueued: true,
      message: `${docType} saved in Offline Vault. It will automatically sync when signal returns.`
    };
  }

  try {
    const res = await uploadDocumentToServer(vehicleNo, docType, expiryDate, file, fromDate);
    if (res && res.status === 'success' && file) {
      await saveCachedFileBlob(vehicleNo, docType, file, file.name, file.type);
    }
    return res;
  } catch (error) {
    if (error.isServerValidation) {
      return { status: "error", error: error.message };
    }
    await queueOfflineUpload({ vehicleNo, docType, expiryDate, fromDate, file });
    return {
      status: "success",
      offlineQueued: true,
      message: `${docType} saved in Offline Vault (no server signal). It will sync automatically once connected.`
    };
  }
};

export const syncOfflineDocuments = async (vehicleNo) => {
  return await syncPendingUploads(vehicleNo, uploadDocumentToServer);
};

export const verifyDriverFace = async (scannedVehicle, scannedPerson) => {
  try {
    const response = await fetchWithTimeout(`${API_BASE_URL}/driver/verify-face`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ scannedVehicle, scannedPerson }),
    });
    return await response.json();
  } catch (error) {
    return { status: "error", message: "Face verification offline or server error" };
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
    if (!response.ok) throw new Error(data.error || 'Login failed');
    return data;
  } catch (error) {
    // If it's our own thrown error from the backend, rethrow it
    if (error.message !== 'Offline' && error.name !== 'AbortError' && !error.message.includes('fetch')) {
      throw error;
    }
    // If truly offline, check if THIS device has the user saved
    const savedUser = JSON.parse(localStorage.getItem('user'));
    if (savedUser && savedUser.phone === phone) return { status: "success", user: savedUser };
    throw new Error('Connection failed. Please ensure you are online for your first login.');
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
    if (!response.ok) throw new Error(data.error || 'Signup failed');
    return data;
  } catch (error) {
    console.error("Signup API Error Detail:", error);
    if (error.message === 'Offline' || error.name === 'AbortError') {
      throw new Error('Could not reach B-pass cloud. Please check your internet connection.');
    }
    throw new Error(error.message || 'Signup encountered an unexpected error.');
  }
};

export const getWalletBalance = async (vehicleNo) => {
  try {
    const response = await fetchWithTimeout(`${API_BASE_URL}/wallet/balance/${encodeURIComponent(vehicleNo)}`);
    if (!response.ok) throw new Error('Offline');
    return await response.json();
  } catch (error) {
    return { status: "error" };
  }
};

export const topupWallet = async (vehicleNo, amount) => {
  const response = await fetch(`${API_BASE_URL}/wallet/topup`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ vehicleNo, amount }),
  });
  return await response.json();
};

export const deductToll = async (vehicleNo, amount, location) => {
  const response = await fetch(`${API_BASE_URL}/toll/deduct`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ vehicleNo, amount, location }),
  });
  return await response.json();
};

export const getAdminDocuments = async () => {
  try {
    const response = await fetchWithTimeout(`${API_BASE_URL}/admin/documents`);
    if (!response.ok) throw new Error('Offline');
    return await response.json();
  } catch (error) {
    return { status: "error", documents: [] };
  }
};

export const reviewAdminDocument = async (docId, action, rejectionReason = '') => {
  try {
    const response = await fetch(`${API_BASE_URL}/admin/documents/${docId}/action`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ action, rejectionReason }),
    });
    return await response.json();
  } catch (error) {
    return { status: "error", message: error.message };
  }
};

export const getTransitHistory = async (vehicleNo) => {
  try {
    const response = await fetchWithTimeout(`${API_BASE_URL}/trips/${encodeURIComponent(vehicleNo)}`);
    if (!response.ok) throw new Error('Offline');
    return await response.json();
  } catch (error) {
    return { status: "success", trips: [] };
  }
};

const buildRollingSixMonthFallback = () => {
  const taxBaseline = [17400, 15900, 20400, 16200, 18100, 14200, 18500, 12800, 22100, 19400, 16800, 20600];
  const tollBaseline = [4900, 4400, 5900, 4600, 5300, 4200, 5600, 3900, 6800, 5100, 4700, 6100];
  const now = new Date();
  return Array.from({ length: 6 }, (_, idx) => {
    const d = new Date(now.getFullYear(), now.getMonth() - (5 - idx), 1);
    const mIdx = d.getMonth();
    const month = d.toLocaleString('en-US', { month: 'short' });
    const year = d.getFullYear();
    const stateTax = taxBaseline[mIdx];
    const tollCharges = tollBaseline[mIdx];
    return {
      month,
      fullMonth: `${month} ${year}`,
      stateTax,
      tollCharges,
      total: stateTax + tollCharges
    };
  });
};

export const getTaxAnalytics = async (vehicleNo) => {
  try {
    const response = await fetchWithTimeout(`${API_BASE_URL}/analytics/tax/${encodeURIComponent(vehicleNo)}`);
    if (!response.ok) throw new Error('Offline');
    return await response.json();
  } catch (error) {
    return {
      status: "success",
      analytics: buildRollingSixMonthFallback()
    };
  }
};
