import React from 'react';
import { Truck, Shield, ShieldCheck } from 'lucide-react';
import { Link, useLocation } from 'react-router-dom';

const Header = ({ user, adminUser, isAdmin, activeVehicle }) => {
  const location = useLocation();
  const isAdminView = location.pathname.includes('/admin');

  return (
    <header style={{
      height: '72px',
      background: 'var(--surface-white)',
      borderBottom: '1px solid var(--border-light)',
      display: 'flex',
      alignItems: 'center',
      justifyContent: 'space-between',
      padding: '0 32px',
      position: 'sticky',
      top: 0,
      zIndex: 30
    }}>
      {/* Admin Console Switcher (left spacer when driver) */}
      <div style={{ display: 'flex', alignItems: 'center', gap: '14px' }}>
        {/* ONE-CLICK VIEW SWITCHER (ONLY SHOWN FOR AUTHENTICATED ADMINS) */}
        {isAdmin && (
          isAdminView ? (
            <Link
              to="/app/dashboard"
              className="btn btn-primary btn-sm"
              style={{ textDecoration: 'none', background: 'var(--primary-accent)' }}
            >
              <Truck size={14} />
              Switch to Driver Fleet View
            </Link>
          ) : (
            <Link
              to="/app/admin"
              className="btn btn-sm"
              style={{ textDecoration: 'none', background: 'var(--warm-accent)', color: '#101827', fontWeight: 700 }}
            >
              <Shield size={14} />
              Switch to RTO Admin Console
            </Link>
          )
        )}
      </div>

      {/* Right Controls: Authenticated Session Badge (Read-Only) */}
      <div style={{ display: 'flex', alignItems: 'center', gap: '12px' }}>
        {/* Authenticated User & Locked Vehicle Session Pill (No switching without re-login) */}
        <div style={{
          display: 'flex',
          alignItems: 'center',
          gap: '10px',
          padding: '6px 14px',
          background: 'var(--surface-subtle)',
          border: '1px solid var(--border-light)',
          borderRadius: 'var(--radius-sm)',
          color: 'var(--text-primary)'
        }}>
          <div style={{
            width: '28px',
            height: '28px',
            borderRadius: '6px',
            background: isAdmin ? 'var(--warm-accent-soft)' : 'var(--primary-accent-soft)',
            color: isAdmin ? 'var(--warm-accent)' : 'var(--primary-accent)',
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'center'
          }}>
            {isAdmin ? <ShieldCheck size={15} /> : <Truck size={14} />}
          </div>

          <div style={{ textAlign: 'left' }}>
            <div style={{ fontSize: '0.84rem', fontWeight: 800, fontFamily: isAdmin ? 'inherit' : 'monospace' }}>
              {isAdmin ? (adminUser?.name || user?.name || 'RTO Director') : (activeVehicle || user?.activeVehicle)}
            </div>
            <div style={{ fontSize: '0.68rem', color: 'var(--text-secondary)' }}>
              {isAdmin ? 'SUPER_ADMIN • Verified Session' : `${user?.name || 'Registered Driver'} • Authenticated`}
            </div>
          </div>
        </div>
      </div>
    </header>
  );
};

export default Header;
