import { useState, useEffect, useCallback } from 'react';
import { useParams, Link, useSearchParams } from 'react-router-dom';
import {
  ShieldCheck, ShieldAlert, AlertTriangle, FileText,
  RefreshCw, Loader2, Truck, Phone, User, ArrowLeft
} from 'lucide-react';
import { QRCodeSVG } from 'qrcode.react';
import { verifyCheckpostPass } from '../services/api';
import { evaluateComplianceSignal } from '../utils/complianceSignal';
import { determineDocumentStatusClient } from '../utils/offlineDocVault';

const OfficerVerify = () => {
  const { vehicleNo } = useParams();
  const [searchParams] = useSearchParams();
  const decodedVehicle = decodeURIComponent(vehicleNo || '').trim().toUpperCase();
  const passToken = searchParams.get('token') || '';

  const [compliance, setCompliance] = useState(null);
  const [docs, setDocs] = useState([]);
  const [loading, setLoading] = useState(true);
  const [notFound, setNotFound] = useState(false);

  const loadVerification = useCallback(async () => {
    if (!decodedVehicle) return;
    setLoading(true);
    setNotFound(false);
    try {
      const res = await verifyCheckpostPass(decodedVehicle, passToken);

      if (res && res.status === 'success' && res.compliance_status) {
        setCompliance(res);
        setDocs(res.documents || []);
      } else {
        setCompliance(null);
        setDocs([]);
        setNotFound(true);
      }
    } catch {
      setNotFound(true);
    } finally {
      setLoading(false);
    }
  }, [decodedVehicle, passToken]);

  useEffect(() => {
    let active = true;
    const init = async () => {
      if (!decodedVehicle) return;
      try {
        const res = await verifyCheckpostPass(decodedVehicle, passToken);
        if (!active) return;
        if (res && res.status === 'success' && res.compliance_status) {
          setCompliance(res);
          setDocs(res.documents || []);
          setNotFound(false);
        } else {
          setCompliance(null);
          setDocs([]);
          setNotFound(true);
        }
      } catch {
        if (active) setNotFound(true);
      } finally {
        if (active) setLoading(false);
      }
    };
    init();
    return () => {
      active = false;
    };
  }, [decodedVehicle, passToken]);

  const signal = evaluateComplianceSignal(compliance, docs, notFound);

  return (
    <div style={{
      minHeight: '100vh',
      background: '#0F172A',
      padding: '20px 16px 40px',
      display: 'flex',
      flexDirection: 'column',
      alignItems: 'center'
    }}>
      <div style={{ width: '100%', maxWidth: '520px' }}>
        {/* Top Officer Header */}
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '16px', color: '#E2E8F0' }}>
          <span style={{ fontSize: '0.75rem', fontWeight: 800, letterSpacing: '0.08em', textTransform: 'uppercase' }}>
            BORDERPASS • OFFICER CHECKPOST VERIFIER
          </span>
          <button
            onClick={loadVerification}
            disabled={loading}
            style={{
              display: 'inline-flex',
              alignItems: 'center',
              gap: '6px',
              background: 'rgba(255,255,255,0.1)',
              border: '1px solid rgba(255,255,255,0.2)',
              color: '#FFFFFF',
              padding: '6px 12px',
              borderRadius: '999px',
              fontSize: '0.75rem',
              fontWeight: 700,
              cursor: 'pointer'
            }}
          >
            <RefreshCw size={13} className={loading ? 'animate-spin' : ''} />
            Refresh
          </button>
        </div>

        {loading ? (
          <div style={{
            background: '#FFFFFF',
            borderRadius: '20px',
            padding: '56px 24px',
            textAlign: 'center'
          }}>
            <Loader2 size={42} className="animate-spin" style={{ color: '#315EFB', margin: '0 auto' }} />
            <p style={{ marginTop: '14px', color: '#475569', fontWeight: 600 }}>
              Checking live expiry dates for {decodedVehicle}...
            </p>
          </div>
        ) : (
          <div style={{
            background: '#FFFFFF',
            borderRadius: '22px',
            overflow: 'hidden',
            boxShadow: '0 24px 48px rgba(0,0,0,0.35)'
          }}>
            {/* Full-Width Officer Traffic-Signal Verdict Banner */}
            <div style={{
              background: signal.bannerBg,
              padding: '28px 24px',
              color: '#FFFFFF',
              textAlign: 'center'
            }}>
              <div style={{
                width: '64px',
                height: '64px',
                borderRadius: '50%',
                background: 'rgba(255,255,255,0.2)',
                display: 'flex',
                alignItems: 'center',
                justifyContent: 'center',
                margin: '0 auto 12px'
              }}>
                {signal.signalColor === 'GREEN' ? (
                  <ShieldCheck size={36} color="#FFFFFF" />
                ) : signal.signalColor === 'YELLOW' ? (
                  <AlertTriangle size={36} color="#FFFFFF" />
                ) : (
                  <ShieldAlert size={36} color="#FFFFFF" />
                )}
              </div>

              <div style={{
                display: 'inline-block',
                padding: '4px 12px',
                borderRadius: '999px',
                background: 'rgba(0,0,0,0.22)',
                fontSize: '0.75rem',
                fontWeight: 800,
                letterSpacing: '0.08em',
                marginBottom: '8px'
              }}>
                {signal.signalTitle}
              </div>

              <h1 style={{ fontSize: '1.75rem', fontWeight: 900, margin: '4px 0', letterSpacing: '0.02em', color: '#FFFFFF' }}>
                {decodedVehicle}
              </h1>
              <p style={{ margin: '6px 0 0', fontSize: '0.92rem', fontWeight: 700, opacity: 0.95 }}>
                {signal.signalAction}
              </p>
              <p style={{ margin: '6px 0 0', fontSize: '0.8rem', opacity: 0.9 }}>
                {signal.signalHint}
              </p>
            </div>

            {/* Officer Generated Signal Badge + Driver Info */}
            <div style={{ padding: '22px' }}>
              <div style={{
                display: 'flex',
                alignItems: 'center',
                gap: '16px',
                padding: '14px',
                background: '#F8FAFC',
                borderRadius: '14px',
                border: `2px solid ${signal.frameBorder}`,
                marginBottom: '18px'
              }}>
                <div style={{
                  padding: '6px',
                  background: '#FFFFFF',
                  borderRadius: '10px',
                  border: `2px solid ${signal.frameBorder}`,
                  flexShrink: 0
                }}>
                  <QRCodeSVG
                    value={JSON.stringify({ vehicleNo: decodedVehicle, signalColor: signal.signalColor, status: signal.code })}
                    size={76}
                    bgColor="#FFFFFF"
                    fgColor={signal.qrFgColor}
                    level="M"
                  />
                </div>
                <div style={{ fontSize: '0.82rem', color: '#334155', display: 'flex', flexDirection: 'column', gap: '5px' }}>
                  <div style={{ display: 'flex', alignItems: 'center', gap: '6px', fontWeight: 800, color: signal.pillText }}>
                    <Truck size={15} />
                    <span>Signal Status: {signal.signalColor}</span>
                  </div>
                  <div style={{ display: 'flex', alignItems: 'center', gap: '6px' }}>
                    <User size={14} color="#64748B" />
                    <span>Driver: <strong>{compliance?.driver_name || 'Unregistered'}</strong></span>
                  </div>
                  <div style={{ display: 'flex', alignItems: 'center', gap: '6px' }}>
                    <Phone size={14} color="#64748B" />
                    <span>Contact: <strong>{compliance?.driver_phone || '---'}</strong></span>
                  </div>
                </div>
              </div>

              {/* Certificate Expiry Breakdown */}
              <h3 style={{ fontSize: '0.75rem', fontWeight: 800, color: '#64748B', letterSpacing: '0.06em', textTransform: 'uppercase', marginBottom: '10px' }}>
                Certificate Expiry Audit
              </h3>

              <div style={{ display: 'flex', flexDirection: 'column', gap: '8px' }}>
                {docs.length === 0 ? (
                  <div style={{ padding: '16px', textAlign: 'center', background: '#FEF2F2', borderRadius: '10px', color: '#B91C1C', fontSize: '0.84rem', fontWeight: 700 }}>
                    No valid certificates found on file for {decodedVehicle}.
                  </div>
                ) : (
                  docs.map((doc, idx) => {
                    const st = doc.expiry ? determineDocumentStatusClient(doc.expiry) : (doc.status || 'valid');
                    const isExp = st === 'expired' || st === 'invalid' || doc.admin_status === 'rejected';
                    const isSoon = !isExp && st === 'expiring';

                    return (
                      <div key={idx} style={{
                        display: 'flex',
                        justifyContent: 'space-between',
                        alignItems: 'center',
                        padding: '10px 12px',
                        borderRadius: '10px',
                        background: '#F8FAFC',
                        border: '1px solid #E2E8F0'
                      }}>
                        <div style={{ display: 'flex', alignItems: 'center', gap: '10px' }}>
                          <FileText size={18} color={isExp ? '#DC2626' : (isSoon ? '#D97706' : '#16A34A')} />
                          <div>
                            <div style={{ fontWeight: 700, fontSize: '0.88rem', color: '#0F172A' }}>
                              {doc.name || doc.type}
                            </div>
                            <div style={{ fontSize: '0.74rem', color: isExp ? '#DC2626' : '#64748B' }}>
                              Expiry: <strong>{doc.expiry || '---'}</strong>
                            </div>
                          </div>
                        </div>

                        <span className={`badge ${isExp ? 'badge-expired' : (isSoon ? 'badge-expiring' : 'badge-valid')}`}>
                          {isExp ? 'Expired' : (isSoon ? 'Expiring Soon' : 'Valid')}
                        </span>
                      </div>
                    );
                  })
                )}
              </div>

              <div style={{ marginTop: '20px', textAlign: 'center' }}>
                <Link
                  to="/app/qr"
                  style={{
                    display: 'inline-flex',
                    alignItems: 'center',
                    gap: '6px',
                    fontSize: '0.8rem',
                    fontWeight: 700,
                    color: '#315EFB',
                    textDecoration: 'none'
                  }}
                >
                  <ArrowLeft size={14} /> Open Checkpost Plaza Terminal
                </Link>
              </div>
            </div>
          </div>
        )}
      </div>
    </div>
  );
};

export default OfficerVerify;
