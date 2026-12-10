import React, { useState, useEffect } from 'react';
import { BrowserRouter, Routes, Route, Navigate, Outlet } from 'react-router-dom';
import Landing from './pages/Landing';
import Auth from './pages/Auth';
import AdminDashboard from './pages/AdminDashboard';
import Dashboard from './pages/Dashboard';
import RoutePlanner from './pages/RoutePlanner';
import Documents from './pages/Documents';
import QRScanner from './pages/QRScanner';
import OfficerVerify from './pages/OfficerVerify';
import TransitHistory from './pages/TransitHistory';
import Sidebar from './components/Sidebar';
import Header from './components/Header';
import BottomNav from './components/BottomNav';
import { initBorderAlerts } from './services/alertService';
import './index.css';

// Unified Application Shell (enforces strict Driver vs Admin role menus)
const PortalLayout = ({ user, setUser, adminUser, isAdmin, activeVehicle, setActiveVehicle, onLogout }) => {
  if (!user) {
    return <Navigate to="/auth" replace />;
  }

  return (
    <div style={{ display: 'flex', minHeight: '100vh', background: 'var(--light-bg)' }}>
      {/* Desktop Fixed Dark Role-Aware Sidebar */}
      <Sidebar user={user} isAdmin={isAdmin} activeVehicle={activeVehicle} onLogout={onLogout} />

      {/* Main Content Area */}
      <div style={{ flex: 1, marginLeft: 'var(--sidebar-width)', display: 'flex', flexDirection: 'column', minHeight: '100vh' }}>
        <Header
          user={user}
          setUser={setUser}
          adminUser={adminUser}
          isAdmin={isAdmin}
          activeVehicle={activeVehicle}
          setActiveVehicle={setActiveVehicle}
          onLogout={onLogout}
        />
        <main style={{ flex: 1, padding: '32px' }}>
          <Outlet />
        </main>
      </div>

      {/* Mobile Bottom Dock */}
      <BottomNav isAdmin={isAdmin} />
    </div>
  );
};

