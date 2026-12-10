import { determineDocumentStatusClient } from './offlineDocVault';

/**
 * Extracts a vehicle registration number from a scanned QR payload
 * (supports verification URLs, JSON payloads, or plain registration strings).
 */
export const extractVehicleNoFromQr = (rawText) => {
  const raw = String(rawText || '').trim();
  if (!raw) return '';

  try {
    const parsed = JSON.parse(raw);
    if (parsed && parsed.vehicleNo) {
      return String(parsed.vehicleNo).trim().toUpperCase();
    }
  } catch {
    // Not JSON; check URL format below
  }

  try {
    if (/^https?:\/\//i.test(raw) || raw.includes('/verify/')) {
      const match = raw.match(/\/verify\/([^/?#]+)/i);
      if (match && match[1]) {
        return decodeURIComponent(match[1]).trim().toUpperCase();
      }
    }
  } catch {
    // Fallback to raw string
  }

  return raw.toUpperCase();
};

/**
 * Evaluates a vehicle's Green / Yellow / Red checkpost signal strictly from
 * its document validity and expiry dates for the Officer's verification display.
 */
export const evaluateComplianceSignal = (compliance, docs = [], isNotFound = false) => {
  const normalizedDocs = (docs || []).map((d) => ({
    ...d,
    computedStatus: d.expiry ? determineDocumentStatusClient(d.expiry) : (d.status || 'valid')
  }));

  const rawStatus = compliance?.compliance_status || (isNotFound ? 'unregistered' : 'invalid');
  const hasExpired =
    rawStatus === 'invalid' ||
    rawStatus === 'expired' ||
    rawStatus === 'unregistered' ||
    normalizedDocs.length === 0 ||
    normalizedDocs.some(
      (d) =>
        d.computedStatus === 'expired' ||
        d.computedStatus === 'invalid' ||
        d.admin_status === 'rejected'
    );

  const hasExpiringSoon =
    rawStatus === 'expiring' ||
    normalizedDocs.some((d) => d.computedStatus === 'expiring');

  if (hasExpired) {
    return {
      code: 'EXPIRED',
      signalColor: 'RED',
      badgeClass: 'badge-expired',
      dossierClass: 'dossier-red',
      label: 'TRANSIT STOP • EXPIRED / INVALID DOCS',
      color: 'var(--status-expired)',
      channel: 'Hold Vehicle — Expired or Missing Document',
      bannerBg: 'linear-gradient(135deg, #991B1B 0%, #DC2626 100%)',
      qrFgColor: '#DC2626',
      frameBorder: '#DC2626',
      frameHalo: 'rgba(220, 38, 38, 0.24)',
      pillBg: '#FEE2E2',
      pillText: '#B91C1C',
      pillBorder: '#FCA5A5',
      signalTitle: 'RED SIGNAL • STOP & INSPECT',
      signalAction: 'HOLD FOR INSPECTION',
      signalHint: 'One or more certificates are expired, missing, or invalid.'
    };
  }

  if (hasExpiringSoon) {
    return {
      code: 'EXPIRING',
      signalColor: 'YELLOW',
      badgeClass: 'badge-expiring',
      dossierClass: 'dossier-warn',
      label: 'CAUTION • EXPIRY GETTING CLOSE',
      color: 'var(--status-expiring)',
      channel: 'Cautionary Passage — Renewal Due Within 30 Days',
      bannerBg: 'linear-gradient(135deg, #A16207 0%, #EAB308 100%)',
      qrFgColor: '#A16207',
      frameBorder: '#EAB308',
      frameHalo: 'rgba(234, 179, 8, 0.34)',
      pillBg: '#FEF9C3',
      pillText: '#A16207',
      pillBorder: '#FDE047',
      signalTitle: 'YELLOW SIGNAL • EXPIRING SOON',
      signalAction: 'CAUTION PASS • RENEWAL DUE',
      signalHint: 'Documents valid right now, but expiry date is getting close.'
    };
  }

  return {
    code: 'VALID',
    signalColor: 'GREEN',
    badgeClass: 'badge-valid',
    dossierClass: 'dossier-green',
    label: 'CLEARED FOR ALL-INDIA TRANSIT',
    color: 'var(--status-valid)',
    channel: 'Green Channel Fast-Track — Zero Wait',
    bannerBg: 'linear-gradient(135deg, #047857 0%, #16A34A 100%)',
    qrFgColor: '#15803D',
    frameBorder: '#16A34A',
    frameHalo: 'rgba(22, 163, 74, 0.24)',
    pillBg: '#DCFCE7',
    pillText: '#15803D',
    pillBorder: '#86EFAC',
    signalTitle: 'GREEN SIGNAL • WAVE THROUGH',
    signalAction: 'SEND IMMEDIATELY (ZERO WAIT)',
    signalHint: 'All certificates valid with active future expiry dates.'
  };
};
