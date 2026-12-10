const DB_NAME = 'borderpass_offline_vault';
const DB_VERSION = 1;
const STORE_DOCS = 'vehicle_docs';
const STORE_FILES = 'file_blobs';
const STORE_QUEUE = 'pending_uploads';

const LS_DOCS_PREFIX = 'documents_vault_v2_';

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
      // Month-year expiries remain valid through the last day of that month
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

const openVaultDB = () => {
  return new Promise((resolve, reject) => {
    if (typeof window === 'undefined' || !window.indexedDB) {
      reject(new Error('IndexedDB unavailable'));
      return;
    }
    const request = window.indexedDB.open(DB_NAME, DB_VERSION);
    request.onupgradeneeded = () => {
      const db = request.result;
      if (!db.objectStoreNames.contains(STORE_DOCS)) {
        db.createObjectStore(STORE_DOCS, { keyPath: 'vehicleNo' });
      }
      if (!db.objectStoreNames.contains(STORE_FILES)) {
        const fileStore = db.createObjectStore(STORE_FILES, { keyPath: 'cacheKey' });
        fileStore.createIndex('vehicleNo', 'vehicleNo', { unique: false });
      }
      if (!db.objectStoreNames.contains(STORE_QUEUE)) {
        const queueStore = db.createObjectStore(STORE_QUEUE, { keyPath: 'id', autoIncrement: true });
        queueStore.createIndex('vehicleNo', 'vehicleNo', { unique: false });
      }
    };
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error || new Error('Failed to open IndexedDB'));
  });
};

const runTx = async (storeName, mode, operation) => {
  const db = await openVaultDB();
  return new Promise((resolve, reject) => {
    const tx = db.transaction(storeName, mode);
    const store = tx.objectStore(storeName);
    const req = operation(store);

    tx.oncomplete = () => {
      db.close();
      resolve(req ? req.result : undefined);
    };
    tx.onerror = () => {
      db.close();
      reject(tx.error || new Error('IndexedDB transaction failed'));
    };
  });
};

export const saveCachedDocuments = async (vehicleNo, documents) => {
  const cleanVehicle = String(vehicleNo || '').trim();
  if (!cleanVehicle) return;

  const cleanDocs = (documents || []).map((doc) => ({
    ...doc,
    status: doc.expiry ? determineDocumentStatusClient(doc.expiry) : (doc.status || 'valid')
  }));

  try {
    localStorage.setItem(`${LS_DOCS_PREFIX}${cleanVehicle}`, JSON.stringify(cleanDocs));
    localStorage.setItem(`documents_${cleanVehicle}`, JSON.stringify(cleanDocs));
  } catch (e) {
    console.warn('localStorage cache write failed:', e);
  }

  try {
    await runTx(STORE_DOCS, 'readwrite', (store) =>
      store.put({
        vehicleNo: cleanVehicle,
        documents: cleanDocs,
        updatedAt: new Date().toISOString()
      })
    );
  } catch (e) {
    console.warn('IndexedDB document cache write failed:', e);
  }
};

export const getCachedDocuments = async (vehicleNo) => {
  const cleanVehicle = String(vehicleNo || '').trim();
  if (!cleanVehicle) return [];

  try {
    const record = await runTx(STORE_DOCS, 'readonly', (store) => store.get(cleanVehicle));
    if (record && Array.isArray(record.documents)) {
      return record.documents;
    }
  } catch (e) {
    console.warn('IndexedDB document read fallback to localStorage:', e);
  }

  try {
    const raw =
      localStorage.getItem(`${LS_DOCS_PREFIX}${cleanVehicle}`) ||
      localStorage.getItem(`documents_${cleanVehicle}`) ||
      localStorage.getItem(`wallet_${cleanVehicle}`);
    return raw ? JSON.parse(raw) : [];
  } catch {
    return [];
  }
};

export const saveCachedFileBlob = async (vehicleNo, docType, blob, fileName, mimeType) => {
  const cleanVehicle = String(vehicleNo || '').trim();
  if (!cleanVehicle || !docType || !blob) return;

  const cacheKey = `${cleanVehicle}::${normalizeDocKey(docType)}`;
  try {
    await runTx(STORE_FILES, 'readwrite', (store) =>
      store.put({
        cacheKey,
        vehicleNo: cleanVehicle,
        docType,
        blob,
        fileName: fileName || `${docType}.pdf`,
        mimeType: mimeType || blob.type || 'application/octet-stream',
        cachedAt: new Date().toISOString()
      })
    );
  } catch (e) {
    console.warn('IndexedDB file blob cache failed:', e);
  }
};

export const getCachedFileBlob = async (vehicleNo, docType) => {
  const cleanVehicle = String(vehicleNo || '').trim();
  if (!cleanVehicle || !docType) return null;

  const exactKey = `${cleanVehicle}::${normalizeDocKey(docType)}`;
  try {
    const exact = await runTx(STORE_FILES, 'readonly', (store) => store.get(exactKey));
    if (exact && exact.blob) return exact;

    const allForVehicle = await runTx(STORE_FILES, 'readonly', (store) => {
      const idx = store.index('vehicleNo');
      return idx.getAll(cleanVehicle);
    });
    const firstWord = normalizeDocKey(docType).split(' ')[0];
    return (allForVehicle || []).find((entry) =>
      normalizeDocKey(entry.docType).includes(firstWord)
    ) || null;
  } catch (e) {
    console.warn('IndexedDB file blob read failed:', e);
    return null;
  }
};

export const listCachedDocKeys = async (vehicleNo) => {
  const cleanVehicle = String(vehicleNo || '').trim();
  if (!cleanVehicle) return new Set();

  try {
    const entries = await runTx(STORE_FILES, 'readonly', (store) => {
      const idx = store.index('vehicleNo');
      return idx.getAll(cleanVehicle);
    });
    return new Set((entries || []).map((entry) => normalizeDocKey(entry.docType)));
  } catch {
    return new Set();
  }
};

