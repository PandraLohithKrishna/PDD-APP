import React from 'react';
import { NavLink, useNavigate } from 'react-router-dom';
import {
  LayoutDashboard, Navigation, FileCheck, QrCode, History,
  Building2, Truck, Shield, BarChart2, ShieldCheck, LogOut
} from 'lucide-react';
import Logo from './Logo';

const Sidebar = ({ user, isAdmin, activeVehicle, onLogout }) => {
  const navigate = useNavigate();

  const driverItems = [
    { to: '/app/dashboard', label: 'Command Center', icon: LayoutDashboard },
    { to: '/app/route', label: 'Route & Tax Planner', icon: Navigation },
    { to: '/app/documents', label: 'Document Locker', icon: FileCheck },
    { to: '/app/qr', label: 'B-Pass QR & Biometrics', icon: QrCode },
    { to: '/app/history', label: 'Transit Ledger', icon: History },
  ];

  const adminItems = [
    { to: '/app/admin', label: 'Admin Command Center', icon: Building2, end: true },
    { to: '/app/admin/vehicles', label: 'Vehicle Fleet & Approvals', icon: Truck },
    { to: '/app/admin/documents', label: 'Document Verification', icon: ShieldCheck },
    { to: '/app/admin/taxes', label: 'State Tax Tariffs', icon: BarChart2 },
    { to: '/app/admin/audit', label: 'Security Audit Logs', icon: Shield },
  ];

  return (
    <aside style={{
      width: 'var(--sidebar-width)',
      background: '#101827',
      borderRight: '1px solid rgba(255, 255, 255, 0.08)',
      display: 'flex',
      flexDirection: 'column',
      position: 'fixed',
      top: 0,
      bottom: 0,
      left: 0,
      zIndex: 40,
      color: '#FFFFFF'
    }}>
      {/* Brand Header */}
      <div style={{ height: '72px', padding: '0 24px', display: 'flex', alignItems: 'center', borderBottom: '1px solid rgba(255, 255, 255, 0.08)' }}>
        <Logo size={32} withText={true} />
      </div>

      {/* Context Badge Card (Role-specific) */}
      <div style={{ padding: '14px 18px', borderBottom: '1px solid rgba(255, 255, 255, 0.08)', background: 'rgba(255, 255, 255, 0.02)' }}>
        <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between' }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: '10px', minWidth: 0 }}>
            <div style={{
              width: '32px',
              height: '32px',
              borderRadius: '8px',
              background: isAdmin ? 'rgba(243, 168, 71, 0.16)' : 'var(--primary-accent-soft)',
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'center',
              color: isAdmin ? 'var(--warm-accent)' : 'var(--primary-accent)',
              flexShrink: 0
            }}>
              {isAdmin ? <Shield size={16} /> : <Truck size={16} />}
            </div>
            <div style={{ overflow: 'hidden' }}>
              <div style={{ fontSize: '0.65rem', color: isAdmin ? 'var(--warm-accent)' : '#94A3B8', textTransform: 'uppercase', letterSpacing: '0.04em', fontWeight: 700 }}>
                {isAdmin ? 'RTO Authority Node' : 'Active Transit'}
              </div>
              <div style={{ fontSize: '0.88rem', fontWeight: 800, color: '#FFFFFF', fontFamily: isAdmin ? 'inherit' : 'monospace', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
                {isAdmin ? (user?.name || 'Central RTO Director') : (activeVehicle || 'GJ 08 AS 5432')}
              </div>
            </div>
          </div>
          <div className="pulse-indicator" title="Live VAHAN Gateway"></div>
        </div>
      </div>

      {/* Navigation Modules (Strictly Role-Scoped) */}
      <nav style={{ flex: 1, padding: '16px 12px', overflowY: 'auto', display: 'flex', flexDirection: 'column', gap: '4px' }}>
        {!isAdmin ? (
          <>
            <div style={{ fontSize: '0.68rem', fontWeight: 800, color: '#64748B', textTransform: 'uppercase', letterSpacing: '0.08em', padding: '4px 12px 6px' }}>
              Fleet Driver Portal
            </div>

            {driverItems.map((item) => {
              const Icon = item.icon;
              return (
                <NavLink
                  key={item.to}
                  to={item.to}
                  style={({ isActive }) => ({
                    display: 'flex',
                    alignItems: 'center',
                    gap: '11px',
                    padding: '10px 12px',
                    borderRadius: '8px',
                    fontSize: '0.86rem',
                    fontWeight: isActive ? 700 : 500,
                    color: isActive ? '#FFFFFF' : '#94A3B8',
                    background: isActive ? 'var(--primary-accent)' : 'transparent',
                    boxShadow: isActive ? '0 2px 8px rgba(49, 94, 251, 0.35)' : 'none',
                    textDecoration: 'none',
                    transition: 'all 0.15s ease'
                  })}
                >
                  <Icon size={16} color="currentColor" />
                  <span>{item.label}</span>
                </NavLink>
              );
            })}
          </>
        ) : (
          <>
            <div style={{ fontSize: '0.68rem', fontWeight: 800, color: 'var(--warm-accent)', textTransform: 'uppercase', letterSpacing: '0.08em', padding: '4px 12px 6px', display: 'flex', alignItems: 'center', gap: '6px' }}>
              <Shield size={12} />
              RTO Admin Authority
            </div>

            {adminItems.map((item) => {
              const Icon = item.icon;
              return (
                <NavLink
                  key={item.to}
                  to={item.to}
                  end={item.end}
                  style={({ isActive }) => ({
                    display: 'flex',
                    alignItems: 'center',
                    gap: '11px',
                    padding: '10px 12px',
                    borderRadius: '8px',
                    fontSize: '0.86rem',
                    fontWeight: isActive ? 700 : 500,
                    color: isActive ? '#101827' : '#E2E8F0',
                    background: isActive ? 'var(--warm-accent)' : 'rgba(255, 255, 255, 0.04)',
                    boxShadow: isActive ? '0 2px 8px rgba(243, 168, 71, 0.35)' : 'none',
                    textDecoration: 'none',
                    transition: 'all 0.15s ease',
                    marginBottom: '2px'
                  })}
                >
                  <Icon size={16} color="currentColor" />
                  <span>{item.label}</span>
                </NavLink>
              );
            })}
          </>
        )}
      </nav>

      {/* Sign Out Footer */}
      <div style={{ padding: '14px 18px', borderTop: '1px solid rgba(255, 255, 255, 0.08)', background: '#0B0F19', display: 'flex', flexDirection: 'column', gap: '8px' }}>
        <button
          onClick={() => {
            if (onLogout) onLogout();
            navigate('/auth');
          }}
          style={{
            width: '100%',
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'center',
            gap: '8px',
            padding: '8px 12px',
            borderRadius: '6px',
            border: '1px solid rgba(255, 255, 255, 0.12)',
            background: 'rgba(255, 255, 255, 0.04)',
            color: '#E2E8F0',
            fontSize: '0.8rem',
            fontWeight: 600,
            cursor: 'pointer'
          }}
        >
          <LogOut size={14} />
          Sign Out
        </button>
      </div>
    </aside>
  );
};

export default Sidebar;
