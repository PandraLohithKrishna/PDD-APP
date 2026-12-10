import React, { useState } from 'react';
import { useNavigate, useSearchParams, Link } from 'react-router-dom';
import {
  Truck, ArrowRight, Eye, EyeOff, ShieldCheck, CheckCircle2,
  AlertCircle, Lock, Phone, User, Mail, Sparkles, ArrowLeft, Shield
} from 'lucide-react';
import Logo from '../components/Logo';
import { apiLogin, apiSignup } from '../services/api';

const DriverAuth = ({ onLogin }) => {
  const navigate = useNavigate();
  const [searchParams] = useSearchParams();
  const initialMode = searchParams.get('mode') === 'signup' ? 'register' : 'login';

  const [mode, setMode] = useState(initialMode); // 'login' | 'register' | 'forgot'
  const [showPassword, setShowPassword] = useState(false);
  const [loading, setLoading] = useState(false);
  const [errorMessage, setErrorMessage] = useState('');
  const [successMessage, setSuccessMessage] = useState('');

  // Form Fields
  const [name, setName] = useState('');
  const [phone, setPhone] = useState('8688234908');
  const [email, setEmail] = useState('');
  const [vehicleNo, setVehicleNo] = useState('GJ 08 AS 5432');
  const [vehicleType, setVehicleType] = useState('Heavy Wheeler');
  const [password, setPassword] = useState('pass123');
  const [confirmPassword, setConfirmPassword] = useState('pass123');

  const handleDemoAutofill = () => {
    setName('Akash Kumar');
    setPhone('8688234908');
    setEmail('akash.driver@transitfleet.in');
    setVehicleNo('GJ 08 AS 5432');
    setVehicleType('Heavy Wheeler');
    setPassword('pass123');
    setConfirmPassword('pass123');
    setErrorMessage('');
  };

  const handleSubmit = async (e) => {
    e.preventDefault();
    setErrorMessage('');
    setSuccessMessage('');

    // Validations
    if (!phone || phone.trim().length < 10) {
      setErrorMessage('Please enter a valid 10-digit mobile number.');
      return;
    }

    if (mode === 'register') {
      if (!name.trim()) {
        setErrorMessage('Driver full name is required.');
        return;
      }
      if (!vehicleNo.trim()) {
        setErrorMessage('Vehicle registration number is required.');
        return;
      }
      const plateRegex = /^[A-Z]{2}\s?[0-9]{2}\s?[A-Z]{1,2}\s?[0-9]{4}$/i;
      if (!plateRegex.test(vehicleNo.trim())) {
        setErrorMessage('Invalid vehicle plate format. Example: GJ 08 AS 5432 or MH 12 AB 1234');
        return;
      }
      if (password !== confirmPassword) {
        setErrorMessage('Passwords do not match.');
        return;
      }
    }

    setLoading(true);
    try {
      if (mode === 'register') {
        const payload = {
          name: name.trim(),
          phone: phone.trim(),
          email: email.trim(),
          vehicleNo: vehicleNo.trim().toUpperCase(),
          truckType: vehicleType,
          password
        };

        const res = await apiSignup(payload);
        if (res && (res.status === 'success' || res.user)) {
          const userData = {
            ...res.user,
            role: 'driver',
            activeVehicle: vehicleNo.trim().toUpperCase()
          };
          localStorage.setItem('user', JSON.stringify(userData));
          localStorage.setItem('activeVehicle', userData.activeVehicle);
          if (onLogin) onLogin(userData);
          navigate('/driver/dashboard');
        } else {
          setErrorMessage(res.error || 'Registration failed. Please try again.');
        }
      } else if (mode === 'login') {
        const res = await apiLogin(phone.trim(), password, vehicleNo.trim().toUpperCase());
        if (res && res.status === 'success' && res.user) {
          const userData = {
            ...res.user,
            role: 'driver',
            activeVehicle: res.user.activeVehicle || vehicleNo.trim().toUpperCase()
          };
          localStorage.setItem('user', JSON.stringify(userData));
          localStorage.setItem('activeVehicle', userData.activeVehicle);
          if (onLogin) onLogin(userData);
          navigate('/driver/dashboard');
        } else {
          setErrorMessage(res.error || 'Login failed. Please verify credentials.');
        }
      } else if (mode === 'forgot') {
        setSuccessMessage('Password reset link sent to registered mobile/email.');
        setTimeout(() => setMode('login'), 2500);
      }
    } catch (err) {
      setErrorMessage(err.message || 'Authentication service offline. Please try again.');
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
      {/* Return Home Link */}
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
        maxWidth: '460px',
        background: '#1A2333',
        border: '1px solid var(--dark-border)',
        borderRadius: 'var(--radius-lg)',
        boxShadow: 'var(--shadow-dark-card)',
        padding: '36px',
        color: '#FFFFFF'
      }}>
        {/* Brand Header */}
        <div style={{ textAlign: 'center', marginBottom: '28px' }}>
          <div style={{ display: 'inline-flex', justifyContent: 'center', marginBottom: '14px' }}>
            <Logo size={40} withText={true} />
          </div>
          <h2 style={{ fontSize: '1.45rem', fontWeight: 800, color: '#FFFFFF' }}>
            {mode === 'register' ? 'Register Commercial Fleet' : mode === 'forgot' ? 'Reset Account Password' : 'Driver Command Sign In'}
          </h2>
          <p style={{ fontSize: '0.86rem', color: 'var(--dark-text-secondary)', marginTop: '4px' }}>
            {mode === 'register' ? 'Create driver profile and enroll vehicle for B-Pass' : 'Access transit permits, route analytics and documents'}
          </p>
        </div>

        {/* Tab Toggle (Login vs Register) */}
        {mode !== 'forgot' && (
          <div style={{
            display: 'flex',
            background: 'rgba(16, 24, 39, 0.6)',
            padding: '4px',
            borderRadius: 'var(--radius-sm)',
            border: '1px solid var(--dark-border)',
            marginBottom: '24px'
          }}>
            <button
              type="button"
              onClick={() => { setMode('login'); setErrorMessage(''); }}
              style={{
                flex: 1,
                padding: '8px',
                border: 'none',
                borderRadius: '6px',
                fontWeight: 600,
                fontSize: '0.85rem',
                cursor: 'pointer',
                background: mode === 'login' ? 'var(--primary-accent)' : 'transparent',
                color: mode === 'login' ? '#FFFFFF' : 'var(--dark-text-secondary)',
                transition: 'all 0.15s ease'
              }}
            >
              Driver Sign In
            </button>
            <button
              type="button"
              onClick={() => { setMode('register'); setErrorMessage(''); }}
              style={{
                flex: 1,
                padding: '8px',
                border: 'none',
                borderRadius: '6px',
                fontWeight: 600,
                fontSize: '0.85rem',
                cursor: 'pointer',
                background: mode === 'register' ? 'var(--primary-accent)' : 'transparent',
                color: mode === 'register' ? '#FFFFFF' : 'var(--dark-text-secondary)',
                transition: 'all 0.15s ease'
              }}
            >
              New Registration
            </button>
          </div>
        )}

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
            marginBottom: '20px'
          }}>
            <AlertCircle size={16} flexShrink={0} />
            <span>{errorMessage}</span>
          </div>
        )}

        {successMessage && (
          <div style={{
            padding: '12px 14px',
            background: 'rgba(15, 157, 145, 0.12)',
            border: '1px solid rgba(15, 157, 145, 0.3)',
            borderRadius: '8px',
            color: 'var(--secondary-accent)',
            fontSize: '0.84rem',
            display: 'flex',
            alignItems: 'center',
            gap: '8px',
            marginBottom: '20px'
          }}>
            <CheckCircle2 size={16} flexShrink={0} />
            <span>{successMessage}</span>
          </div>
        )}

        {/* Authentication Form */}
        <form onSubmit={handleSubmit} style={{ display: 'flex', flexDirection: 'column', gap: '16px' }}>
          {/* Driver Name (Register only) */}
          {mode === 'register' && (
            <div>
              <label style={{ display: 'block', fontSize: '0.78rem', fontWeight: 600, color: 'var(--dark-text-secondary)', marginBottom: '6px' }}>
                Driver Full Name *
              </label>
              <div style={{ position: 'relative' }}>
                <input
                  type="text"
                  required
                  value={name}
                  onChange={(e) => setName(e.target.value)}
                  placeholder="e.g. Ramesh Singh"
                  className="input-field"
                  style={{ background: '#101827', color: '#FFFFFF', borderColor: 'var(--dark-border)', paddingLeft: '38px' }}
                />
                <User size={16} style={{ position: 'absolute', left: '12px', top: '12px', color: 'var(--dark-text-muted)' }} />
              </div>
            </div>
          )}

          {/* Registered Phone */}
          <div>
            <label style={{ display: 'block', fontSize: '0.78rem', fontWeight: 600, color: 'var(--dark-text-secondary)', marginBottom: '6px' }}>
              Registered Mobile Number *
            </label>
            <div style={{ position: 'relative' }}>
              <input
                type="tel"
                required
                value={phone}
                onChange={(e) => setPhone(e.target.value)}
                placeholder="10-digit mobile number"
                className="input-field"
                style={{ background: '#101827', color: '#FFFFFF', borderColor: 'var(--dark-border)', paddingLeft: '38px' }}
              />
              <Phone size={16} style={{ position: 'absolute', left: '12px', top: '12px', color: 'var(--dark-text-muted)' }} />
            </div>
          </div>

          {/* Email Address (Register only) */}
          {mode === 'register' && (
            <div>
              <label style={{ display: 'block', fontSize: '0.78rem', fontWeight: 600, color: 'var(--dark-text-secondary)', marginBottom: '6px' }}>
                Email Address (Optional)
              </label>
              <div style={{ position: 'relative' }}>
                <input
                  type="email"
                  value={email}
                  onChange={(e) => setEmail(e.target.value)}
                  placeholder="e.g. driver@logistics.in"
                  className="input-field"
                  style={{ background: '#101827', color: '#FFFFFF', borderColor: 'var(--dark-border)', paddingLeft: '38px' }}
                />
                <Mail size={16} style={{ position: 'absolute', left: '12px', top: '12px', color: 'var(--dark-text-muted)' }} />
              </div>
            </div>
          )}

          {/* Vehicle Plate Number */}
          {mode !== 'forgot' && (
            <div>
              <label style={{ display: 'block', fontSize: '0.78rem', fontWeight: 600, color: 'var(--dark-text-secondary)', marginBottom: '6px' }}>
                Commercial Vehicle Plate {mode === 'login' ? '(Optional Active)' : '*'}
              </label>
              <div style={{ position: 'relative' }}>
                <input
                  type="text"
                  required={mode === 'register'}
                  value={vehicleNo}
                  onChange={(e) => setVehicleNo(e.target.value.toUpperCase())}
                  placeholder="e.g. GJ 08 AS 5432"
                  className="input-field"
                  style={{ background: '#101827', color: '#FFFFFF', borderColor: 'var(--dark-border)', paddingLeft: '38px', textTransform: 'uppercase', fontFamily: 'monospace', fontWeight: 700 }}
                />
                <Truck size={16} style={{ position: 'absolute', left: '12px', top: '12px', color: 'var(--dark-text-muted)' }} />
              </div>
            </div>
          )}

          {/* Vehicle Category (Register only) */}
          {mode === 'register' && (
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
                <option value="Mini Truck">Mini Truck / Multi-Utility Commercial</option>
              </select>
            </div>
          )}

          {/* Password Field */}
          {mode !== 'forgot' && (
            <div>
              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '6px' }}>
                <label style={{ fontSize: '0.78rem', fontWeight: 600, color: 'var(--dark-text-secondary)' }}>
                  Password *
                </label>
                {mode === 'login' && (
                  <button
                    type="button"
                    onClick={() => setMode('forgot')}
                    style={{ background: 'none', border: 'none', color: 'var(--primary-accent)', fontSize: '0.78rem', cursor: 'pointer', fontWeight: 600 }}
                  >
                    Forgot Password?
                  </button>
                )}
              </div>
              <div style={{ position: 'relative' }}>
                <input
                  type={showPassword ? 'text' : 'password'}
                  required
                  value={password}
                  onChange={(e) => setPassword(e.target.value)}
                  placeholder="Account security password"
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
          )}

          {/* Confirm Password (Register only) */}
          {mode === 'register' && (
            <div>
              <label style={{ display: 'block', fontSize: '0.78rem', fontWeight: 600, color: 'var(--dark-text-secondary)', marginBottom: '6px' }}>
                Confirm Password *
              </label>
              <div style={{ position: 'relative' }}>
                <input
                  type={showPassword ? 'text' : 'password'}
                  required
                  value={confirmPassword}
                  onChange={(e) => setConfirmPassword(e.target.value)}
                  placeholder="Repeat security password"
                  className="input-field"
                  style={{ background: '#101827', color: '#FFFFFF', borderColor: 'var(--dark-border)', paddingLeft: '38px' }}
                />
                <Lock size={16} style={{ position: 'absolute', left: '12px', top: '12px', color: 'var(--dark-text-muted)' }} />
              </div>
            </div>
          )}

          {/* Submit Button */}
          <button
            type="submit"
            disabled={loading}
            className="btn btn-primary"
            style={{ width: '100%', height: '46px', marginTop: '10px', fontSize: '0.95rem' }}
          >
            {loading ? 'Authenticating...' : mode === 'register' ? 'Complete Fleet Registration' : mode === 'forgot' ? 'Send Reset Link' : 'Sign In to Driver Command'}
            <ArrowRight size={16} />
          </button>

          {mode === 'forgot' && (
            <button
              type="button"
              onClick={() => setMode('login')}
              className="btn btn-ghost btn-sm"
              style={{ color: 'var(--dark-text-secondary)', marginTop: '4px' }}
            >
              Back to Sign In
            </button>
          )}

          {/* Evaluator Quick Demo Autofill */}
          <div style={{ marginTop: '16px', paddingTop: '16px', borderTop: '1px solid var(--dark-border)', textAlign: 'center' }}>
            <button
              type="button"
              onClick={handleDemoAutofill}
              style={{
                background: 'rgba(255, 255, 255, 0.04)',
                border: '1px dashed var(--dark-border)',
                color: 'var(--dark-text-secondary)',
                padding: '8px 14px',
                borderRadius: '8px',
                fontSize: '0.78rem',
                cursor: 'pointer',
                display: 'inline-flex',
                alignItems: 'center',
                gap: '6px'
              }}
            >
              <Sparkles size={14} color="var(--warm-accent)" />
              Autofill Verified Demo Driver (GJ 08 AS 5432)
            </button>
          </div>
        </form>

        {/* Link to Admin Portal */}
        <div style={{ marginTop: '24px', textAlign: 'center', fontSize: '0.8rem', color: 'var(--dark-text-muted)' }}>
          Are you an RTO Authority or Administrator?{' '}
          <Link to="/admin/login" style={{ color: 'var(--warm-accent)', fontWeight: 600 }}>
            Admin Portal Login &rarr;
          </Link>
        </div>
      </div>
    </div>
  );
};

export default DriverAuth;