export const getPendingUploads = async (vehicleNo = null) => {
  try {
    const items = await runTx(STORE_QUEUE, 'readonly', (store) => {
      if (vehicleNo) {
        return store.index('vehicleNo').getAll(String(vehicleNo).trim());
      }
      return store.getAll();
    });
    return Array.isArray(items) ? items : [];
  } catch (e) {
    console.warn('Failed reading pending offline uploads:', e);
    return [];
  }
};

export const removePendingUpload = async (id) => {
  try {
    await runTx(STORE_QUEUE, 'readwrite', (store) => store.delete(id));
  } catch (e) {
    console.warn('Failed removing synced offline upload:', e);
  }
};

export const queueOfflineUpload = async ({ vehicleNo, docType, expiryDate, fromDate = null, file = null }) => {
  const cleanVehicle = String(vehicleNo || '').trim();
  const payload = {
    vehicleNo: cleanVehicle,
    docType,
    expiryDate,
    fromDate: fromDate || null,
    fileBlob: file || null,
    fileName: file?.name || null,
    mimeType: file?.type || null,
    createdAt: new Date().toISOString()
  };

  if (file) {
    await saveCachedFileBlob(cleanVehicle, docType, file, file.name, file.type);
  }

  await runTx(STORE_QUEUE, 'readwrite', (store) => store.add(payload));

  const existing = await getCachedDocuments(cleanVehicle);
  const status = determineDocumentStatusClient(expiryDate);
  const targetKey = normalizeDocKey(docType);
  const optimisticDoc = {
    name: docType,
    type: docType,
    from_date: fromDate || null,
    expiry: expiryDate,
    status,
    admin_status: 'pending',
    file_path: file ? `offline-vault://${file.name}` : null,
    pendingSync: true,
    localCached: true
  };

  const filtered = existing.filter((d) => normalizeDocKey(d.name || d.type) !== targetKey);
  await saveCachedDocuments(cleanVehicle, [...filtered, optimisticDoc]);

  return optimisticDoc;
};

export const getMergedOfflineDocuments = async (vehicleNo, serverDocuments = null) => {
  const cleanVehicle = String(vehicleNo || '').trim();
  const baseDocs = Array.isArray(serverDocuments)
    ? serverDocuments
    : await getCachedDocuments(cleanVehicle);

  const [pending, cachedKeys] = await Promise.all([
    getPendingUploads(cleanVehicle),
    listCachedDocKeys(cleanVehicle)
  ]);

  const byKey = new Map();
  for (const doc of baseDocs) {
    const key = normalizeDocKey(doc.name || doc.type);
    const recalculatedStatus = doc.expiry ? determineDocumentStatusClient(doc.expiry) : (doc.status || 'valid');
    byKey.set(key, {
      ...doc,
      status: recalculatedStatus,
      localCached: cachedKeys.has(key) || Boolean(doc.localCached)
    });
  }

  for (const item of pending) {
    const key = normalizeDocKey(item.docType);
    const existing = byKey.get(key);
    byKey.set(key, {
      ...(existing || {}),
      name: item.docType,
      type: item.docType,
      from_date: item.fromDate || existing?.from_date || null,
      expiry: item.expiryDate,
      status: determineDocumentStatusClient(item.expiryDate),
      admin_status: 'pending',
      file_path: item.fileName ? `offline-vault://${item.fileName}` : existing?.file_path || null,
      pendingSync: true,
      localCached: Boolean(item.fileBlob) || cachedKeys.has(key)
    });
  }

  return {
    documents: Array.from(byKey.values()),
    pendingSyncCount: pending.length
  };
};

export const cacheServerFilesForVehicle = async (vehicleNo, documents, fileUrlBuilder) => {
  if (!navigator.onLine || !Array.isArray(documents)) return;
  const cachedKeys = await listCachedDocKeys(vehicleNo);

  await Promise.all(
    documents.map(async (doc) => {
      if (!doc.id || !doc.file_path) return;
      const docType = doc.name || doc.type;
      const key = normalizeDocKey(docType);
      if (cachedKeys.has(key)) return;

      try {
        const res = await fetch(fileUrlBuilder(doc.id));
        if (!res.ok) return;
        const blob = await res.blob();
        const fileName = String(doc.file_path).split(/[/\\]/).pop() || `${docType}`;
        await saveCachedFileBlob(vehicleNo, docType, blob, fileName, blob.type);
      } catch {
        // Ignore single-file background cache failures
      }
    })
  );
};

export const syncPendingUploads = async (vehicleNo, uploadToServerFn) => {
  if (!navigator.onLine) {
    const pending = await getPendingUploads(vehicleNo);
    return { synced: 0, failed: 0, remaining: pending.length };
  }

  const pending = await getPendingUploads(vehicleNo);
  let synced = 0;
  let failed = 0;

  for (const item of pending) {
    try {
      let fileToSend = null;
      if (item.fileBlob) {
        fileToSend = new File([item.fileBlob], item.fileName || 'certificate.pdf', {
          type: item.mimeType || item.fileBlob.type || 'application/octet-stream'
        });
      }
      const res = await uploadToServerFn(
        item.vehicleNo,
        item.docType,
        item.expiryDate,
        fileToSend,
        item.fromDate
      );
      if (res && res.status === 'success') {
        await removePendingUpload(item.id);
        synced += 1;
      } else {
        failed += 1;
      }
    } catch {
      failed += 1;
    }
  }

  const remaining = (await getPendingUploads(vehicleNo)).length;
  return { synced, failed, remaining };
};
