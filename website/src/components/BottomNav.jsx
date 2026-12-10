import React from 'react';
import { NavLink } from 'react-router-dom';
import { LayoutDashboard, Navigation, FileCheck, QrCode, History, Building2, Truck, ShieldCheck, BarChart2, Shield } from 'lucide-react';

const BottomNav = ({ isAdmin }) => {
  const driverNavItems = [
    { path: '/app/dashboard', label: 'Command', icon: LayoutDashboard },
    { path: '/app/route', label: 'Route', icon: Navigation },
    { path: '/app/documents', label: 'Locker', icon: FileCheck },
    { path: '/app/qr', label: 'Pass', icon: QrCode },
    { path: '/app/history', label: 'Ledger', icon: History },
  ];

  const adminNavItems = [
    { path: '/app/admin', label: 'Command', icon: Building2, end: true },
    { path: '/app/admin/vehicles', label: 'Fleet', icon: Truck },
    { path: '/app/admin/documents', label: 'Docs', icon: ShieldCheck },
    { path: '/app/admin/taxes', label: 'Taxes', icon: BarChart2 },
    { path: '/app/admin/audit', label: 'Audit', icon: Shield },
  ];

  const navItems = isAdmin ? adminNavItems : driverNavItems;

  return (
    <nav className="mobile-bottom-dock">
      {navItems.map((item) => {
        const Icon = item.icon;
        return (
          <NavLink
            key={item.path}
            to={item.path}
            end={item.end}
            className={({ isActive }) => `dock-item ${isActive ? 'active' : ''}`}
          >
            <Icon size={18} color="currentColor" />
            <span>{item.label}</span>
          </NavLink>
        );
      })}
    </nav>
  );
};

export default BottomNav;
