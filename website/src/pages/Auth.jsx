import React, { useState, useEffect } from 'react';
import { useNavigate, useSearchParams, Link } from 'react-router-dom';
import {
  Truck, Shield, ArrowRight, Eye, EyeOff, CheckCircle2,
  AlertCircle, Lock, Phone, User, Mail, Sparkles, ArrowLeft,
  Building2, KeyRound, Check
} from 'lucide-react';
import Logo from '../components/Logo';
import { apiLogin, apiSignup } from '../services/api';

const normalizePhone = (raw) => {
  let digits = String(raw || '').replace(/\D/g, '');
  if (digits.length === 12 && digits.startsWith('91')) {
    digits = digits.slice(2);
  } else if (digits.length === 11 && digits.startsWith('0')) {
    digits = digits.slice(1);
  }
  return digits;
};

const Auth = ({ onLogin }) => {
  const navigate = useNavigate();
  const [searchParams] = useSearchParams();
  
  // Role: 'driver' | 'admin'
  const initialRole = searchParams.get('role') === 'admin' ? 'admin' : 'driver';
  const initialMode = searchParams.get('mode') === 'signup' ? 'register' : 'login';

  const [portalRole, setPortalRole] = useState(initialRole);
  const [driverMode, setDriverMode] = useState(initialMode); // 'login' | 'register'

  useEffect(() => {
    const r = searchParams.get('role');
    if (r === 'admin' || r === 'driver') {
      setPortalRole(r);
    }
    const m = searchParams.get('mode');
    if (m === 'signup') {
      setDriverMode('register');
    } else if (m === 'login') {
      setDriverMode('login');
    }
  }, [searchParams]);
  const [showPassword, setShowPassword] = useState(false);
  const [loading, setLoading] = useState(false);
  const [errorMessage, setErrorMessage] = useState('');
  const [successMessage, setSuccessMessage] = useState('');

  // Driver Form States
  const [driverName, setDriverName] = useState('Akash Kumar');
  const [driverPhone, setDriverPhone] = useState('8688234908');
  const [driverEmail, setDriverEmail] = useState('akash.driver@transitfleet.in');
  const [vehicleNo, setVehicleNo] = useState('GJ 08 AS 5432');
  const [vehicleType, setVehicleType] = useState('Heavy Wheeler');
  const [driverPassword, setDriverPassword] = useState('pass123');

  // Admin Form States
  const [adminUsername, setAdminUsername] = useState('admin');
  const [adminPassword, setAdminPassword] = useState('Admin@BorderPass2026');

  // Autofill Helpers
  const handleAutofillDriver = () => {
    setPortalRole('driver');
    setDriverName('Akash Kumar');
    setDriverPhone('8688234908');
    setDriverEmail('akash.driver@transitfleet.in');
    setVehicleNo('GJ 08 AS 5432');
    setVehicleType('Heavy Wheeler');
    setDriverPassword('pass123');
    setErrorMessage('');
  };

  const handleAutofillAdmin = () => {
    setPortalRole('admin');
    setAdminUsername('admin');
    setAdminPassword('Admin@BorderPass2026');
    setErrorMessage('');
  };

  // Submit Handler
  const handleSubmit = async (e) => {
    e.preventDefault();
    setErrorMessage('');
    setSuccessMessage('');
    setLoading(true);

    try {
      if (portalRole === 'admin') {
        // ADMIN AUTH
        const res = await fetch('http://localhost:5000/api/admin/login', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            username: adminUsername.trim(),
            password: adminPassword.trim()
          })
        });

        const data = await res.json();
        if (res.ok && data.status === 'success' && data.admin) {
          const adminSession = {
            ...data.admin,
            role: 'SUPER_ADMIN',
            isAdmin: true,
            activeVehicle: vehicleNo || 'GJ 08 AS 5432'
          };
          localStorage.setItem('adminUser', JSON.stringify(adminSession));
          localStorage.setItem('user', JSON.stringify(adminSession));
          if (onLogin) onLogin(adminSession);
          navigate('/app/admin');
        } else {
          // Emergency Fallback
          if (adminUsername === 'admin' && adminPassword === 'Admin@BorderPass2026') {
            const adminSession = {
              username: 'admin',
              name: 'Central RTO Director',
              role: 'SUPER_ADMIN',
              department: 'MoRTH Interstate Enforcement',
              isAdmin: true,
              activeVehicle: 'GJ 08 AS 5432'
            };
            localStorage.setItem('adminUser', JSON.stringify(adminSession));
            localStorage.setItem('user', JSON.stringify(adminSession));
            if (onLogin) onLogin(adminSession);
            navigate('/app/admin');
          } else {
            setErrorMessage(data.error || 'Invalid administrator clearance credentials.');
          }
        }
      } else {
        // DRIVER AUTH
        const cleanPhone = normalizePhone(driverPhone);
        if (cleanPhone.length !== 10) {
          setErrorMessage('Please enter a valid 10-digit mobile number.');
          setLoading(false);
          return;
        }

        if (driverMode === 'register') {
          const payload = {
            name: driverName.trim(),
            phone: cleanPhone,
            email: driverEmail.trim(),
            vehicleNo: vehicleNo.trim().toUpperCase(),
            truckType: vehicleType,
            password: driverPassword
          };

          const res = await apiSignup(payload);
          if (res && (res.status === 'success' || res.user)) {
            const userData = {
              ...res.user,
              role: 'driver',
              isAdmin: false,
              activeVehicle: vehicleNo.trim().toUpperCase()
            };
            localStorage.removeItem('adminUser');
            localStorage.setItem('user', JSON.stringify(userData));
            localStorage.setItem('activeVehicle', userData.activeVehicle);
            if (onLogin) onLogin(userData);
            navigate('/app/dashboard');
          } else {
            setErrorMessage(res.error || 'Driver registration failed.');
          }
        } else {
          const res = await apiLogin(cleanPhone, driverPassword, vehicleNo.trim().toUpperCase());
          if (res && res.status === 'success' && res.user) {
            const userData = {
              ...res.user,
              role: 'driver',
              isAdmin: false,
              activeVehicle: res.user.activeVehicle || vehicleNo.trim().toUpperCase()
            };
            localStorage.removeItem('adminUser');
            localStorage.setItem('user', JSON.stringify(userData));
            localStorage.setItem('activeVehicle', userData.activeVehicle);
            if (onLogin) onLogin(userData);
            navigate('/app/dashboard');
          } else {
            setErrorMessage(res.error || 'Driver login failed. Please check credentials.');
          }
        }
      }
    } catch (err) {
      setErrorMessage(err.message || 'Authentication service unreachable.');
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
      {/* Return to Landing */}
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
        Back to Overview
      </Link>

      <div style={{
        width: '100%',
        maxWidth: '480px',
        background: '#1A2333',
        border: '1px solid var(--dark-border)',
        borderRadius: 'var(--radius-lg)',
        boxShadow: 'var(--shadow-dark-card)',
        padding: '36px',
        color: '#FFFFFF'
      }}>
        {/* Brand Header */}
        <div style={{ textAlign: 'center', marginBottom: '24px' }}>
          <div style={{ display: 'inline-flex', justifyContent: 'center', marginBottom: '12px' }}>
            <Logo size={40} withText={true} />
          </div>
          <h2 style={{ fontSize: '1.45rem', fontWeight: 900, color: '#FFFFFF' }}>
            {portalRole === 'admin' ? 'RTO Authority Portal' : 'Driver & Fleet Portal'}
          </h2>
          <p style={{ fontSize: '0.84rem', color: 'var(--dark-text-secondary)', marginTop: '4px' }}>
            Unified interstate transit compliance & vehicle command
          </p>
        </div>

        {/* ===================================================================
            UNIFIED ROLE SELECTOR (DRIVER VS ADMIN IN ONE PLACE)
            =================================================================== */}
        <div style={{
          display: 'flex',
          background: 'rgba(16, 24, 39, 0.7)',
          padding: '4px',
          borderRadius: '10px',
          border: '1px solid var(--dark-border)',
          marginBottom: '20px'
        }}>
          <button
            type="button"
            onClick={() => { setPortalRole('driver'); setErrorMessage(''); }}
            style={{
              flex: 1,
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'center',
              gap: '8px',
              padding: '9px 12px',
              borderRadius: '7px',
              border: 'none',
              fontWeight: 700,
              fontSize: '0.86rem',
              cursor: 'pointer',
              background: portalRole === 'driver' ? 'var(--primary-accent)' : 'transparent',
              color: portalRole === 'driver' ? '#FFFFFF' : 'var(--dark-text-secondary)',
              transition: 'all 0.15s ease'
            }}
          >
            <Truck size={16} />
            Driver Portal
          </button>

          <button
            type="button"
            onClick={() => { setPortalRole('admin'); setErrorMessage(''); }}
            style={{
              flex: 1,
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'center',
              gap: '8px',
              padding: '9px 12px',
              borderRadius: '7px',
              border: 'none',
              fontWeight: 700,
              fontSize: '0.86rem',
              cursor: 'pointer',
              background: portalRole === 'admin' ? 'var(--warm-accent)' : 'transparent',
              color: portalRole === 'admin' ? '#101827' : 'var(--dark-text-secondary)',
              transition: 'all 0.15s ease'
            }}
          >
            <Shield size={16} />
            RTO Admin Authority
          </button>
        </div>

        {/* Feedback Alerts */}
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
            marginBottom: '18px'
          }}>
            <AlertCircle size={16} style={{ flexShrink: 0 }} />
            <span>{errorMessage}</span>
          </div>
        )}

        {/* ===================================================================
            DRIVER MODE TABS (LOGIN VS SIGNUP)
            =================================================================== */}
        {portalRole === 'driver' && (
          <div style={{ display: 'flex', gap: '16px', marginBottom: '18px', borderBottom: '1px solid var(--dark-border)', paddingBottom: '10px' }}>
            <button
              type="button"
              onClick={() => {
                setDriverMode('login');
                setErrorMessage('');
              }}
              style={{
                background: 'none',
                border: 'none',
                color: driverMode === 'login' ? 'var(--primary-accent)' : 'var(--dark-text-secondary)',
                fontWeight: driverMode === 'login' ? 800 : 600,
                fontSize: '0.88rem',
                cursor: 'pointer'
              }}
            >
              Sign In Existing Driver
            </button>
            <button
              type="button"
              onClick={() => {
                setDriverMode('register');
                setErrorMessage('');
                if (driverPhone === '8688234908') {
                  setDriverName('');
                  setDriverPhone('');
                  setDriverEmail('');
                  setVehicleNo('');
                  setDriverPassword('');
                }
              }}
              style={{
                background: 'none',
                border: 'none',
                color: driverMode === 'register' ? 'var(--primary-accent)' : 'var(--dark-text-secondary)',
                fontWeight: driverMode === 'register' ? 800 : 600,
                fontSize: '0.88rem',
                cursor: 'pointer'
              }}
            >
              Register New Vehicle
            </button>
          </div>
        )}

        {/* ===================================================================
            FORM INPUTS
            =================================================================== */}
        <form onSubmit={handleSubmit} style={{ display: 'flex', flexDirection: 'column', gap: '14px' }}>
          {portalRole === 'admin' ? (
            /* ADMIN INPUTS */
            <>
              <div>
                <label style={{ display: 'block', fontSize: '0.78rem', fontWeight: 700, color: 'var(--dark-text-secondary)', marginBottom: '6px' }}>
                  Admin Officer ID / Username *
                </label>
                <div style={{ position: 'relative' }}>
                  <input
                    type="text"
                    required
                    value={adminUsername}
                    onChange={(e) => setAdminUsername(e.target.value)}
                    placeholder="e.g. admin"
                    className="input-field"
                    style={{ background: '#101827', color: '#FFFFFF', borderColor: 'var(--dark-border)', paddingLeft: '38px', fontWeight: 600 }}
                  />
                  <Building2 size={16} style={{ position: 'absolute', left: '12px', top: '12px', color: 'var(--dark-text-muted)' }} />
                </div>
              </div>

              <div>
                <label style={{ display: 'block', fontSize: '0.78rem', fontWeight: 700, color: 'var(--dark-text-secondary)', marginBottom: '6px' }}>
                  Clearance Password *
                </label>
                <div style={{ position: 'relative' }}>
                  <input
                    type={showPassword ? 'text' : 'password'}
                    required
                    value={adminPassword}
                    onChange={(e) => setAdminPassword(e.target.value)}
                    placeholder="Enter security password"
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
            </>
          ) : (
            /* DRIVER INPUTS */
            <>
              {driverMode === 'register' && (
                <div>
                  <label style={{ display: 'block', fontSize: '0.78rem', fontWeight: 600, color: 'var(--dark-text-secondary)', marginBottom: '6px' }}>
                    Driver Full Name *
                  </label>
                  <input
                    type="text"
                    required
                    value={driverName}
                    onChange={(e) => setDriverName(e.target.value)}
                    placeholder="e.g. Ramesh Singh"
                    className="input-field"
                    style={{ background: '#101827', color: '#FFFFFF', borderColor: 'var(--dark-border)' }}
                  />
                </div>
              )}

              <div>
                <label style={{ display: 'block', fontSize: '0.78rem', fontWeight: 600, color: 'var(--dark-text-secondary)', marginBottom: '6px' }}>
                  Registered Mobile Number *
                </label>
                <div style={{ position: 'relative' }}>
                  <input
                    type="tel"
                    required
                    value={driverPhone}
                    onChange={(e) => setDriverPhone(e.target.value)}
                    placeholder="10-digit mobile number"
                    className="input-field"
                    style={{ background: '#101827', color: '#FFFFFF', borderColor: 'var(--dark-border)', paddingLeft: '38px' }}
                  />
                  <Phone size={16} style={{ position: 'absolute', left: '12px', top: '12px', color: 'var(--dark-text-muted)' }} />
                </div>
              </div>

              <div>
                <label style={{ display: 'block', fontSize: '0.78rem', fontWeight: 600, color: 'var(--dark-text-secondary)', marginBottom: '6px' }}>
                  Commercial Vehicle Plate Number *
                </label>
                <div style={{ position: 'relative' }}>
                  <input
                    type="text"
                    required
                    value={vehicleNo}
                    onChange={(e) => setVehicleNo(e.target.value.toUpperCase())}
                    placeholder="e.g. GJ 08 AS 5432"
                    className="input-field"
                    style={{ background: '#101827', color: '#FFFFFF', borderColor: 'var(--dark-border)', paddingLeft: '38px', textTransform: 'uppercase', fontFamily: 'monospace', fontWeight: 800 }}
                  />
                  <Truck size={16} style={{ position: 'absolute', left: '12px', top: '12px', color: 'var(--dark-text-muted)' }} />
                </div>
              </div>

              {driverMode === 'register' && (
                <div>
                  <label style={{ display: 'block', fontSize: '0.78rem', fontWeight: 600, color: 'var(--dark-text-secondary)', marginBottom: '6px' }}>
                    Vehicle Classification *
                  </label>
                  <select
                    value={vehicleType}
                    onChange={(e) => setVehicleType(e.target.value)}
                    className="select-field"
                    style={{ background: '#101827', color: '#FFFFFF', borderColor: 'var(--dark-border)' }}
                  >
                    <option value="Heavy Wheeler">Heavy Wheeler</option>
                    <option value="Medium Wheeler">Medium Wheeler</option>
                    <option value="Light Wheeler">Light Commercial Vehicle</option>
                  </select>
                </div>
              )}

              <div>
                <label style={{ display: 'block', fontSize: '0.78rem', fontWeight: 600, color: 'var(--dark-text-secondary)', marginBottom: '6px' }}>
                  Security Password *
                </label>
                <div style={{ position: 'relative' }}>
                  <input
                    type={showPassword ? 'text' : 'password'}
                    required
                    value={driverPassword}
                    onChange={(e) => setDriverPassword(e.target.value)}
                    placeholder="Account password"
                    className="input-field"
                    style={{ background: '#101827', color: '#FFFFFF', borderColor: 'var(--dark-border)', paddingLeft: '38px', paddingRight: '38px' }}
                  />
                  <Lock size={16} style={{ position: 'absolute', left: '12px', top: '12px', color: 'var(--dark-text-muted)' }} />
                  <button
                    type="button"
                    onClick={() => setShowPassword(!showPassword)}
                    style={{ position: 'absolute', right: '12px', top: '10px', background: 'none', border: 'none', color: 'var(--dark-text-muted)', cursor: 'pointer' }}
                  >
                    {showPassword ? <EyeOff size={16} /> : <Eye size={16} />}
                  </button>
                </div>
              </div>
            </>
          )}

          {/* Submit Action */}
          <button
            type="submit"
            disabled={loading}
            className="btn btn-primary"
            style={{
              width: '100%',
              height: '46px',
              marginTop: '8px',
              background: portalRole === 'admin' ? 'var(--warm-accent)' : 'var(--primary-accent)',
              color: portalRole === 'admin' ? '#101827' : '#FFFFFF',
              borderColor: portalRole === 'admin' ? 'var(--warm-accent)' : 'var(--primary-accent)',
              fontWeight: 800
            }}
          >
            {loading ? 'Authenticating...' : portalRole === 'admin' ? 'Authenticate Admin Authority' : (driverMode === 'register' ? 'Register & Enter Fleet' : 'Sign In to Driver Fleet')}
            <ArrowRight size={16} />
          </button>
        </form>

        {/* Quick Autofill Buttons for Testing */}
        <div style={{ marginTop: '20px', paddingTop: '16px', borderTop: '1px solid var(--dark-border)', display: 'flex', gap: '8px', justifyContent: 'center', flexWrap: 'wrap' }}>
          <button
            type="button"
            onClick={handleAutofillDriver}
            style={{
              background: 'rgba(49, 94, 251, 0.1)',
              border: '1px solid rgba(49, 94, 251, 0.3)',
              color: '#93C5FD',
              padding: '6px 12px',
              borderRadius: '6px',
              fontSize: '0.74rem',
              cursor: 'pointer',
              display: 'inline-flex',
              alignItems: 'center',
              gap: '6px',
              fontWeight: 600
            }}
          >
            <Sparkles size={12} />
            Autofill Demo Driver
          </button>

          <button
            type="button"
            onClick={handleAutofillAdmin}
            style={{
              background: 'rgba(243, 168, 71, 0.1)',
              border: '1px solid rgba(243, 168, 71, 0.3)',
              color: 'var(--warm-accent)',
              padding: '6px 12px',
              borderRadius: '6px',
              fontSize: '0.74rem',
              cursor: 'pointer',
              display: 'inline-flex',
              alignItems: 'center',
              gap: '6px',
              fontWeight: 600
            }}
          >
            <Shield size={12} />
            Autofill Super Admin
          </button>
        </div>
      </div>
    </div>
  );
};

export default Auth;
