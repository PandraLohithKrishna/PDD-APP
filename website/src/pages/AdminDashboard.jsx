import React, { useState, useEffect } from 'react';
import { useNavigate, Link } from 'react-router-dom';
import {
  Shield, Building2, Truck, Users, FileCheck, AlertTriangle, CheckCircle2,
  XCircle, Clock, Search, Filter, RefreshCw, Eye, Edit3, ArrowUpRight,
  TrendingUp, BarChart2, Check, X, ShieldAlert, KeyRound, Download,
  ExternalLink, ChevronRight, LogOut, FileText, Navigation, Award, Plus
} from 'lucide-react';
import Logo from '../components/Logo';

const AdminDashboard = ({ adminUser, onLogout, initialTab = 'overview', embedded = false }) => {
  const navigate = useNavigate();
  const [activeTab, setActiveTab] = useState(initialTab || 'overview'); // 'overview' | 'vehicles' | 'documents' | 'drivers' | 'taxes' | 'audit'
  
  useEffect(() => {
    if (initialTab) {
      setActiveTab(initialTab);
    }
  }, [initialTab]);
  
  // Data States
  const [stats, setStats] = useState({
    total_vehicles: 8,
    total_drivers: 8,
    pending_vehicle_approvals: 1,
    pending_document_approvals: 3,
    approved_vehicles: 7,
    rejected_documents: 3,
    expiring_documents: 2,
    expired_documents: 1
  });

  const [vehicles, setVehicles] = useState([]);
  const [pendingDocs, setPendingDocs] = useState([]);
  const [taxRates, setTaxRates] = useState([]);
  const [auditLogs, setAuditLogs] = useState([]);
  const [loading, setLoading] = useState(false);
  const [searchQuery, setSearchQuery] = useState('');
  const [filterCategory, setFilterCategory] = useState('ALL');

  // Modal / Action States
  const [selectedDoc, setSelectedDoc] = useState(null);
  const [rejectReason, setRejectReason] = useState('');
  const [actionLoading, setActionLoading] = useState(false);
  const [feedbackNotice, setFeedbackNotice] = useState(null);

  // Edit Tax State
  const [editingTax, setEditingTax] = useState(null);
  const [newTaxAmount, setNewTaxAmount] = useState('');

  // 1. Fetch Admin Data
  const loadAdminData = async () => {
    setLoading(true);
    try {
      const [statsRes, vehRes, docsRes, taxRes, auditRes] = await Promise.all([
        fetch('http://localhost:5000/api/admin/dashboard/stats').then(r => r.json()).catch(() => null),
        fetch('http://localhost:5000/api/admin/vehicles/all').then(r => r.json()).catch(() => null),
        fetch('http://localhost:5000/api/admin/documents').then(r => r.json()).catch(() => null),
        fetch('http://localhost:5000/api/admin/tax-rates').then(r => r.json()).catch(() => null),
        fetch('http://localhost:5000/api/admin/audit-logs').then(r => r.json()).catch(() => null)
      ]);

      if (statsRes && statsRes.status === 'success' && statsRes.stats) {
        setStats(statsRes.stats);
      }
      if (vehRes && vehRes.status === 'success' && vehRes.vehicles) {
        setVehicles(vehRes.vehicles);
      }
      if (docsRes && docsRes.status === 'success' && docsRes.documents) {
        setPendingDocs(docsRes.documents);
      }
      if (taxRes && taxRes.status === 'success' && taxRes.rates) {
        setTaxRates(taxRes.rates);
      }
      if (auditRes && auditRes.status === 'success' && auditRes.logs) {
        setAuditLogs(auditRes.logs);
      }
    } catch (e) {
      console.error('Error loading admin portal data', e);
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    loadAdminData();
  }, []);

  // 2. Handle Document Review (Approve / Reject)
  const handleReviewDocument = async (docId, action, reason = '') => {
    setActionLoading(true);
    try {
      const res = await fetch(`http://localhost:5000/api/admin/documents/${docId}/action`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ action, rejectionReason: reason, adminName: adminUser?.name || 'Central RTO Director' })
      });
      const data = await res.json();
      if (res.ok && data.status === 'success') {
        setFeedbackNotice({ type: 'success', message: `Document successfully ${action}d.` });
        setSelectedDoc(null);
        setRejectReason('');
        loadAdminData();
      } else {
        setFeedbackNotice({ type: 'error', message: data.error || 'Failed to update document.' });
      }
    } catch {
      setFeedbackNotice({ type: 'error', message: 'Network error communicating with review authority.' });
    } finally {
      setActionLoading(false);
      setTimeout(() => setFeedbackNotice(null), 4000);
    }
  };

  // 3. Handle Vehicle Action (Approve / Suspend)
  const handleVehicleAction = async (vehicleNo, action) => {
    setActionLoading(true);
    try {
      const res = await fetch(`http://localhost:5000/api/admin/vehicles/${encodeURIComponent(vehicleNo)}/action`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ action, adminName: adminUser?.name || 'Central RTO Director' })
      });
      const data = await res.json();
      if (res.ok && data.status === 'success') {
        setFeedbackNotice({ type: 'success', message: `Vehicle ${vehicleNo} marked as ${action}d.` });
        loadAdminData();
      } else {
        setFeedbackNotice({ type: 'error', message: data.error || 'Failed to update vehicle.' });
      }
    } catch {
      setFeedbackNotice({ type: 'error', message: 'Action execution failed.' });
    } finally {
      setActionLoading(false);
      setTimeout(() => setFeedbackNotice(null), 4000);
    }
  };

  // 4. Handle Tax Update
  const handleSaveTaxRate = async (e) => {
    e.preventDefault();
    if (!editingTax || !newTaxAmount) return;
    try {
      const res = await fetch('http://localhost:5000/api/admin/tax-rates', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          state_name: editingTax.state_name,
          vehicle_type: editingTax.vehicle_type,
          tax_amount: parseFloat(newTaxAmount),
          adminName: adminUser?.name || 'Central RTO Director'
        })
      });
      if (res.ok) {
        setFeedbackNotice({ type: 'success', message: `Statutory tax for ${editingTax.state_name} updated.` });
        setEditingTax(null);
        setNewTaxAmount('');
        loadAdminData();
      }
    } catch {
      setFeedbackNotice({ type: 'error', message: 'Failed to update tax tariff.' });
    }
  };

  const filteredVehicles = vehicles.filter(v => {
    const q = searchQuery.toLowerCase();
    const matchQuery = (v.vehicle_no || '').toLowerCase().includes(q) || (v.driver_name || '').toLowerCase().includes(q);
    const matchCategory = filterCategory === 'ALL' || (v.type || '') === filterCategory;
    return matchQuery && matchCategory;
  });

  const tabNavigation = (
    <div style={{
      display: 'flex',
      alignItems: 'center',
      justifyContent: 'space-between',
      flexWrap: 'wrap',
      gap: '16px',
      marginBottom: '28px',
      paddingBottom: '20px',
      borderBottom: '1px solid var(--border-light)'
    }}>
      <div>
        <div style={{ display: 'flex', alignItems: 'center', gap: '8px', marginBottom: '4px' }}>
          <span style={{
            padding: '3px 8px',
            borderRadius: '6px',
            background: 'rgba(243, 168, 71, 0.15)',
            color: 'var(--warm-accent)',
            fontSize: '0.72rem',
            fontWeight: 800,
            textTransform: 'uppercase',
            letterSpacing: '0.04em'
          }}>
            RTO Admin Authority
          </span>
          <span style={{ fontSize: '0.8rem', color: 'var(--text-secondary)' }}>
            Surveillance & Compliance Directorate
          </span>
        </div>
        <h2 style={{ fontSize: '1.5rem', fontWeight: 900, color: 'var(--text-primary)', margin: 0 }}>
          {activeTab === 'overview' && 'Administrative Command Center'}
          {activeTab === 'vehicles' && 'Vehicle Fleet Management & Approvals'}
          {activeTab === 'documents' && 'Document Verification Workspace'}
          {activeTab === 'taxes' && 'Statutory Interstate Tax Tariffs'}
          {activeTab === 'audit' && 'Security Audit Trail & Compliance'}
        </h2>
      </div>

      <div style={{ display: 'flex', alignItems: 'center', gap: '10px', flexWrap: 'wrap' }}>
        <button
          onClick={loadAdminData}
          title="Sync Database"
          className="btn btn-secondary btn-sm"
          disabled={loading}
        >
          <RefreshCw size={14} className={loading ? 'animate-spin' : ''} />
          Live Refresh
        </button>

        <div style={{
          display: 'flex',
          background: 'var(--surface-subtle)',
          padding: '4px',
          borderRadius: '10px',
          border: '1px solid var(--border-light)',
          gap: '2px'
        }}>
          {[
            { id: 'overview', label: 'Command', icon: Building2 },
            { id: 'vehicles', label: `Fleet (${vehicles.length})`, icon: Truck },
            { id: 'documents', label: `Docs (${pendingDocs.length})`, icon: FileCheck },
            { id: 'taxes', label: `Taxes (${taxRates.length})`, icon: BarChart2 },
            { id: 'audit', label: 'Audit Logs', icon: Shield }
          ].map((item) => {
            const Icon = item.icon;
            const isActive = activeTab === item.id;
            return (
              <button
                key={item.id}
                onClick={() => setActiveTab(item.id)}
                style={{
                  display: 'flex',
                  alignItems: 'center',
                  gap: '6px',
                  padding: '6px 12px',
                  borderRadius: '7px',
                  border: 'none',
                  background: isActive ? 'var(--surface-white)' : 'transparent',
                  color: isActive ? 'var(--primary-dark)' : 'var(--text-secondary)',
                  fontWeight: isActive ? 700 : 500,
                  fontSize: '0.82rem',
                  boxShadow: isActive ? '0 1px 3px rgba(0,0,0,0.08)' : 'none',
                  cursor: 'pointer',
                  transition: 'all 0.15s ease'
                }}
              >
                <Icon size={14} color={isActive ? 'var(--primary-accent)' : 'currentColor'} />
                <span>{item.label}</span>
              </button>
            );
          })}
        </div>
      </div>
    </div>
  );

  const renderTabBody = () => (
    <>

          {/* ===================================================================
              MODULE 1: OVERVIEW DASHBOARD
              =================================================================== */}
          {activeTab === 'overview' && (
            <div>
              {/* Metric Cards Row */}
              <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(210px, 1fr))', gap: '20px', marginBottom: '32px' }}>
                <div className="card-clean">
                  <span style={{ fontSize: '0.75rem', fontWeight: 700, color: 'var(--text-secondary)', textTransform: 'uppercase' }}>Registered Vehicles</span>
                  <div style={{ fontSize: '2.1rem', fontWeight: 900, color: 'var(--text-primary)', margin: '6px 0 2px' }}>
                    {stats.total_vehicles}
                  </div>
                  <span style={{ fontSize: '0.78rem', color: 'var(--status-valid)', fontWeight: 600 }}>Active Fleet Under Radar</span>
                </div>

                <div className="card-clean">
                  <span style={{ fontSize: '0.75rem', fontWeight: 700, color: 'var(--text-secondary)', textTransform: 'uppercase' }}>Registered Drivers</span>
                  <div style={{ fontSize: '2.1rem', fontWeight: 900, color: 'var(--text-primary)', margin: '6px 0 2px' }}>
                    {stats.total_drivers}
                  </div>
                  <span style={{ fontSize: '0.78rem', color: 'var(--secondary-accent)', fontWeight: 600 }}>100% Identity Linked</span>
                </div>

                <div className="card-clean">
                  <span style={{ fontSize: '0.75rem', fontWeight: 700, color: 'var(--text-secondary)', textTransform: 'uppercase' }}>Pending Approvals</span>
                  <div style={{ fontSize: '2.1rem', fontWeight: 900, color: pendingDocs.length > 0 ? 'var(--warm-accent)' : 'var(--text-secondary)', margin: '6px 0 2px' }}>
                    {pendingDocs.length}
                  </div>
                  <span style={{ fontSize: '0.78rem', color: 'var(--text-secondary)' }}>Awaiting Official RTO Seal</span>
                </div>

                <div className="card-clean">
                  <span style={{ fontSize: '0.75rem', fontWeight: 700, color: 'var(--text-secondary)', textTransform: 'uppercase' }}>Expiring Soon</span>
                  <div style={{ fontSize: '2.1rem', fontWeight: 900, color: 'var(--status-expiring)', margin: '6px 0 2px' }}>
                    {stats.expiring_documents}
                  </div>
                  <span style={{ fontSize: '0.78rem', color: 'var(--status-expiring)', fontWeight: 600 }}>Renewal Grace Period</span>
                </div>
              </div>

              {/* Pending Review Fast Action Table */}
              <div className="card-clean" style={{ marginBottom: '32px', padding: '28px' }}>
                <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '20px' }}>
                  <div>
                    <h3 style={{ fontSize: '1.15rem', fontWeight: 800 }}>Pending Document Verification Queue</h3>
                    <p style={{ fontSize: '0.825rem', color: 'var(--text-secondary)' }}>Review driver-submitted certificates and authenticate official validity dates</p>
                  </div>
                  <button onClick={() => setActiveTab('documents')} className="btn btn-outline btn-sm">
                    Open Full Workspace &rarr;
                  </button>
                </div>

                {pendingDocs.length === 0 ? (
                  <div style={{ textAlign: 'center', padding: '36px', color: 'var(--text-secondary)' }}>
                    <CheckCircle2 size={36} color="var(--status-valid)" style={{ margin: '0 auto 12px' }} />
                    <p style={{ fontWeight: 600 }}>No documents pending review. All commercial fleet uploads verified.</p>
                  </div>
                ) : (
                  <div className="data-table-container">
                    <table className="data-table">
                      <thead>
                        <tr>
                          <th>Vehicle Plate</th>
                          <th>Driver Name</th>
                          <th>Document Type</th>
                          <th>Submitted Expiry</th>
                          <th>Actions</th>
                        </tr>
                      </thead>
                      <tbody>
                        {pendingDocs.slice(0, 5).map((doc) => (
                          <tr key={doc.id}>
                            <td>
                              <span style={{ fontFamily: 'monospace', fontWeight: 800, color: 'var(--primary-accent)' }}>
                                {doc.vehicle_no}
                              </span>
                            </td>
                            <td>{doc.driver_name}</td>
                            <td><strong>{doc.doc_type}</strong></td>
                            <td>{doc.expiry_date || 'Unspecified'}</td>
                            <td>
                              <div style={{ display: 'flex', gap: '8px' }}>
                                <button
                                  onClick={() => handleReviewDocument(doc.id, 'approve')}
                                  disabled={actionLoading}
                                  className="btn btn-teal btn-sm"
                                >
                                  <Check size={13} /> Approve
                                </button>
                                <button
                                  onClick={() => setSelectedDoc(doc)}
                                  className="btn btn-danger btn-sm"
                                >
                                  <X size={13} /> Reject
                                </button>
                              </div>
                            </td>
                          </tr>
                        ))}
                      </tbody>
                    </table>
                  </div>
                )}
              </div>

              {/* Recent Administrative Activity Log */}
              <div className="card-clean" style={{ padding: '28px' }}>
                <h3 style={{ fontSize: '1.15rem', fontWeight: 800, marginBottom: '16px' }}>Recent Audit Activities</h3>
                <div style={{ display: 'flex', flexDirection: 'column', gap: '10px' }}>
                  {auditLogs.slice(0, 6).map((log, idx) => (
                    <div key={idx} style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', padding: '10px 14px', background: 'var(--surface-subtle)', borderRadius: '8px', border: '1px solid var(--border-light)' }}>
                      <div>
                        <strong style={{ color: 'var(--primary-accent)', fontSize: '0.88rem' }}>{log.action}</strong>
                        <span style={{ margin: '0 8px', color: 'var(--text-muted)' }}>•</span>
                        <span style={{ fontSize: '0.84rem', color: 'var(--text-primary)' }}>{log.details}</span>
                      </div>
                      <span style={{ fontSize: '0.75rem', color: 'var(--text-secondary)' }}>
                        By <strong>{log.admin_name}</strong>
                      </span>
                    </div>
                  ))}
                </div>
              </div>
            </div>
          )}

          {/* ===================================================================
              MODULE 2: VEHICLE FLEET MANAGEMENT
              =================================================================== */}
          {activeTab === 'vehicles' && (
            <div>
              {/* Search & Filter Header */}
              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: '16px', marginBottom: '24px' }}>
                <div style={{ position: 'relative', width: '320px' }}>
                  <input
                    type="text"
                    value={searchQuery}
                    onChange={(e) => setSearchQuery(e.target.value)}
                    placeholder="Search by plate or driver..."
                    className="input-field"
                    style={{ paddingLeft: '38px' }}
                  />
                  <Search size={16} style={{ position: 'absolute', left: '12px', top: '12px', color: 'var(--text-muted)' }} />
                </div>

                <div style={{ display: 'flex', gap: '10px' }}>
                  {['ALL', 'Heavy Wheeler', 'Medium Wheeler', 'Light Wheeler'].map((cat) => (
                    <button
                      key={cat}
                      onClick={() => setFilterCategory(cat)}
                      className={`btn btn-sm ${filterCategory === cat ? 'btn-primary' : 'btn-secondary'}`}
                    >
                      {cat}
                    </button>
                  ))}
                </div>
              </div>

              {/* Vehicles Data Table */}
              <div className="data-table-container">
                <table className="data-table">
                  <thead>
                    <tr>
                      <th>Vehicle Plate</th>
                      <th>Registered Driver</th>
                      <th>Contact Phone</th>
                      <th>Category</th>
                      <th>Documents</th>
                      <th>Status</th>
                      <th>Actions</th>
                    </tr>
                  </thead>
                  <tbody>
                    {filteredVehicles.map((v) => (
                      <tr key={v.id}>
                        <td>
                          <span style={{ fontFamily: 'monospace', fontWeight: 800, color: 'var(--primary-accent)', fontSize: '0.95rem' }}>
                            {v.vehicle_no}
                          </span>
                        </td>
                        <td><strong>{v.driver_name}</strong></td>
                        <td>{v.driver_phone}</td>
                        <td>{v.type}</td>
                        <td>
                          <span style={{ fontSize: '0.8rem', color: 'var(--text-secondary)' }}>
                            {v.approved_doc_count || 0} / {v.doc_count || 0} Verified
                          </span>
                        </td>
                        <td>
                          <span className={`badge ${v.approval_status === 'approved' ? 'badge-valid' : v.approval_status === 'suspended' ? 'badge-expired' : 'badge-pending'}`}>
                            {v.approval_status || 'approved'}
                          </span>
                        </td>
                        <td>
                          <div style={{ display: 'flex', gap: '6px' }}>
                            {v.approval_status !== 'approved' && (
                              <button
                                onClick={() => handleVehicleAction(v.vehicle_no, 'approve')}
                                className="btn btn-teal btn-sm"
                              >
                                Approve
                              </button>
                            )}
                            {v.approval_status !== 'suspended' && (
                              <button
                                onClick={() => handleVehicleAction(v.vehicle_no, 'suspend')}
                                className="btn btn-danger btn-sm"
                              >
                                Suspend
                              </button>
                            )}
                          </div>
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            </div>
          )}

          {/* ===================================================================
              MODULE 3: DOCUMENT VERIFICATION WORKSPACE
              =================================================================== */}
          {activeTab === 'documents' && (
            <div>
              <div style={{ marginBottom: '24px' }}>
                <p style={{ color: 'var(--text-secondary)', fontSize: '0.9rem' }}>
                  Verify mandatory transport certificates pursuant to MoRTH guidelines. Official validity dates cannot be modified by drivers once sealed.
                </p>
              </div>

              <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(340px, 1fr))', gap: '20px' }}>
                {pendingDocs.map((doc) => (
                  <div key={doc.id} className="card-clean" style={{ borderLeft: '4px solid var(--warm-accent)' }}>
                    <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start', marginBottom: '14px' }}>
                      <div>
                        <span style={{ fontFamily: 'monospace', fontSize: '1.05rem', fontWeight: 800, color: 'var(--primary-accent)' }}>
                          {doc.vehicle_no}
                        </span>
                        <h4 style={{ fontSize: '1.05rem', fontWeight: 800, color: 'var(--text-primary)', marginTop: '2px' }}>
                          {doc.doc_type}
                        </h4>
                      </div>
                      <span className="badge badge-pending">Pending Review</span>
                    </div>

                    <div style={{ background: 'var(--surface-subtle)', padding: '12px 14px', borderRadius: '8px', marginBottom: '18px', fontSize: '0.84rem' }}>
                      <div style={{ display: 'flex', justifyContent: 'space-between', marginBottom: '4px' }}>
                        <span style={{ color: 'var(--text-secondary)' }}>Registered Driver:</span>
                        <strong>{doc.driver_name}</strong>
                      </div>
                      <div style={{ display: 'flex', justifyContent: 'space-between', marginBottom: '4px' }}>
                        <span style={{ color: 'var(--text-secondary)' }}>Driver-Entered Expiry:</span>
                        <strong>{doc.expiry_date || 'Unspecified'}</strong>
                      </div>
                      <div style={{ display: 'flex', justifyContent: 'space-between' }}>
                        <span style={{ color: 'var(--text-secondary)' }}>Physical File:</span>
                        <strong style={{ color: 'var(--primary-accent)' }}>{doc.file_path ? 'Digital Copy Attached' : 'Awaiting Scan'}</strong>
                      </div>
                    </div>

                    <div style={{ display: 'flex', gap: '10px' }}>
                      <button
                        onClick={() => handleReviewDocument(doc.id, 'approve')}
                        disabled={actionLoading}
                        className="btn btn-teal"
                        style={{ flex: 1 }}
                      >
                        <Check size={16} /> Approve & Seal
                      </button>
                      <button
                        onClick={() => setSelectedDoc(doc)}
                        className="btn btn-danger"
                        style={{ flex: 1 }}
                      >
                        <X size={16} /> Reject with Reason
                      </button>
                    </div>
                  </div>
                ))}
              </div>
            </div>
          )}

          {/* ===================================================================
              MODULE 4: STATE TAX MANAGEMENT
              =================================================================== */}
          {activeTab === 'taxes' && (
            <div>
              <div style={{ marginBottom: '24px' }}>
                <p style={{ color: 'var(--text-secondary)', fontSize: '0.9rem' }}>
                  State commercial vehicle entry taxes governed by State Motor Vehicle Taxation Acts. Changes update live calculations across the platform.
                </p>
              </div>

              <div className="data-table-container">
                <table className="data-table">
                  <thead>
                    <tr>
                      <th>State / Union Territory</th>
                      <th>Vehicle Category</th>
                      <th>Statutory Tariff (₹)</th>
                      <th>Actions</th>
                    </tr>
                  </thead>
                  <tbody>
                    {taxRates.map((rate) => (
                      <tr key={rate.id}>
                        <td><strong>{rate.state_name}</strong></td>
                        <td>{rate.vehicle_type}</td>
                        <td>
                          <span style={{ fontWeight: 800, color: 'var(--primary-accent)', fontSize: '0.95rem' }}>
                            ₹{parseFloat(rate.tax_amount).toLocaleString('en-IN')}
                          </span>
                        </td>
                        <td>
                          <button
                            onClick={() => {
                              setEditingTax(rate);
                              setNewTaxAmount(rate.tax_amount);
                            }}
                            className="btn btn-secondary btn-sm"
                          >
                            <Edit3 size={13} /> Update Tariff
                          </button>
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            </div>
          )}

          {/* ===================================================================
              MODULE 5: AUDIT LOGS
              =================================================================== */}
          {activeTab === 'audit' && (
            <div>
              <div className="data-table-container">
                <table className="data-table">
                  <thead>
                    <tr>
                      <th>Timestamp</th>
                      <th>Admin Officer</th>
                      <th>Action</th>
                      <th>Target</th>
                      <th>Details</th>
                    </tr>
                  </thead>
                  <tbody>
                    {auditLogs.map((log) => (
                      <tr key={log.id}>
                        <td style={{ fontSize: '0.8rem', color: 'var(--text-secondary)' }}>
                          {log.created_at ? new Date(log.created_at).toLocaleString('en-IN') : 'Live'}
                        </td>
                        <td><strong>{log.admin_name}</strong></td>
                        <td>
                          <span className="badge badge-pending">{log.action}</span>
                        </td>
                        <td>{log.target_id || log.target_type}</td>
                        <td style={{ fontSize: '0.84rem' }}>{log.details}</td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            </div>
          )}
    </>
  );

  const renderModals = () => (
    <>
      {/* =========================================================================
          REJECTION MODAL
          ========================================================================= */}
      {selectedDoc && (
        <div style={{
          position: 'fixed',
          inset: 0,
          background: 'rgba(16, 24, 39, 0.7)',
          backdropFilter: 'blur(8px)',
          display: 'flex',
          alignItems: 'center',
          justifyContent: 'center',
          zIndex: 100,
          padding: '20px'
        }}>
          <div style={{
            width: '100%',
            maxWidth: '460px',
            background: 'var(--surface-white)',
            borderRadius: 'var(--radius-lg)',
            padding: '28px',
            boxShadow: 'var(--shadow-lg)'
          }}>
            <h3 style={{ fontSize: '1.25rem', fontWeight: 800, marginBottom: '6px' }}>
              Reject Document Submission
            </h3>
            <p style={{ fontSize: '0.85rem', color: 'var(--text-secondary)', marginBottom: '18px' }}>
              Specify the statutory rejection reason for {selectedDoc.vehicle_no} ({selectedDoc.doc_type}).
            </p>

            <textarea
              rows={4}
              value={rejectReason}
              onChange={(e) => setRejectReason(e.target.value)}
              placeholder="e.g. Blurry image scan, expiry date mismatch with national registry, certificate invalid."
              className="input-field"
              style={{ marginBottom: '20px', resize: 'vertical' }}
            />

            <div style={{ display: 'flex', justifyContent: 'flex-end', gap: '10px' }}>
              <button
                onClick={() => setSelectedDoc(null)}
                className="btn btn-secondary"
              >
                Cancel
              </button>
              <button
                onClick={() => handleReviewDocument(selectedDoc.id, 'reject', rejectReason)}
                disabled={actionLoading || !rejectReason.trim()}
                className="btn btn-danger"
              >
                Confirm Rejection
              </button>
            </div>
          </div>
        </div>
      )}

      {/* =========================================================================
          UPDATE TAX MODAL
          ========================================================================= */}
      {editingTax && (
        <div style={{
          position: 'fixed',
          inset: 0,
          background: 'rgba(16, 24, 39, 0.7)',
          backdropFilter: 'blur(8px)',
          display: 'flex',
          alignItems: 'center',
          justifyContent: 'center',
          zIndex: 100,
          padding: '20px'
        }}>
          <form onSubmit={handleSaveTaxRate} style={{
            width: '100%',
            maxWidth: '420px',
            background: 'var(--surface-white)',
            borderRadius: 'var(--radius-lg)',
            padding: '28px',
            boxShadow: 'var(--shadow-lg)'
          }}>
            <h3 style={{ fontSize: '1.25rem', fontWeight: 800, marginBottom: '6px' }}>
              Update Statutory Tax Tariff
            </h3>
            <p style={{ fontSize: '0.85rem', color: 'var(--text-secondary)', marginBottom: '18px' }}>
              {editingTax.state_name} — {editingTax.vehicle_type}
            </p>

            <div style={{ marginBottom: '20px' }}>
              <label style={{ display: 'block', fontSize: '0.8rem', fontWeight: 600, marginBottom: '6px' }}>
                New Statutory Entry Fee (₹):
              </label>
              <input
                type="number"
                required
                value={newTaxAmount}
                onChange={(e) => setNewTaxAmount(e.target.value)}
                className="input-field"
                style={{ fontSize: '1.1rem', fontWeight: 700 }}
              />
            </div>

            <div style={{ display: 'flex', justifyContent: 'flex-end', gap: '10px' }}>
              <button
                type="button"
                onClick={() => setEditingTax(null)}
                className="btn btn-secondary"
              >
                Cancel
              </button>
              <button
                type="submit"
                className="btn btn-primary"
              >
                Save Tariff
              </button>
            </div>
          </form>
        </div>
      )}
    </>
  );

  if (embedded) {
    return (
      <div style={{ width: '100%' }}>
        {tabNavigation}
        {feedbackNotice && (
          <div style={{
            padding: '12px 18px',
            borderRadius: '8px',
            marginBottom: '24px',
            fontSize: '0.88rem',
            fontWeight: 600,
            display: 'flex',
            alignItems: 'center',
            gap: '10px',
            background: feedbackNotice.type === 'success' ? 'var(--status-valid-bg)' : 'var(--status-expired-bg)',
            color: feedbackNotice.type === 'success' ? 'var(--status-valid)' : 'var(--status-expired)',
            border: `1px solid ${feedbackNotice.type === 'success' ? 'var(--status-valid-border)' : 'var(--status-expired-border)'}`
          }}>
            {feedbackNotice.type === 'success' ? <CheckCircle2 size={18} /> : <AlertTriangle size={18} />}
            <span>{feedbackNotice.message}</span>
          </div>
        )}
        {renderTabBody()}
        {renderModals()}
      </div>
    );
  }

  return (
    <div style={{ display: 'flex', minHeight: '100vh', background: 'var(--light-bg)', color: 'var(--text-primary)' }}>
      <div style={{ flex: 1, padding: '36px' }}>
        {tabNavigation}
        {feedbackNotice && (
          <div style={{
            padding: '12px 18px',
            borderRadius: '8px',
            marginBottom: '24px',
            fontSize: '0.88rem',
            fontWeight: 600,
            display: 'flex',
            alignItems: 'center',
            gap: '10px',
            background: feedbackNotice.type === 'success' ? 'var(--status-valid-bg)' : 'var(--status-expired-bg)',
            color: feedbackNotice.type === 'success' ? 'var(--status-valid)' : 'var(--status-expired)',
            border: `1px solid ${feedbackNotice.type === 'success' ? 'var(--status-valid-border)' : 'var(--status-expired-border)'}`
          }}>
            {feedbackNotice.type === 'success' ? <CheckCircle2 size={18} /> : <AlertTriangle size={18} />}
            <span>{feedbackNotice.message}</span>
          </div>
        )}
        {renderTabBody()}
      </div>
      {renderModals()}
    </div>
  );
};

export default AdminDashboard;

