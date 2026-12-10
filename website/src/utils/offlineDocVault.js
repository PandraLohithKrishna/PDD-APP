const LS_DOCS_PREFIX = 'bp_doc_metadata_v1_';
const LEGACY_IDB_NAME = 'borderpass_offline_vault';

export const normalizeDocKey = (docType) => String(docType || '').trim().toLowerCase();

export const determineDocumentStatusClient = (expiryDateStr) => {
  if (!expiryDateStr) return 'valid';
  const raw = String(expiryDateStr).trim();
  const lower = raw.toLowerCase();
  if (lower.includes('not uploaded') || lower.includes('expired') || lower.includes('invalid')) {
    return 'expired';
  }
  let expDate = null;

  const ymd = raw.match(/^(\d{4})-(\d{2})-(\d{2})/);
  const dmy = raw.match(/^(\d{1,2})[/\-.](\d{1,2})[/\-.](\d{4})$/);
  const monYear = raw.match(/^(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\s+(\d{4})$/i);
  if (ymd) {
    expDate = new Date(Number(ymd[1]), Number(ymd[2]) - 1, Number(ymd[3]));
  } else if (dmy) {
    expDate = new Date(Number(dmy[3]), Number(dmy[2]) - 1, Number(dmy[1]));
  } else if (monYear) {
    const parsedMonth = new Date(`${monYear[1]} 1, ${monYear[2]}`);
    if (!Number.isNaN(parsedMonth.getTime())) {
      expDate = new Date(parsedMonth.getFullYear(), parsedMonth.getMonth() + 1, 0);
    }
  } else {
    const parsed = new Date(raw);
    if (!Number.isNaN(parsed.getTime())) {
      expDate = new Date(parsed.getFullYear(), parsed.getMonth(), parsed.getDate());
    }
  }

  if (!expDate || Number.isNaN(expDate.getTime())) {
    if (lower.includes('soon') || lower.includes('day') || lower.includes('week')) return 'expiring';
    return 'valid';
  }

  const now = new Date();
  const today = new Date(now.getFullYear(), now.getMonth(), now.getDate());
  const thirtyDaysLater = new Date(today);
  thirtyDaysLater.setDate(today.getDate() + 30);

  if (expDate < today) return 'expired';
  if (expDate <= thirtyDaysLater) return 'expiring';
  return 'valid';
};

const scrubMetadata = (docs) =>
  (Array.isArray(docs) ? docs : []).map((d) => ({
    name: d.name || d.type || 'Certificate',
    type: d.type || d.name || 'Certificate',
    status: d.status || determineDocumentStatusClient(d.expiry),
    expiry: d.expiry || 'Not Uploaded',
    admin_status: d.admin_status || 'pending',
    // Explicitly strip file paths and certificate numbers from browser metadata cache
  }));

// Purge any legacy unencrypted IndexedDB file blobs on load or logout.
export const purgeLegacyBrowserFileCache = () => {
  try {
    if (typeof window !== 'undefined' && window.indexedDB) {
      window.indexedDB.deleteDatabase(LEGACY_IDB_NAME);
    }
  } catch {
    // Ignore browser storage restrictions
  }
};

export const clearOfflineDocVault = () => {
  purgeLegacyBrowserFileCache();
  try {
    if (typeof window !== 'undefined' && window.localStorage) {
      Object.keys(window.localStorage).forEach((k) => {
        if (k.startsWith(LS_DOCS_PREFIX) || k.startsWith('documents_vault_')) {
          window.localStorage.removeItem(k);
        }
      });
    }
  } catch {
    // Ignore storage cleanup errors
  }
};

export const saveCachedDocuments = async (vehicleNo, documents) => {
  purgeLegacyBrowserFileCache();
  const cleanVehicle = String(vehicleNo || '').trim().toUpperCase();
  if (!cleanVehicle) return;
  try {
    window.localStorage.setItem(
      `${LS_DOCS_PREFIX}${cleanVehicle}`,
      JSON.stringify(scrubMetadata(documents))
    );
  } catch {
    // Ignore quota errors
  }
};

export const getMergedOfflineDocuments = async (vehicleNo, serverDocuments = null) => {
  const cleanVehicle = String(vehicleNo || '').trim().toUpperCase();
  if (Array.isArray(serverDocuments)) {
    return {
      documents: serverDocuments,
      pendingSyncCount: 0,
    };
  }
  try {
    const raw = window.localStorage.getItem(`${LS_DOCS_PREFIX}${cleanVehicle}`);
    const parsed = raw ? JSON.parse(raw) : [];
    return {
      documents: Array.isArray(parsed) ? parsed : [],
      pendingSyncCount: 0,
    };
  } catch {
    return { documents: [], pendingSyncCount: 0 };
  }
};

// Document binary files are never cached unencrypted in browser storage.
export const saveCachedFileBlob = async () => {};
export const getCachedFileBlob = async () => null;
export const queueOfflineUpload = async () => {};
export const cacheServerFilesForVehicle = async () => {};
export const syncPendingUploads = async () => ({ synced: 0, failed: 0, remaining: 0 });
