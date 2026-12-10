import { extractDocumentDates } from '../services/api';

/**
 * Normalizes date string into YYYY-MM-DD for HTML input[type="date"]
 */
export const normalizeDateString = (str) => {
  if (!str) return null;
  const s = str.trim();
  const parts = s.split(/[/\-\.]/);
  if (parts.length === 3) {
    if (parts[0].length <= 2 && parts[2].length === 4) {
      const day = parts[0].padStart(2, '0');
      const month = parts[1].padStart(2, '0');
      const year = parts[2];
      return `${year}-${month}-${day}`;
    } else if (parts[0].length === 4) {
      const year = parts[0];
      const month = parts[1].padStart(2, '0');
      const day = parts[2].padStart(2, '0');
      return `${year}-${month}-${day}`;
    }
  }
  return s;
};

/**
 * Extracts from and to dates from raw OCR text using regex patterns
 */
export const parseDatesFromText = (text) => {
  if (!text) return { fromDate: null, toDate: null };

  const clean = text.replace(/[ \t]+/g, ' ');

  // Look for From patterns (Registration date, Policy start, Issue date)
  const fromRegex = /(?:Valid\s+From|Policy\s+Start|Date\s+of\s+(?:Issue|Registration|Test|Effect)|Registered\s+On|Issued\s+On|Start\s+Date|From\s*:)\s*[:\-]?\s*([0-9]{1,2}[/\-\.][0-9]{1,2}[/\-\.][0-9]{2,4}|[0-9]{4}[/\-\.][0-9]{1,2}[/\-\.][0-9]{1,2})/i;
  
  // Look for To / Expiry patterns (Valid until, Policy expiry, Expiration date)
  const toRegex = /(?:Valid\s+(?:Until|Upto|To|Till)|Registration\s+Valid\s+Until|Policy\s+Expiry|Expiry\s+Date|Expires\s+On|Permit\s+Upto|Valid\s+Through|To\s*:)\s*[:\-]?\s*([0-9]{1,2}[/\-\.][0-9]{1,2}[/\-\.][0-9]{2,4}|[0-9]{4}[/\-\.][0-9]{1,2}[/\-\.][0-9]{1,2})/i;

  const mFrom = clean.match(fromRegex);
  const mTo = clean.match(toRegex);

  let fromDate = mFrom ? normalizeDateString(mFrom[1]) : null;
  let toDate = mTo ? normalizeDateString(mTo[1]) : null;

  // General fallback: collect all date sequences
  if (!fromDate || !toDate) {
    const all = clean.match(/\b([0-9]{1,2}[/\-\.][0-9]{1,2}[/\-\.][0-9]{4}|[0-9]{4}[/\-\.][0-9]{1,2}[/\-\.][0-9]{1,2})\b/g);
    if (all && all.length > 0) {
      if (!fromDate) fromDate = normalizeDateString(all[0]);
      if (!toDate) {
        if (all.length >= 2) toDate = normalizeDateString(all[all.length - 1]);
        else if (all[0] !== fromDate) toDate = normalizeDateString(all[0]);
      }
    }
  }

  return { fromDate, toDate };
};

/**
 * Scan document file (PDF or Image) to extract validity dates automatically
 */
export const scanDocumentForDates = async (file) => {
  if (!file) return { fromDate: null, toDate: null, documentStatus: null };

  // 1. Try server-side parser first when online (high precision for digital PDF certificates)
  if (typeof navigator === 'undefined' || navigator.onLine) {
    try {
      const res = await extractDocumentDates(file);
      if (res && res.status === 'success' && (res.toDate || res.fromDate)) {
        return {
          fromDate: res.fromDate,
          toDate: res.toDate,
          documentStatus: res.documentStatus,
          source: 'server_pdf'
        };
      }
    } catch (err) {
      console.warn("Server date extraction skipped/failed, trying client OCR", err);
    }
  }

  // 2. Client-side OCR for images or fallback scanned files
  if (file.type && file.type.startsWith('image/')) {
    try {
      const { createWorker } = await import('tesseract.js');
      const worker = await createWorker('eng');
      const ret = await worker.recognize(file);
      await worker.terminate();
      
      const parsed = parseDatesFromText(ret.data.text || '');
      return {
        fromDate: parsed.fromDate,
        toDate: parsed.toDate,
        documentStatus: null,
        source: 'client_ocr'
      };
    } catch (e) {
      console.warn("Client Tesseract OCR failed:", e);
    }
  }

  return {
    fromDate: null,
    toDate: null,
    documentStatus: null,
    offline: typeof navigator !== 'undefined' && !navigator.onLine
  };
};
