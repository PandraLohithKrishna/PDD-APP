import { useState } from 'react';
import { useNavigate, Link } from 'react-router-dom';
import {
  Shield, ArrowRight, Eye, EyeOff, AlertCircle,
  KeyRound, Building2, ArrowLeft
} from 'lucide-react';
import { adminLogin } from '../services/api';

const AdminLogin = ({ onAdminLogin }) => {
  const navigate = useNavigate();
  const [username, setUsername] = useState('');
  const [password, setPassword] = useState('');
  const [showPassword, setShowPassword] = useState(false);
  const [loading, setLoading] = useState(false);
  const [errorMessage, setErrorMessage] = useState('');

  const handleSubmit = async (e) => {
    e.preventDefault();
    setErrorMessage('');

    if (!username.trim() || !password.trim()) {
      setErrorMessage('Please provide both administrator identifier and security clearance password.');
      return;
    }

    setLoading(true);
    try {
      const data = await adminLogin(username.trim(), password);
      if (data.ok && data.status === 'success' && data.admin) {
        const adminData = {
          ...data.admin,
          role: data.admin.role || 'SUPER_ADMIN',
          isAdmin: true
        };
        if (onAdminLogin) onAdminLogin(adminData);
        navigate('/admin/dashboard');
      } else {
        setErrorMessage(data.error || 'Access Denied: Invalid clearance credentials or unauthorized terminal.');
      }
    } catch {
      setErrorMessage('Administrative authentication service unreachable.');
    } finally {
      setLoading(false);
    }
  };

  return (
    <div style={{
      minHeight: '100vh',
      display: 'flex',
      alignItems: 'center',
      justifyContent: 'center',
      background: 'radial-gradient(circle at center, #172134 0%, #101827 100%)',
      padding: '40px 20px',
      position: 'relative'
    }}>
      {/* Return to Driver Portal Link */}
      <Link
        to="/"
        style={{
          position: 'absolute',
          top: '24px',
          left: '32px',
          display: 'flex',
          alignItems: 'center',
          gap: '8px',
          color: 'var(--dark-text-secondary)',
          fontSize: '0.85rem',
          fontWeight: 600
        }}
      >
        <ArrowLeft size={16} />
        Back to Public Portal
      </Link>

      <div style={{
        width: '100%',
        maxWidth: '440px',
        background: '#1A2333',
        border: '1px solid rgba(243, 168, 71, 0.3)',
        borderRadius: 'var(--radius-lg)',
        boxShadow: '0 20px 50px -10px rgba(0, 0, 0, 0.6)',
        padding: '38px',
        color: '#FFFFFF'
      }}>
        {/* Authority Header */}
        <div style={{ textAlign: 'center', marginBottom: '28px' }}>
          <div style={{
            display: 'inline-flex',
            alignItems: 'center',
            gap: '8px',
            padding: '6px 14px',
            background: 'rgba(243, 168, 71, 0.12)',
            border: '1px solid rgba(243, 168, 71, 0.3)',
            borderRadius: '999px',
            fontSize: '0.72rem',
            fontWeight: 800,
            color: 'var(--warm-accent)',
            letterSpacing: '0.08em',
            textTransform: 'uppercase',
            marginBottom: '16px'
          }}>
            <Shield size={13} />
            Restricted Government / RTO Clearance
          </div>

          <h2 style={{ fontSize: '1.5rem', fontWeight: 900, color: '#FFFFFF' }}>
            Administrative Command
          </h2>
          <p style={{ fontSize: '0.85rem', color: 'var(--dark-text-secondary)', marginTop: '4px' }}>
            Single-window inspection, document approval & state tax management
          </p>
        </div>

        {errorMessage && (
          <div style={{
            padding: '12px 14px',
            background: 'rgba(239, 68, 68, 0.12)',
            border: '1px solid rgba(239, 68, 68, 0.3)',
            borderRadius: '8px',
            color: '#F87171',
            fontSize: '0.84rem',
            display: 'flex',
            alignItems: 'center',
            gap: '8px',
            marginBottom: '20px'
          }}>
            <AlertCircle size={16} flexShrink={0} />
            <span>{errorMessage}</span>
          </div>
        )}

        <form onSubmit={handleSubmit} style={{ display: 'flex', flexDirection: 'column', gap: '16px' }}>
          <div>
            <label style={{ display: 'block', fontSize: '0.78rem', fontWeight: 700, color: 'var(--dark-text-secondary)', marginBottom: '6px' }}>
              Official Admin Identifier *
            </label>
            <div style={{ position: 'relative' }}>
              <input
                type="text"
                required
                value={username}
                onChange={(e) => setUsername(e.target.value)}
                placeholder="e.g. admin or officer ID"
                className="input-field"
                style={{ background: '#101827', color: '#FFFFFF', borderColor: 'var(--dark-border)', paddingLeft: '38px', fontWeight: 600 }}
              />
              <Building2 size={16} style={{ position: 'absolute', left: '12px', top: '12px', color: 'var(--dark-text-muted)' }} />
            </div>
          </div>

          <div>
            <label style={{ display: 'block', fontSize: '0.78rem', fontWeight: 700, color: 'var(--dark-text-secondary)', marginBottom: '6px' }}>
              Security Clearance Password *
            </label>
            <div style={{ position: 'relative' }}>
              <input
                type={showPassword ? 'text' : 'password'}
                required
                value={password}
                onChange={(e) => setPassword(e.target.value)}
                placeholder="Enterprise clearance password"
                className="input-field"
                style={{ background: '#101827', color: '#FFFFFF', borderColor: 'var(--dark-border)', paddingLeft: '38px', paddingRight: '38px' }}
              />
              <KeyRound size={16} style={{ position: 'absolute', left: '12px', top: '12px', color: 'var(--dark-text-muted)' }} />
              <button
                type="button"
                onClick={() => setShowPassword(!showPassword)}
                style={{ position: 'absolute', right: '12px', top: '10px', background: 'none', border: 'none', color: 'var(--dark-text-muted)', cursor: 'pointer' }}
              >
                {showPassword ? <EyeOff size={16} /> : <Eye size={16} />}
              </button>
            </div>
          </div>

          <button
            type="submit"
            disabled={loading}
            className="btn btn-primary"
            style={{ width: '100%', height: '46px', marginTop: '10px', background: 'var(--warm-accent)', borderColor: 'var(--warm-accent)', color: '#101827', fontWeight: 800 }}
          >
            {loading ? 'Validating Credentials...' : 'Authenticate Administrative Console'}
            <ArrowRight size={16} />
          </button>
        </form>

        <div style={{ marginTop: '24px', textAlign: 'center', fontSize: '0.78rem', color: 'var(--dark-text-muted)' }}>
          Public administrative signup is disabled by MoRTH security policy. Accounts are provisioned through internal agency clearance.
        </div>
      </div>
    </div>
  );
};

export default AdminLogin;

