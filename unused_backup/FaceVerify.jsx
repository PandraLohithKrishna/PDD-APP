import React, { useState, useEffect } from 'react';
import { User, ShieldCheck, Camera, Loader2, Info, CheckCircle2, ShieldAlert, AlertTriangle, ArrowLeft } from 'lucide-react';

const FaceVerify = ({ activeVehicle }) => {
  const [verifying, setVerifying] = useState(false);
  const [result, setResult] = useState(null); // null, 'success', 'failed'
  const [showInfo, setShowInfo] = useState(true);

  const handleVerify = () => {
    setVerifying(true);
    setResult(null);

    // Simulate Face Scan
    setTimeout(() => {
      setVerifying(false);
      setResult('success');
    }, 3000);
  };

  const reset = () => {
    setVerifying(false);
    setResult(null);
  };

  return (
    <div className="animate-fade-in">
      <header className="page-header">
        <h1>Face Verification</h1>
        <p>Biometric authentication for border clearance</p>
      </header>

      {showInfo && !result && (
        <div className="info-box animate-slide-up">
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start' }}>
            <div className="info-box-title">
              <ShieldCheck size={18} />
              Secure Biometric Scan
            </div>
            <button
              onClick={() => setShowInfo(false)}
              style={{ background: 'none', border: 'none', cursor: 'pointer', color: 'var(--text-tertiary)' }}
            >
              &times;
            </button>
          </div>
          <p className="info-box-text" style={{ marginTop: '4px' }}>
            Ensure you are in a well-lit area. This scan will verify your identity against the registered driver database for vehicle {activeVehicle}.
          </p>
        </div>
      )}

      <div className="card animate-slide-up" style={{ textAlign: 'center', padding: '48px 32px' }}>
        {!result ? (
          <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center' }}>
            <div style={{
              width: '240px',
              height: '240px',
              borderRadius: '50%',
              border: '4px solid var(--primary)',
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'center',
              backgroundColor: 'rgba(0,0,0,0.02)',
              marginBottom: '32px',
              position: 'relative',
              overflow: 'hidden'
            }}>
              {verifying ? (
                <>
                  <Loader2 className="animate-spin" size={64} style={{ color: 'var(--primary)' }} />
                  <div style={{
                    position: 'absolute',
                    top: 0,
                    left: 0,
                    width: '100%',
                    height: '2px',
                    backgroundColor: 'var(--primary)',
                    boxShadow: '0 0 15px 2px var(--primary-light)',
                    animation: 'scan-line 2s linear infinite'
                  }}></div>
                </>
              ) : (
                <Camera size={64} style={{ color: 'var(--text-tertiary)' }} />
              )}
            </div>

            <h3 style={{ fontSize: '1.5rem', marginBottom: '12px' }}>
              {verifying ? 'Scanning Face...' : 'Position your face in the circle'}
            </h3>
            <p style={{ color: 'var(--text-secondary)', marginBottom: '32px', maxWidth: '360px' }}>
              {verifying ? 'Extracting biometric features and matching with VAHAN records...' : 'Keep your phone at eye level and remove any sunglasses or masks.'}
            </p>

            <button
              onClick={handleVerify}
              className="btn btn-primary"
              style={{ maxWidth: '280px' }}
              disabled={verifying}
            >
              {verifying ? 'Processing...' : 'Start Verification'}
            </button>
          </div>
        ) : (
          <div className="animate-scale-up">
            <div style={{
              width: '100px',
              height: '100px',
              borderRadius: '50%',
              backgroundColor: result === 'success' ? 'rgba(16, 185, 129, 0.1)' : 'rgba(239, 68, 68, 0.1)',
              color: result === 'success' ? 'var(--status-green)' : 'var(--status-red)',
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'center',
              margin: '0 auto 24px'
            }}>
              {result === 'success' ? <ShieldCheck size={48} /> : <ShieldAlert size={48} />}
            </div>

            <h2 style={{ fontSize: '2rem', marginBottom: '8px' }}>
              {result === 'success' ? 'Identity Verified' : 'Verification Failed'}
            </h2>
            <p style={{ color: 'var(--text-secondary)', marginBottom: '32px' }}>
              {result === 'success'
                ? 'Your face profile matches the registered driver for this vehicle. Transit permission updated.'
                : 'Face match failed. Please ensure better lighting and try again.'}
            </p>

            <div style={{ display: 'flex', gap: '16px', justifyContent: 'center' }}>
              <button onClick={reset} className="btn btn-outline" style={{ maxWidth: '200px' }}>
                Try Again
              </button>
              {result === 'success' && (
                <button onClick={() => window.history.back()} className="btn btn-primary" style={{ maxWidth: '200px' }}>
                  Return to Home
                </button>
              )}
            </div>
          </div>
        )}
      </div>

      <style>{`
        @keyframes scan-line {
          0% { transform: translateY(0); }
          50% { transform: translateY(240px); }
          100% { transform: translateY(0); }
        }
      `}</style>
    </div>
  );
};

export default FaceVerify;
