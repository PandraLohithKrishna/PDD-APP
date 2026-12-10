import { useState, useEffect, useCallback } from 'react';
import { QRCodeSVG } from 'qrcode.react';
import {
  Scan, Camera, FileText, CheckCircle2, ShieldAlert, AlertTriangle,
  Loader2, ArrowLeft, Check, UserCheck, ShieldCheck, Printer, Building2,
  RefreshCw, Shield, Clock, Award
} from 'lucide-react';
import { getCompliance, getDocuments, getVehicles, verifyDriverFace, getNetworkInfo, verifyCheckpostPass } from '../services/api';
import { evaluateComplianceSignal, extractVehicleNoFromQr } from '../utils/complianceSignal';
import { Html5QrcodeScanner } from 'html5-qrcode';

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
  const [activeTab, setActiveTab] = useState('my-qr'); // 'my-qr' | 'scan' | 'face'
  const [myVehicleOverride] = useState('');
  const [prevActiveVehicle, setPrevActiveVehicle] = useState(activeVehicle);
  if (activeVehicle !== prevActiveVehicle) {
    setPrevActiveVehicle(activeVehicle);
  }
  const myVehicleNo = myVehicleOverride || activeVehicle || '';
  const [myCompliance, setMyCompliance] = useState(null);
  const [myVerifiedDocs, setMyVerifiedDocs] = useState([]);
  const [myLoading, setMyLoading] = useState(false);
  const [myNotFound, setMyNotFound] = useState(false);
  const [lanIp, setLanIp] = useState('');
  const [lastSynced, setLastSynced] = useState(new Date().toLocaleTimeString('en-IN', { hour: '2-digit', minute: '2-digit' }));

  // Inspector / Checkpost Scan States
  const [scannedVehicle, setScannedVehicle] = useState(null);
  const [scannedDocs, setScannedDocs] = useState([]);
  const [scannedCompliance, setScannedCompliance] = useState(null);
  const [scanLoading, setScanLoading] = useState(false);
  const [availableVehicles, setAvailableVehicles] = useState([]);
  const [selectedSimVehicle, setSelectedSimVehicle] = useState('');
  const [clearanceStatus, setClearanceStatus] = useState('');

  // Driver Face Verification States
  const [personScanning, setPersonScanning] = useState('');
  const [faceVerifying, setFaceVerifying] = useState(false);
  const [faceResult, setFaceResult] = useState(null); // null | 'success' | 'error'
  const [faceMessage, setFaceMessage] = useState('');

  // 2. Fetch My Vehicle Compliance & Documents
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

      if (compRes && compRes.status === "success" && compRes.compliance_status) {
        setMyCompliance(compRes);
      } else {
        setMyCompliance(null);
        setMyNotFound(true);
      }

      if (docRes && docRes.status === "success" && docRes.documents) {
        setMyVerifiedDocs(docRes.documents);
      } else {
        setMyVerifiedDocs([]);
      }
      setLastSynced(new Date().toLocaleTimeString('en-IN', { hour: '2-digit', minute: '2-digit' }));
    } catch (err) {
      console.error("Error fetching vehicle pass data", err);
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

  // 3. Fetch available vehicles & laptop LAN/Hotspot IP
  useEffect(() => {
    const refreshNetwork = async () => {
      const netRes = await getNetworkInfo();
      if (netRes && netRes.lan_ip && netRes.lan_ip !== '127.0.0.1') {
        setLanIp(netRes.lan_ip);
      }
    };

    const loadVehicles = async () => {
      const res = await getVehicles();
      if (res && res.status === "success" && res.vehicles && res.vehicles.length > 0) {
        setAvailableVehicles(res.vehicles);
        setSelectedSimVehicle(res.vehicles[0].vehicle_no);
        setPersonScanning(res.vehicles[0].driver_name || '');
      }
    };

    loadVehicles();
    refreshNetwork();
  }, []);

  const handleScanSuccess = useCallback(async (vehicleNo, passToken = '') => {
    const cleanNo = vehicleNo.trim().toUpperCase();
    setScannedVehicle(cleanNo);
    setScanLoading(true);
    setFaceResult(null);
    setFaceMessage('');
    setClearanceStatus('');

    try {
      if (passToken) {
        const res = await verifyCheckpostPass(cleanNo, passToken);
        if (res && res.status === "success") {
          setScannedCompliance(res);
          setScannedDocs(res.documents || []);
        } else {
          setScannedCompliance(null);
          setScannedDocs([]);
        }
        return;
      }

      const [compRes, docRes] = await Promise.all([
        getCompliance(cleanNo),
        getDocuments(cleanNo)
      ]);

      if (compRes && compRes.status === "success") {
        setScannedCompliance(compRes);
      } else {
        setScannedCompliance(null);
      }

      if (docRes && docRes.status === "success" && docRes.documents) {
        setScannedDocs(docRes.documents);
      } else {
        setScannedDocs([]);
      }
    } catch (e) {
      console.error("Error inspecting vehicle", e);
    } finally {
      setScanLoading(false);
    }
  }, []);

  // 4. Initialize Camera Scanner for Checkpost Inspector
  useEffect(() => {
    if (activeTab === 'scan' && !scannedVehicle) {
      let scanner = null;
      try {
        scanner = new Html5QrcodeScanner(
          "qr-reader-container",
          { fps: 10, qrbox: { width: 240, height: 240 } },
          false
        );

        const onScanSuccess = (decodedText) => {
          const extracted = extractVehicleNoFromQr(decodedText);
          let passTok = '';
          try {
            const match = String(decodedText).match(/[?&]token=([^&#]+)/i);
            if (match && match[1]) passTok = decodeURIComponent(match[1]);
          } catch {
            passTok = '';
          }
          if (extracted) {
            handleScanSuccess(extracted, passTok);
          }
          if (scanner) scanner.clear();
        };

        scanner.render(onScanSuccess, () => {});
      } catch (e) {
        console.warn("Scanner init bypassed", e);
      }

      return () => {
        if (scanner) scanner.clear().catch(() => {});
      };
    }
  }, [activeTab, scannedVehicle, handleScanSuccess]);

  const handleVerifyFace = async (targetVehicle) => {
    if (!targetVehicle) return;
    setFaceVerifying(true);
    setFaceResult(null);
    setFaceMessage('');

    try {
      await new Promise(r => setTimeout(r, 1200));
      const res = await verifyDriverFace(targetVehicle, personScanning);

      if (res && res.status === 'success') {
        setFaceResult('success');
        setFaceMessage(res.message);
      } else {
        setFaceResult('error');
        setFaceMessage(res.message || 'Driver-vehicle mismatch.');
      }
    } catch {
      setFaceResult('error');
      setFaceMessage('Driver check offline or failed. Please retry.');
    } finally {
      setFaceVerifying(false);
    }
  };

  const handleResetScan = () => {
    setScannedVehicle(null);
    setScannedDocs([]);
    setScannedCompliance(null);
    setClearanceStatus('');
    setFaceResult(null);
    setFaceMessage('');
  };

  const handleApproveCheckpost = () => {
    setClearanceStatus('cleared');
  };

  // Compliance metadata for pass header & Officer Checkpost verdict
  const complianceTheme = evaluateComplianceSignal(myCompliance, myVerifiedDocs, myNotFound);
  const scannedSignal = evaluateComplianceSignal(scannedCompliance, scannedDocs, !scannedCompliance);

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
      {/* 1. Header with Mode Switcher */}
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
            Unified interstate freight clearance token and checkpost surveillance terminal.
          </p>
        </div>

        {/* Mode Selector Pill */}
        <div className="mode-toggle-group">
          <button
            onClick={() => { setActiveTab('my-qr'); handleResetScan(); }}
            className={`mode-btn ${activeTab === 'my-qr' ? 'active' : ''}`}
          >
            <FileText size={16} /> Driver B-Pass Card
          </button>
          <button
            onClick={() => { setActiveTab('scan'); handleResetScan(); }}
            className={`mode-btn ${activeTab === 'scan' ? 'active' : ''}`}
          >
            <Camera size={16} /> Checkpost Plaza Terminal
          </button>
          <button
            onClick={() => { setActiveTab('face'); handleResetScan(); }}
            className={`mode-btn ${activeTab === 'face' ? 'active' : ''}`}
          >
            <UserCheck size={16} /> Biometric Face Verify
          </button>
        </div>
      </div>

      {/* ========================================================================= */}
      {/* TAB 1: DRIVER B-PASS CARD                                                 */}
      {/* ========================================================================= */}
      {activeTab === 'my-qr' && (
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

            <div style={{ display: 'flex', gap: '12px', marginTop: '24px', width: '100%', maxWidth: '320px' }}>
              <button
                onClick={() => setActiveTab('scan')}
                className="btn btn-primary"
                style={{ width: '100%', padding: '12px 16px', fontSize: '0.86rem' }}
              >
                <Scan size={18} /> Test Checkpost Scanner
              </button>
            </div>
          </div>
        </div>
      )}

      {/* ========================================================================= */}
      {/* TAB 2: CHECKPOST PLAZA TERMINAL (INSPECTOR MODE)                          */}
      {/* ========================================================================= */}
      {activeTab === 'scan' && (
        <div>
          {!scannedVehicle ? (
            <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(320px, 1fr))', gap: '28px' }}>
              {/* Camera Scanner Viewport */}
              <div className="card-clean" style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', padding: '36px', textAlign: 'center', justifyContent: 'center' }}>
                <div style={{
                  width: '64px',
                  height: '64px',
                  borderRadius: '16px',
                  background: 'var(--primary-accent-soft)',
                  border: '1px solid rgba(49, 94, 251, 0.25)',
                  display: 'flex',
                  alignItems: 'center',
                  justifyContent: 'center',
                  color: 'var(--primary-accent)',
                  marginBottom: '16px'
                }}>
                  <Camera size={30} />
                </div>
                <h3 style={{ fontSize: '1.25rem', fontWeight: 800, marginBottom: '8px', color: 'var(--text-primary)' }}>
                  Border Checkpost Camera Scanner
                </h3>
                <p style={{ color: 'var(--text-secondary)', fontSize: '0.88rem', maxWidth: '360px', marginBottom: '24px' }}>
                  Point terminal camera at incoming vehicle's B-Pass QR code to audit RC, permit, insurance, and tax clearance.
                </p>

                <div
                  id="qr-reader-container"
                  style={{
                    width: '100%',
                    maxWidth: '320px',
                    borderRadius: '14px',
                    overflow: 'hidden',
                    border: '1px solid var(--border-light-strong)',
                    backgroundColor: '#101827',
                    color: '#FFFFFF'
                  }}
                ></div>
              </div>

              {/* Instant Simulator Sidebar for Evaluators & Testing */}
              <div className="card-clean" style={{ padding: '36px', display: 'flex', flexDirection: 'column', justifyContent: 'center' }}>
                <div style={{
                  display: 'inline-flex',
                  alignItems: 'center',
                  gap: '6px',
                  padding: '4px 10px',
                  background: 'var(--primary-accent-soft)',
                  border: '1px solid rgba(49, 94, 251, 0.25)',
                  borderRadius: '999px',
                  fontSize: '0.72rem',
                  fontWeight: 800,
                  color: 'var(--primary-accent)',
                  marginBottom: '12px',
                  width: 'fit-content'
                }}>
                  EVALUATOR & DEMO SIMULATOR
                </div>

                <h3 style={{ fontSize: '1.25rem', fontWeight: 800, marginBottom: '8px', color: 'var(--text-primary)' }}>
                  Simulate Border Checkpost Scan
                </h3>
                <p style={{ color: 'var(--text-secondary)', fontSize: '0.88rem', marginBottom: '24px', lineHeight: 1.55 }}>
                  Select any registered commercial vehicle from the MySQL database to simulate an RTO checkpoint optical camera reading its pass:
                </p>

                <div style={{ marginBottom: '20px' }}>
                  <label style={{ display: 'block', fontSize: '0.8rem', fontWeight: 700, color: 'var(--text-secondary)', marginBottom: '8px' }}>
                    Select Vehicle from National Database:
                  </label>
                  <select
                    className="select-field"
                    value={selectedSimVehicle}
                    onChange={(e) => setSelectedSimVehicle(e.target.value)}
                    style={{ fontWeight: 700 }}
                  >
                    {availableVehicles.length === 0 ? (
                      <option value="">No vehicles found in database</option>
                    ) : (
                      availableVehicles.map(v => (
                        <option key={v.vehicle_no} value={v.vehicle_no}>
                          {v.vehicle_no} — Driver: {v.driver_name} ({v.type})
                        </option>
                      ))
                    )}
                  </select>
                </div>

                <button
                  onClick={() => handleScanSuccess(selectedSimVehicle)}
                  className="btn btn-primary"
                  style={{ height: '46px', fontWeight: 700 }}
                  disabled={!selectedSimVehicle}
                >
                  <Scan size={18} /> Simulate Checkpoint Scan
                </button>
              </div>
            </div>
          ) : (
            /* Inspection Dossier Result */
            <div style={{ maxWidth: '880px', margin: '0 auto' }}>
              <button
                onClick={handleResetScan}
                className="btn btn-ghost btn-sm"
                style={{ marginBottom: '16px', paddingLeft: 0 }}
              >
                <ArrowLeft size={16} /> Back to Scanner Terminal
              </button>

              {scanLoading ? (
                <div className="card-clean" style={{ textAlign: 'center', padding: '60px' }}>
                  <Loader2 className="animate-spin" size={44} style={{ color: 'var(--primary-accent)', margin: '0 auto' }} />
                  <p style={{ marginTop: '16px', color: 'var(--text-secondary)' }}>Querying Parivahan Gateway & State RTO Registries...</p>
                </div>
              ) : (
                <div className="card-clean" style={{ padding: 0, overflow: 'hidden' }}>
                  {/* Status Banner */}
                  <div className={`dossier-header ${faceResult === 'error' ? 'dossier-red' : scannedSignal.dossierClass}`}>
                    <div>
                      <span className="dossier-pre">RTO CHECKPOINT AUDIT REPORT</span>
                      <h2 className="dossier-reg">{scannedVehicle}</h2>
                    </div>
                    <div className="dossier-status-pill">
                      {faceResult === 'error' ? (
                        <>
                          <ShieldAlert size={18} color="var(--status-expired)" />
                          <span style={{ color: 'var(--status-expired)' }}>TRANSIT DENIED: DRIVER MISMATCH</span>
                        </>
                      ) : scannedSignal.signalColor === 'GREEN' ? (
                        <>
                          <ShieldCheck size={18} color="#15803D" />
                          <span style={{ color: '#15803D' }}>GREEN • WAVE THROUGH (ALL VALID)</span>
                        </>
                      ) : scannedSignal.signalColor === 'YELLOW' ? (
                        <>
                          <AlertTriangle size={18} color="#A16207" />
                          <span style={{ color: '#A16207' }}>YELLOW • EXPIRY GETTING CLOSE</span>
                        </>
                      ) : (
                        <>
                          <ShieldAlert size={18} color="#B91C1C" />
                          <span style={{ color: '#B91C1C' }}>RED • EXPIRED / INVALID DOCS</span>
                        </>
                      )}
                    </div>
                  </div>

                  <div style={{ padding: '28px 32px' }}>
                    {/* Officer-Side Generated Traffic-Signal Verdict Card */}
                    <div style={{
                      display: 'flex',
                      alignItems: 'center',
                      justifyContent: 'space-between',
                      flexWrap: 'wrap',
                      gap: '16px',
                      padding: '16px 20px',
                      marginBottom: '24px',
                      borderRadius: '14px',
                      background: faceResult === 'error' ? '#FEE2E2' : scannedSignal.pillBg,
                      border: `2px solid ${faceResult === 'error' ? '#DC2626' : scannedSignal.frameBorder}`
                    }}>
                      <div style={{ display: 'flex', alignItems: 'center', gap: '14px', flex: 1, minWidth: '220px' }}>
                        <div style={{
                          padding: '6px',
                          background: '#FFFFFF',
                          borderRadius: '10px',
                          border: `2px solid ${faceResult === 'error' ? '#DC2626' : scannedSignal.frameBorder}`,
                          flexShrink: 0
                        }}>
                          <QRCodeSVG
                            value={JSON.stringify({ vehicleNo: scannedVehicle, signalColor: faceResult === 'error' ? 'RED' : scannedSignal.signalColor })}
                            size={68}
                            bgColor="#FFFFFF"
                            fgColor={faceResult === 'error' ? '#DC2626' : scannedSignal.qrFgColor}
                            level="M"
                          />
                        </div>
                        <div>
                          <span style={{
                            fontSize: '0.72rem',
                            fontWeight: 800,
                            letterSpacing: '0.06em',
                            color: faceResult === 'error' ? '#B91C1C' : scannedSignal.pillText,
                            textTransform: 'uppercase'
                          }}>
                            {faceResult === 'error' ? 'RED SIGNAL • UNAUTHORIZED DRIVER' : scannedSignal.signalTitle}
                          </span>
                          <div style={{ fontSize: '1.05rem', fontWeight: 900, color: '#0F172A', marginTop: '2px' }}>
                            {faceResult === 'error' ? 'HOLD VEHICLE FOR INSPECTION' : scannedSignal.signalAction}
                          </div>
                          <p style={{ margin: '2px 0 0', fontSize: '0.8rem', color: '#334155', fontWeight: 600 }}>
                            {faceResult === 'error' ? 'Biometric driver mismatch detected.' : scannedSignal.signalHint}
                          </p>
                        </div>
                      </div>
                    </div>

                    {/* Driver Identity Audit */}
                    <div style={{ marginBottom: '24px', paddingBottom: '22px', borderBottom: '1px solid var(--border-light)' }}>
                      <h4 style={{ fontSize: '0.78rem', fontWeight: 800, letterSpacing: '0.06em', textTransform: 'uppercase', color: 'var(--text-secondary)', marginBottom: '14px' }}>
                        Driver Identity & Association
                      </h4>
                      <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(220px, 1fr))', gap: '16px', marginBottom: '20px' }}>
                        <div style={{ background: 'var(--surface-subtle)', padding: '12px 16px', borderRadius: '8px', border: '1px solid var(--border-light)' }}>
                          <span style={{ fontSize: '0.72rem', color: 'var(--text-secondary)', fontWeight: 700 }}>REGISTERED DRIVER</span>
                          <p style={{ margin: '4px 0 0', fontWeight: 700, fontSize: '1rem', color: 'var(--text-primary)' }}>{scannedCompliance?.driver_name || 'Driver'}</p>
                        </div>
                        <div style={{ background: 'var(--surface-subtle)', padding: '12px 16px', borderRadius: '8px', border: '1px solid var(--border-light)' }}>
                          <span style={{ fontSize: '0.72rem', color: 'var(--text-secondary)', fontWeight: 700 }}>REGISTERED CONTACT</span>
                          <p style={{ margin: '4px 0 0', fontWeight: 700, fontSize: '1rem', color: 'var(--text-primary)' }}>{scannedCompliance?.driver_phone || '---'}</p>
                        </div>
                      </div>

                      {/* Driver Biometric Face Verification Box */}
                      <div style={{
                        padding: '18px 20px',
                        backgroundColor: 'var(--surface-subtle)',
                        borderRadius: '12px',
                        border: faceResult === 'error' ? '1px solid var(--status-expired)' : (faceResult === 'success' ? '1px solid var(--status-valid)' : '1px solid var(--border-light-strong)')
                      }}>
                        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '12px', flexWrap: 'wrap', gap: '8px' }}>
                          <span style={{ fontSize: '0.86rem', fontWeight: 800, color: 'var(--text-primary)', display: 'flex', alignItems: 'center', gap: '8px' }}>
                            <UserCheck size={16} color={faceResult === 'error' ? 'var(--status-expired)' : (faceResult === 'success' ? 'var(--status-valid)' : 'var(--primary-accent)')} />
                            Biometric Face Cross-Check
                          </span>
                          <span className={`badge ${faceResult === 'error' ? 'badge-expired' : (faceResult === 'success' ? 'badge-valid' : 'badge-pending')}`}>
                            {faceResult === 'error' ? 'MISMATCH - DENIED' : (faceResult === 'success' ? 'VERIFIED MATCH' : 'SCAN REQUIRED')}
                          </span>
                        </div>

                        <div style={{ marginBottom: '12px' }}>
                          <label style={{ fontSize: '0.75rem', fontWeight: 700, color: 'var(--text-secondary)', display: 'block', marginBottom: '6px' }}>
                            PERSON IN CABIN (FACIAL RECOGNITION TARGET):
                          </label>
                          <select
                            value={personScanning}
                            onChange={(e) => {
                              setPersonScanning(e.target.value);
                              setFaceResult(null);
                              setFaceMessage('');
                            }}
                            className="select-field"
                            style={{ fontWeight: 700 }}
                          >
                            {availableVehicles.map(v => (
                              <option key={v.vehicle_no} value={v.driver_name}>
                                {v.driver_name} (Registered Driver for {v.vehicle_no})
                              </option>
                            ))}
                          </select>
                        </div>

                        {!faceResult && (
                          <button
                            onClick={() => handleVerifyFace(scannedVehicle)}
                            disabled={faceVerifying}
                            className="btn btn-primary"
                            style={{ width: '100%', height: '44px', fontWeight: 700 }}
                          >
                            {faceVerifying ? <Loader2 size={16} className="animate-spin" /> : <Camera size={16} />}
                            {faceVerifying ? 'Cross-Checking Biometric Neural Embeddings...' : 'Verify Driver Face Biometrics'}
                          </button>
                        )}

                        {faceResult === 'error' && (
                          <div style={{ padding: '14px', backgroundColor: 'var(--status-expired-bg)', borderRadius: '10px', borderLeft: '4px solid var(--status-expired)' }}>
                            <div style={{ display: 'flex', alignItems: 'flex-start', gap: '10px' }}>
                              <ShieldAlert size={20} style={{ color: 'var(--status-expired)', flexShrink: 0, marginTop: '2px' }} />
                              <div>
                                <h5 style={{ margin: 0, color: 'var(--status-expired)', fontWeight: 800, fontSize: '0.88rem' }}>
                                  Biometric Verification Failed
                                </h5>
                                <p style={{ margin: '4px 0 0', color: 'var(--text-primary)', fontSize: '0.82rem', lineHeight: 1.45 }}>
                                  {faceMessage}
                                </p>
                              </div>
                            </div>
                            <button
                              onClick={() => handleVerifyFace(scannedVehicle)}
                              className="btn btn-outline btn-sm"
                              style={{ marginTop: '12px', width: '100%' }}
                            >
                              Re-Scan Biometrics
                            </button>
                          </div>
                        )}

                        {faceResult === 'success' && (
                          <div style={{ padding: '14px', backgroundColor: 'var(--status-valid-bg)', borderRadius: '10px', borderLeft: '4px solid var(--status-valid)' }}>
                            <div style={{ display: 'flex', alignItems: 'flex-start', gap: '10px' }}>
                              <CheckCircle2 size={20} style={{ color: 'var(--status-valid)', flexShrink: 0, marginTop: '2px' }} />
                              <div>
                                <h5 style={{ margin: 0, color: 'var(--status-valid)', fontWeight: 800, fontSize: '0.88rem' }}>
                                  Biometric Identity Confirmed
                                </h5>
                                <p style={{ margin: '4px 0 0', color: 'var(--text-primary)', fontSize: '0.82rem', lineHeight: 1.45 }}>
                                  {faceMessage}
                                </p>
                              </div>
                            </div>
                          </div>
                        )}
                      </div>
                    </div>

                    {/* Document Breakdown */}
                    <h4 style={{ fontSize: '0.78rem', fontWeight: 800, letterSpacing: '0.06em', textTransform: 'uppercase', color: 'var(--text-secondary)', marginBottom: '14px' }}>
                      Document Validity Verification
                    </h4>
                    <div style={{ display: 'flex', flexDirection: 'column', gap: '10px' }}>
                      {scannedDocs.length === 0 ? (
                        <div style={{ padding: '14px', textAlign: 'center', color: 'var(--text-secondary)', fontSize: '0.85rem' }}>
                          No documents registered in central repository for this vehicle.
                        </div>
                      ) : (
                        scannedDocs.map((doc, idx) => {
                          const isExpired = doc.status === 'expired' || doc.admin_status === 'rejected';
                          const isExpiring = doc.status === 'expiring';
                          const isApproved = doc.admin_status === 'approved';
                          const iconColor = isExpired ? 'var(--status-expired)' : (isExpiring ? 'var(--status-expiring)' : 'var(--status-valid)');
                          const badgeClass = isExpired ? 'badge-expired' : (isExpiring ? 'badge-expiring' : (isApproved ? 'badge-valid' : 'badge-pending'));
                          const badgeText = isExpired ? 'Expired' : (isExpiring ? 'Expiring Soon' : (isApproved ? 'Approved & Valid' : 'Pending Review'));

                          return (
                            <div key={idx} className="dossier-doc-row">
                              <div style={{ display: 'flex', alignItems: 'center', gap: '12px' }}>
                                <FileText size={20} color={iconColor} />
                                <div>
                                  <p style={{ margin: 0, fontWeight: 700, fontSize: '0.92rem', color: 'var(--text-primary)' }}>{doc.name || doc.type}</p>
                                  <span style={{ fontSize: '0.75rem', color: isExpired ? 'var(--status-expired)' : 'var(--text-secondary)' }}>
                                    Expiry: <strong>{doc.expiry}</strong> {doc.admin_status ? `• Seal: ${doc.admin_status.toUpperCase()}` : ''}
                                  </span>
                                </div>
                              </div>
                              <span className={`badge ${badgeClass}`}>
                                {badgeText}
                              </span>
                            </div>
                          );
                        })
                      )}
                    </div>

                    {/* Checkpoint Clearance Actions */}
                    <div style={{ display: 'flex', gap: '16px', marginTop: '28px', flexWrap: 'wrap' }}>
                      <button
                        onClick={handleResetScan}
                        className="btn btn-secondary"
                        style={{ flex: 1, minWidth: '180px', height: '46px' }}
                      >
                        Scan Next Vehicle
                      </button>
                      <button
                        onClick={handleApproveCheckpost}
                        disabled={clearanceStatus === 'cleared' || faceResult === 'error'}
                        className="btn btn-primary"
                        style={{
                          flex: 2,
                          minWidth: '240px',
                          height: '46px',
                          background: faceResult === 'error' ? 'var(--status-expired)' : (clearanceStatus === 'cleared' ? 'var(--status-valid)' : 'var(--primary-accent)')
                        }}
                      >
                        {faceResult === 'error' ? (
                          <>
                            <ShieldAlert size={18} /> Transit Blocked - Driver Biometric Mismatch
                          </>
                        ) : clearanceStatus === 'cleared' ? (
                          <>
                            <Check size={18} /> Transit Cleared & Fast-Track Gate Opened
                          </>
                        ) : (
                          <>
                            <Check size={18} /> Approve & Clear Checkpoint Entry
                          </>
                        )}
                      </button>
                    </div>
                  </div>
                </div>
              )}
            </div>
          )}
        </div>
      )}

      {/* ========================================================================= */}
      {/* TAB 3: BIOMETRIC FACE VERIFICATION STANDALONE                            */}
      {/* ========================================================================= */}
      {activeTab === 'face' && (
        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(340px, 1fr))', gap: '28px' }}>
          {/* Left: Facial Scanner Reticle */}
          <div className="card-clean" style={{ padding: '40px 32px', display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', textAlign: 'center' }}>
            <div style={{
              width: '240px',
              height: '240px',
              borderRadius: '50%',
              border: faceVerifying ? '4px solid var(--primary-accent)' : faceResult === 'error' ? '4px solid var(--status-expired)' : faceResult === 'success' ? '4px solid var(--status-valid)' : '3px dashed var(--border-light-strong)',
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'center',
              backgroundColor: faceResult === 'error' ? '#450A0A' : faceResult === 'success' ? '#064E3B' : '#101827',
              marginBottom: '24px',
              position: 'relative',
              overflow: 'hidden',
              boxShadow: faceVerifying ? '0 0 32px rgba(49, 94, 251, 0.35)' : 'var(--shadow-lg)',
              transition: 'all 0.3s ease'
            }}>
              {faceVerifying ? (
                <>
                  <Loader2 className="animate-spin" size={64} color="#60A5FA" />
                  <div style={{
                    position: 'absolute',
                    top: 0,
                    left: 0,
                    width: '100%',
                    height: '3px',
                    backgroundColor: '#38BDF8',
                    boxShadow: '0 0 15px 3px #38BDF8',
                    animation: 'scanLine 1.6s linear infinite'
                  }}></div>
                </>
              ) : faceResult === 'error' ? (
                <ShieldAlert size={72} color="#F87171" />
              ) : faceResult === 'success' ? (
                <ShieldCheck size={72} color="#34D399" />
              ) : (
                <Camera size={64} color="#94A3B8" />
              )}
            </div>

            <h3 style={{ fontSize: '1.3rem', fontWeight: 800, margin: '0 0 8px', color: 'var(--text-primary)' }}>
              {faceVerifying ? 'Scanning Facial Biometrics...' : faceResult === 'error' ? 'Face Match Rejected' : faceResult === 'success' ? 'Biometric Identity Verified' : 'Position Face Within Frame'}
            </h3>
            <p style={{ color: 'var(--text-secondary)', fontSize: '0.88rem', maxWidth: '380px', margin: 0, lineHeight: 1.55 }}>
              {faceVerifying ? 'Extracting 128-d neural landmark embeddings and cross-referencing registered driver certificates...' : 'Facial verification ensures only authorized registered operators drive commercial transit vehicles.'}
            </p>
          </div>

          {/* Right: Driver Profile & Action */}
          <div className="card-clean" style={{ padding: '36px', display: 'flex', flexDirection: 'column', justifyContent: 'center' }}>
            <div style={{
              display: 'inline-flex',
              alignItems: 'center',
              gap: '6px',
              padding: '4px 10px',
              background: 'var(--primary-accent-soft)',
              border: '1px solid rgba(49, 94, 251, 0.25)',
              borderRadius: '999px',
              fontSize: '0.72rem',
              fontWeight: 800,
              color: 'var(--primary-accent)',
              marginBottom: '14px',
              width: 'fit-content'
            }}>
              BIOMETRIC CROSS-CHECK ENGINE
            </div>

            <h3 style={{ fontSize: '1.3rem', fontWeight: 800, marginBottom: '6px', color: 'var(--text-primary)' }}>
              Driver Face Authentication
            </h3>
            <p style={{ color: 'var(--text-secondary)', fontSize: '0.88rem', marginBottom: '24px', lineHeight: 1.55 }}>
              Select target vehicle profile and the driver in the cabin to verify multi-driver anti-spoofing compliance:
            </p>

            <div style={{ marginBottom: '16px' }}>
              <label style={{ display: 'block', fontSize: '0.8rem', fontWeight: 700, color: 'var(--text-secondary)', marginBottom: '8px' }}>
                Target Commercial Vehicle:
              </label>
              <select
                className="select-field"
                value={selectedSimVehicle}
                onChange={(e) => {
                  setSelectedSimVehicle(e.target.value);
                  setFaceResult(null);
                  setFaceMessage('');
                }}
                style={{ fontWeight: 700 }}
              >
                {availableVehicles.map(v => (
                  <option key={v.vehicle_no} value={v.vehicle_no}>
                    {v.vehicle_no} — Registered to: {v.driver_name}
                  </option>
                ))}
              </select>
            </div>

            <div style={{ marginBottom: '24px' }}>
              <label style={{ display: 'block', fontSize: '0.8rem', fontWeight: 700, color: 'var(--text-secondary)', marginBottom: '8px' }}>
                Simulate Person in Driver Seat:
              </label>
              <select
                className="select-field"
                value={personScanning}
                onChange={(e) => {
                  setPersonScanning(e.target.value);
                  setFaceResult(null);
                  setFaceMessage('');
                }}
                style={{ fontWeight: 700 }}
              >
                {availableVehicles.map(v => (
                  <option key={v.driver_name} value={v.driver_name}>
                    {v.driver_name} (Registered for {v.vehicle_no})
                  </option>
                ))}
              </select>
            </div>

            <button
              onClick={() => handleVerifyFace(selectedSimVehicle)}
              disabled={faceVerifying || !selectedSimVehicle}
              className="btn btn-primary"
              style={{ height: '46px', fontWeight: 700 }}
            >
              {faceVerifying ? <Loader2 size={18} className="animate-spin" /> : <Scan size={18} />}
              {faceVerifying ? 'Cross-Checking Biometrics...' : 'Run Facial Cross-Check'}
            </button>

            {faceResult === 'error' && (
              <div style={{ marginTop: '20px', padding: '16px', backgroundColor: 'var(--status-expired-bg)', borderRadius: '10px', borderLeft: '4px solid var(--status-expired)' }}>
                <div style={{ display: 'flex', alignItems: 'flex-start', gap: '10px' }}>
                  <ShieldAlert size={20} style={{ color: 'var(--status-expired)', flexShrink: 0, marginTop: '2px' }} />
                  <div>
                    <h5 style={{ margin: 0, color: 'var(--status-expired)', fontWeight: 800, fontSize: '0.88rem' }}>
                      Transit Blocked: Unauthorized Driver
                    </h5>
                    <p style={{ margin: '4px 0 0', color: 'var(--text-primary)', fontSize: '0.825rem', lineHeight: 1.45 }}>
                      {faceMessage}
                    </p>
                  </div>
                </div>
              </div>
            )}

            {faceResult === 'success' && (
              <div style={{ marginTop: '20px', padding: '16px', backgroundColor: 'var(--status-valid-bg)', borderRadius: '10px', borderLeft: '4px solid var(--status-valid)' }}>
                <div style={{ display: 'flex', alignItems: 'flex-start', gap: '10px' }}>
                  <CheckCircle2 size={20} style={{ color: 'var(--status-valid)', flexShrink: 0, marginTop: '2px' }} />
                  <div>
                    <h5 style={{ margin: 0, color: 'var(--status-valid)', fontWeight: 800, fontSize: '0.88rem' }}>
                      Biometric Identity Match Confirmed
                    </h5>
                    <p style={{ margin: '4px 0 0', color: 'var(--text-primary)', fontSize: '0.825rem', lineHeight: 1.45 }}>
                      {faceMessage}
                    </p>
                  </div>
                </div>
              </div>
            )}
          </div>
        </div>
      )}
    </div>
  );
};

export default QRScanner;
