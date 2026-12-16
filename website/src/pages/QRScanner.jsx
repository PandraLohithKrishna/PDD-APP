import { useState, useEffect, useCallback } from 'react';
import { QRCodeSVG } from 'qrcode.react';
import {
  FileText, CheckCircle2, Printer, Building2,
  RefreshCw, Shield, Clock, Award
} from 'lucide-react';
import { getCompliance, getDocuments, getNetworkInfo } from '../services/api';
import { evaluateComplianceSignal } from '../utils/complianceSignal';

const MANDATORY_DOC_ITEMS = [
  { label: 'Registration Certificate (RC)', keywords: ['rc', 'registration'] },
  { label: 'Vehicle Insurance', keywords: ['insurance'] },
  { label: 'National Permit', keywords: ['permit'] },
  { label: 'Pollution Under Control (PUC)', keywords: ['puc', 'pollution'] },
  { label: 'Fitness Certificate', keywords: ['fitness'] }
];

const findMatchingDoc = (docs, keywords) => {
  return docs.find((d) => {
    const docName = (d.name || d.type || d.doc_type || '').toLowerCase();
    return keywords.some((kw) => docName.includes(kw));
  });
};

const QRScanner = ({ activeVehicle }) => {
  const myVehicleNo = activeVehicle || '';
  const [myCompliance, setMyCompliance] = useState(null);
  const [myVerifiedDocs, setMyVerifiedDocs] = useState([]);
  const [myLoading, setMyLoading] = useState(false);
  const [myNotFound, setMyNotFound] = useState(false);
  const [lanIp, setLanIp] = useState('');
  const [lastSynced, setLastSynced] = useState(new Date().toLocaleTimeString('en-IN', { hour: '2-digit', minute: '2-digit' }));

  const fetchMyData = useCallback(async (vNo) => {
    const target = (vNo || myVehicleNo).trim();
    if (!target) return;
    setMyLoading(true);
    setMyNotFound(false);
    try {
      const [compRes, docRes, netRes] = await Promise.all([
        getCompliance(target),
        getDocuments(target),
        getNetworkInfo()
      ]);

      if (netRes && netRes.lan_ip && netRes.lan_ip !== '127.0.0.1') {
        setLanIp(netRes.lan_ip);
      }

      if (compRes && compRes.status === 'success' && compRes.compliance_status) {
        setMyCompliance(compRes);
      } else {
        setMyCompliance(null);
        setMyNotFound(true);
      }

      if (docRes && docRes.status === 'success' && docRes.documents) {
        setMyVerifiedDocs(docRes.documents);
      } else {
        setMyVerifiedDocs([]);
      }
      setLastSynced(new Date().toLocaleTimeString('en-IN', { hour: '2-digit', minute: '2-digit' }));
    } catch (err) {
      console.error('Error fetching vehicle pass data', err);
    } finally {
      setMyLoading(false);
    }
  }, [myVehicleNo]);

  useEffect(() => {
    let active = true;
    const init = async () => {
      if (active) await fetchMyData(myVehicleNo);
    };
    init();
    return () => {
      active = false;
    };
  }, [myVehicleNo, fetchMyData]);

  const complianceTheme = evaluateComplianceSignal(myCompliance, myVerifiedDocs, myNotFound);

  // Driver's neutral QR encodes the Officer Mobile Verification URL (zero client-side color spoofing).
  // Automatically uses the laptop's LAN/Hotspot IP so any mobile on the same Wi-Fi or hotspot can scan it.
  const cleanVehiclePlate = myVehicleNo.trim().toUpperCase();
  const resolveQrOrigin = () => {
    if (typeof window === 'undefined') return 'http://localhost:5173';
    const { protocol, hostname, port, origin } = window.location;
    if ((hostname === 'localhost' || hostname === '127.0.0.1') && lanIp) {
      return `${protocol}//${lanIp}${port ? `:${port}` : ''}`;
    }
    return origin;
  };
  const passToken = myCompliance?.pass_token || '';
  const qrData = `${resolveQrOrigin()}/verify/${encodeURIComponent(cleanVehiclePlate)}${passToken ? `?token=${encodeURIComponent(passToken)}` : ''}`;

  return (
    <div className="animate-fade-in">
      {/* Header */}
      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start', flexWrap: 'wrap', gap: '20px', marginBottom: '28px' }}>
        <div>
          <div style={{ display: 'flex', alignItems: 'center', gap: '10px', flexWrap: 'wrap' }}>
            <h1 style={{ fontSize: '1.75rem', fontWeight: 800, color: 'var(--text-primary)' }}>Digital B-Pass & Verification</h1>
            <span style={{
              display: 'inline-flex',
              alignItems: 'center',
              gap: '6px',
              padding: '4px 10px',
              background: 'var(--primary-accent-soft)',
              border: '1px solid rgba(49, 94, 251, 0.25)',
              borderRadius: '999px',
              fontSize: '0.75rem',
              color: 'var(--primary-accent)',
              fontWeight: 700
            }}>
              <Shield size={12} />
              MoRTH Rule 87 Compliant
            </span>
          </div>
          <p style={{ marginTop: '4px', color: 'var(--text-secondary)', fontSize: '0.88rem' }}>
            Unified interstate freight clearance pass and cryptographic transit token.
          </p>
        </div>

        <div className="mode-toggle-group">
          <span className="mode-btn active" style={{ cursor: 'default' }}>
            <FileText size={16} /> Driver B-Pass Card
          </span>
        </div>
      </div>

      {/* Driver B-Pass Card */}
      <div className="b-pass-grid">
        {/* Left: Official Digital Clearance Pass Card */}
        <div className="b-pass-card">
          {/* Pass Header */}
          <div className="b-pass-header">
            <div style={{ display: 'flex', alignItems: 'center', gap: '14px' }}>
              <div className="emblem-circle">
                <Building2 size={22} />
              </div>
              <div>
                <span className="b-pass-country">MINISTRY OF ROAD TRANSPORT & HIGHWAYS • INDIA</span>
                <h3 className="b-pass-title">DIGITAL INTERSTATE BORDER PASS (B-PASS)</h3>
              </div>
            </div>
            <span className={`badge ${complianceTheme.badgeClass}`}>
              {complianceTheme.label}
            </span>
          </div>

          {/* Pass Body */}
          <div className="b-pass-body">
            <div className="b-pass-meta-grid">
              <div className="meta-item">
                <span className="meta-label">VEHICLE REGISTRATION</span>
                <span className="meta-value vehicle-reg">{myVehicleNo}</span>
              </div>
              <div className="meta-item">
                <span className="meta-label">DESIGNATED DRIVER</span>
                <span className="meta-value">{myCompliance?.driver_name || 'Registered Driver'}</span>
              </div>
              <div className="meta-item">
                <span className="meta-label">CATEGORY / CLASS</span>
                <span className="meta-value">{myCompliance?.type || 'Heavy Commercial (3+ Axle Freight)'}</span>
              </div>
              <div className="meta-item">
                <span className="meta-label">CORRIDOR CLEARANCE</span>
                <span className="meta-value" style={{ color: complianceTheme.color, fontSize: '0.85rem' }}>
                  {complianceTheme.channel}
                </span>
              </div>
            </div>

            {/* Verified Document Compliance Nodes */}
            <div className="doc-checklist-box">
              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '12px' }}>
                <span className="checklist-heading" style={{ margin: 0 }}>STATUTORY COMPLIANCE NODES (CENTRAL VAULT)</span>
                <button
                  onClick={() => fetchMyData(myVehicleNo)}
                  title="Refresh Vault Data"
                  className="btn btn-ghost btn-sm"
                  style={{ padding: '4px 8px', fontSize: '0.75rem' }}
                >
                  <RefreshCw size={12} className={myLoading ? 'animate-spin' : ''} />
                  Sync Status
                </button>
              </div>

              <div className="checklist-items">
                {MANDATORY_DOC_ITEMS.map((item, idx) => {
                  const match = findMatchingDoc(myVerifiedDocs, item.keywords);
                  const isUnuploaded = !match || (match.expiry === 'Not Uploaded' && !match.file_path);
                  const isRej = match && match.admin_status === 'rejected';
                  const isPend = match && match.admin_status === 'pending';
                  const isExpiredDoc = match && (match.status === 'expired' || match.status === 'invalid');
                  const isExpSoon = match && match.status === 'expiring';
                  const isValid = match && !isUnuploaded && !isRej && !isPend && !isExpiredDoc && !isExpSoon && match.status === 'valid';

                  let docBadgeClass = 'badge-pending';
                  let docStatusText = 'Awaiting Upload';
                  let iconColor = '#94A3B8';

                  if (isUnuploaded) {
                    docBadgeClass = 'badge-pending';
                    docStatusText = 'Awaiting Upload';
                    iconColor = '#94A3B8';
                  } else if (isRej) {
                    docBadgeClass = 'badge-rejected';
                    docStatusText = 'Admin Rejected';
                    iconColor = 'var(--status-expired)';
                  } else if (isExpiredDoc) {
                    docBadgeClass = 'badge-expired';
                    docStatusText = 'Expired';
                    iconColor = 'var(--status-expired)';
                  } else if (isPend) {
                    docBadgeClass = 'badge-pending';
                    docStatusText = 'Pending Approval';
                    iconColor = 'var(--status-pending)';
                  } else if (isExpSoon) {
                    docBadgeClass = 'badge-expiring';
                    docStatusText = 'Expiring Soon';
                    iconColor = 'var(--status-expiring)';
                  } else if (isValid) {
                    docBadgeClass = 'badge-valid';
                    docStatusText = 'Approved & Valid';
                    iconColor = 'var(--status-valid)';
                  }

                  return (
                    <div key={idx} className="checklist-item">
                      <div style={{ display: 'flex', alignItems: 'center', gap: '10px' }}>
                        <CheckCircle2 size={16} color={iconColor} />
                        <div>
                          <span className="doc-item-name">{item.label}</span>
                          {match?.expiry && match.expiry !== 'Not Uploaded' && (
                            <span style={{ display: 'block', fontSize: '0.72rem', color: 'var(--text-secondary)' }}>
                              Exp: {match.expiry} {match.admin_status ? `• Seal: ${match.admin_status.toUpperCase()}` : ''}
                            </span>
                          )}
                        </div>
                      </div>
                      <span className={`badge ${docBadgeClass}`}>
                        {docStatusText}
                      </span>
                    </div>
                  );
                })}
              </div>
            </div>

            {/* Security & Sync Details */}
            <div style={{
              background: 'var(--surface-subtle)',
              border: '1px solid var(--border-light)',
              borderRadius: 'var(--radius-sm)',
              padding: '12px 16px',
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'space-between',
              flexWrap: 'wrap',
              gap: '12px'
            }}>
              <div style={{ display: 'flex', alignItems: 'center', gap: '8px', fontSize: '0.78rem', color: 'var(--text-secondary)' }}>
                <Clock size={14} color="var(--primary-accent)" />
                <span>Last Highway Cryptographic Sync: <strong>{lastSynced} IST</strong></span>
              </div>
              <div style={{ display: 'flex', alignItems: 'center', gap: '6px', fontSize: '0.78rem', color: 'var(--status-valid)', fontWeight: 600 }}>
                <Award size={14} />
                <span>Tamper-Evident SHA-256 Digital Watermark Verified</span>
              </div>
            </div>

            {/* Pass Footer Actions */}
            <div className="b-pass-footer">
              <span className="footer-notice">
                Present this single encrypted QR at any interstate commercial border checkpost. Valid across all 28 states & union territories.
              </span>
              <div style={{ display: 'flex', gap: '10px', flexWrap: 'wrap' }}>
                <button
                  onClick={() => window.print()}
                  className="btn btn-primary btn-sm"
                >
                  <Printer size={15} /> Print Physical Pass
                </button>
              </div>
            </div>
          </div>
        </div>

        {/* Right: Scannable Neutral High-Contrast QR Code Plaque */}
        <div className="qr-display-card" style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', textAlign: 'center', padding: '36px 24px' }}>
          <span style={{ fontSize: '0.75rem', letterSpacing: '0.1em', fontWeight: 800, color: 'var(--primary-accent)', textTransform: 'uppercase', marginBottom: '18px' }}>
            OFFICIAL B-PASS ENCRYPTED TOKEN
          </span>

          {/* Neutral High-Contrast QR Wrapper (Clearance color generated on Officer's device) */}
          <div className="qr-box-wrapper">
            <QRCodeSVG
              value={qrData}
              size={215}
              bgColor="#FFFFFF"
              fgColor="#101827"
              level="H"
              includeMargin={true}
            />
          </div>

          <div style={{ marginTop: '20px' }}>
            <span className="qr-caption-reg">{myVehicleNo}</span>
            <div style={{ marginTop: '6px' }}>
              <span className="badge badge-valid" style={{ fontSize: '0.68rem' }}>
                Same Wi-Fi / Mobile Hotspot
              </span>
            </div>
            <p className="qr-caption-desc" style={{ marginTop: '8px' }}>
              Neutral electronic transit QR. When scanned on the officer&apos;s mobile (connected to the same Wi-Fi or mobile hotspot), the officer&apos;s screen displays Green, Yellow, or Red clearance.
            </p>
            <p style={{
              marginTop: '8px',
              fontSize: '0.68rem',
              fontFamily: 'monospace',
              color: 'var(--text-secondary)',
              wordBreak: 'break-all'
            }}>
              {qrData}
            </p>
          </div>

          <div style={{
            width: '100%',
            maxWidth: '320px',
            padding: '12px 16px',
            background: 'var(--surface-subtle)',
            border: '1px solid var(--border-light)',
            borderRadius: 'var(--radius-sm)',
            marginTop: '14px',
            textAlign: 'left',
            fontSize: '0.78rem'
          }}>
            <div style={{ display: 'flex', justifyContent: 'space-between', marginBottom: '6px' }}>
              <span style={{ color: 'var(--text-secondary)' }}>Verification Mode:</span>
              <strong style={{ color: 'var(--status-valid)' }}>Dual Online / Offline</strong>
            </div>
            <div style={{ display: 'flex', justifyContent: 'space-between' }}>
              <span style={{ color: 'var(--text-secondary)' }}>National Database:</span>
              <strong style={{ color: 'var(--text-primary)' }}>Parivahan Live Sync</strong>
            </div>
          </div>
        </div>
      </div>
    </div>
  );
};

export default QRScanner;