function App() {
  const [user, setUser] = useState(() => {
    const savedUser = localStorage.getItem('user');
    if (!savedUser) return null;
    try {
      return JSON.parse(savedUser);
    } catch {
      return null;
    }
  });

  const [adminUser, setAdminUser] = useState(() => {
    const savedAdmin = localStorage.getItem('adminUser');
    if (!savedAdmin) return null;
    try {
      return JSON.parse(savedAdmin);
    } catch {
      return null;
    }
  });

  const isAdmin = Boolean(user && (user.isAdmin === true || user.role === 'SUPER_ADMIN'));

  const [activeVehicle, setActiveVehicle] = useState(() => {
    return localStorage.getItem('activeVehicle') || user?.activeVehicle || 'GJ 08 AS 5432';
  });

  useEffect(() => {
    localStorage.setItem('activeVehicle', activeVehicle);
  }, [activeVehicle]);

  useEffect(() => {
    if (user && !isAdmin) {
      initBorderAlerts();
    }
  }, [user, isAdmin]);

  const handleLogout = () => {
    localStorage.removeItem('user');
    localStorage.removeItem('adminUser');
    setUser(null);
    setAdminUser(null);
  };

  const handleLogin = (sessionData) => {
    const adminSession = sessionData.isAdmin === true || sessionData.role === 'SUPER_ADMIN';
    if (adminSession) {
      const normalizedAdmin = { ...sessionData, isAdmin: true, role: 'SUPER_ADMIN' };
      setAdminUser(normalizedAdmin);
      setUser(normalizedAdmin);
      localStorage.setItem('adminUser', JSON.stringify(normalizedAdmin));
      localStorage.setItem('user', JSON.stringify(normalizedAdmin));
    } else {
      const normalizedDriver = { ...sessionData, isAdmin: false, role: 'driver' };
      setAdminUser(null);
      setUser(normalizedDriver);
      localStorage.removeItem('adminUser');
      localStorage.setItem('user', JSON.stringify(normalizedDriver));
    }

    if (sessionData.activeVehicle) {
      setActiveVehicle(sessionData.activeVehicle);
    }
  };

  return (
    <BrowserRouter>
      <Routes>
        {/* ================================================================= */}
        {/* 1. PUBLIC MARKETING & STORYTELLING LANDING PAGE                   */}
        {/* ================================================================= */}
        <Route path="/" element={<Landing />} />
        <Route path="/overview" element={<Landing />} />
        <Route path="/verify/:vehicleNo" element={<OfficerVerify />} />

        {/* ================================================================= */}
        {/* 2. UNIFIED AUTHENTICATION (DRIVER + ADMIN IN ONE INTERFACE)       */}
        {/* ================================================================= */}
        <Route path="/auth" element={<Auth onLogin={handleLogin} />} />
        <Route path="/login" element={<Navigate to="/auth" replace />} />
        <Route path="/register" element={<Navigate to="/auth?mode=signup" replace />} />
        <Route path="/driver/login" element={<Navigate to="/auth?role=driver" replace />} />
        <Route path="/driver/register" element={<Navigate to="/auth?role=driver&mode=signup" replace />} />
        <Route path="/driver/forgot-password" element={<Navigate to="/auth?role=driver" replace />} />
        <Route path="/admin/login" element={<Navigate to="/auth?role=admin" replace />} />

        {/* ================================================================= */}
        {/* 3. UNIFIED APP PORTAL (/app/*) WITH ROLE-BASED ACCESS             */}
        {/* ================================================================= */}
        <Route
          path="/app"
          element={
            <PortalLayout
              user={user}
              setUser={setUser}
              adminUser={adminUser}
              isAdmin={isAdmin}
              activeVehicle={activeVehicle}
              setActiveVehicle={setActiveVehicle}
              onLogout={handleLogout}
            />
          }
        >
          {/* Driver Fleet Operations */}
          <Route index element={<Navigate to={isAdmin ? "/app/admin" : "/app/dashboard"} replace />} />
          <Route path="dashboard" element={<Dashboard activeVehicle={activeVehicle} />} />
          <Route path="route" element={<RoutePlanner activeVehicle={activeVehicle} />} />
          <Route path="documents" element={<Documents activeVehicle={activeVehicle} />} />
          <Route path="qr" element={<QRScanner activeVehicle={activeVehicle} />} />
          <Route path="history" element={<TransitHistory activeVehicle={activeVehicle} />} />

          {/* RTO Admin Authority Modules (Strictly Protected for Admin Role) */}
          <Route
            path="admin"
            element={isAdmin ? <AdminDashboard embedded={true} initialTab="overview" adminUser={adminUser} onLogout={handleLogout} /> : <Navigate to="/auth?role=admin" replace />}
          />
          <Route
            path="admin/overview"
            element={isAdmin ? <AdminDashboard embedded={true} initialTab="overview" adminUser={adminUser} onLogout={handleLogout} /> : <Navigate to="/auth?role=admin" replace />}
          />
          <Route
            path="admin/vehicles"
            element={isAdmin ? <AdminDashboard embedded={true} initialTab="vehicles" adminUser={adminUser} onLogout={handleLogout} /> : <Navigate to="/auth?role=admin" replace />}
          />
          <Route
            path="admin/documents"
            element={isAdmin ? <AdminDashboard embedded={true} initialTab="documents" adminUser={adminUser} onLogout={handleLogout} /> : <Navigate to="/auth?role=admin" replace />}
          />
          <Route
            path="admin/taxes"
            element={isAdmin ? <AdminDashboard embedded={true} initialTab="taxes" adminUser={adminUser} onLogout={handleLogout} /> : <Navigate to="/auth?role=admin" replace />}
          />
          <Route
            path="admin/audit"
            element={isAdmin ? <AdminDashboard embedded={true} initialTab="audit" adminUser={adminUser} onLogout={handleLogout} /> : <Navigate to="/auth?role=admin" replace />}
          />
        </Route>

        {/* ================================================================= */}
        {/* 4. SEAMLESS TOP-LEVEL SHORTCUT ALIASES                            */}
        {/* ================================================================= */}
        <Route path="/dashboard" element={<Navigate to="/app/dashboard" replace />} />
        <Route path="/route" element={<Navigate to="/app/route" replace />} />
        <Route path="/documents" element={<Navigate to="/app/documents" replace />} />
        <Route path="/wallet" element={<Navigate to="/app/documents" replace />} />
        <Route path="/qr" element={<Navigate to="/app/qr" replace />} />
        <Route path="/history" element={<Navigate to="/app/history" replace />} />
        <Route path="/admin" element={<Navigate to="/app/admin" replace />} />
        <Route path="/admin/dashboard" element={<Navigate to="/app/admin" replace />} />
        <Route path="/admin/vehicles" element={<Navigate to="/app/admin/vehicles" replace />} />
        <Route path="/admin/documents" element={<Navigate to="/app/admin/documents" replace />} />
        <Route path="/admin/taxes" element={<Navigate to="/app/admin/taxes" replace />} />
        <Route path="/admin/audit" element={<Navigate to="/app/admin/audit" replace />} />
        <Route path="/driver/*" element={<Navigate to="/app/dashboard" replace />} />

        {/* Universal Fallback */}
        <Route path="*" element={<Navigate to="/" replace />} />
      </Routes>
    </BrowserRouter>
  );
}

export default App;
