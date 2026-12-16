import { useState, useEffect, useCallback } from 'react';
import {
  Shield, Building2, Truck, FileCheck, AlertTriangle, CheckCircle2,
  Search, RefreshCw, Edit3, BarChart2, Check, X, Eye, Download
} from 'lucide-react';
import {
  getAdminDashboardStats,
  getAdminVehicles,
  getAdminDocuments,
  getAdminTaxRates,
  getAdminAuditLogs,
  reviewAdminDocument,
  adminVehicleAction,
  updateAdminTaxRate,
  fetchDocumentFile,
  getStateTaxDatasetUrl
} from '../services/api';

const AdminDashboard = ({ adminUser, onLogout, initialTab = 'overview', embedded = false }) => {
  const [tabOverride, setTabOverride] = useState(null);
  const [prevInitialTab, setPrevInitialTab] = useState(initialTab);
  if (initialTab !== prevInitialTab) {
    setPrevInitialTab(initialTab);
    setTabOverride(null);
  }
  const activeTab = tabOverride || initialTab || 'overview';
  const setActiveTab = setTabOverride;
  
  // Data States
  const [stats, setStats] = useState({
    total_vehicles: 0,
    total_drivers: 0,
    pending_vehicle_approvals: 0,
    pending_document_approvals: 0,
    approved_vehicles: 0,
    rejected_vehicles: 0,
    rejected_documents: 0,
    expiring_documents: 0,
    expired_documents: 0
  });

  const [vehicles, setVehicles] = useState([]);
  const [documents, setDocuments] = useState([]);
  const [taxRates, setTaxRates] = useState([]);
  const [auditLogs, setAuditLogs] = useState([]);
  const [loading, setLoading] = useState(false);
  const [loadError, setLoadError] = useState('');
  const [searchQuery, setSearchQuery] = useState('');
  const [filterCategory, setFilterCategory] = useState('ALL');
  const [docStatusFilter, setDocStatusFilter] = useState('all');

  // Modal / Action States
  const [selectedDoc, setSelectedDoc] = useState(null);
  const [rejectReason, setRejectReason] = useState('');
  const [selectedVehicleReject, setSelectedVehicleReject] = useState(null);
  const [vehicleRejectReason, setVehicleRejectReason] = useState('');
  const [previewModal, setPreviewModal] = useState(null);
  const [actionLoading, setActionLoading] = useState(false);
  const [feedbackNotice, setFeedbackNotice] = useState(null);

  // Edit Tax State
  const [editingTax, setEditingTax] = useState(null);
  const [newTaxAmount, setNewTaxAmount] = useState('');

  // 1. Fetch Admin Data
  const loadAdminData = useCallback(async () => {
    setLoading(true);
    setLoadError('');
    try {
      const [statsRes, vehRes, docsRes, taxRes, auditRes] = await Promise.all([
        getAdminDashboardStats(),
        getAdminVehicles(),
        getAdminDocuments(),
        getAdminTaxRates(),
        getAdminAuditLogs()
      ]);

      if (statsRes?.statusCode === 401 || vehRes?.statusCode === 401 || docsRes?.statusCode === 401) {
        if (onLogout) onLogout();
        return;
      }

      if (statsRes && statsRes.status === 'success' && statsRes.stats) {
        setStats(statsRes.stats);
      } else {
        setLoadError(statsRes?.error || 'Unable to load latest administrative metrics from server.');
      }
      if (vehRes && vehRes.status === 'success' && vehRes.vehicles) {
        setVehicles(vehRes.vehicles);
      }
      if (docsRes && docsRes.status === 'success' && docsRes.documents) {
        setDocuments(docsRes.documents);
      }
      if (taxRes && taxRes.status === 'success' && taxRes.rates) {
        setTaxRates(taxRes.rates);
      }
      if (auditRes && auditRes.status === 'success' && auditRes.logs) {
        setAuditLogs(auditRes.logs);
      }
    } catch (e) {
      console.error('Error loading admin portal data', e);
      setLoadError('Network or server error loading administrative portal data.');
    } finally {
      setLoading(false);
    }
  }, [onLogout]);

  useEffect(() => {
    let active = true;
    const init = async () => {
      if (active) await loadAdminData();
    };
    init();
    return () => {
      active = false;
    };
  }, [loadAdminData]);

  // 2. Handle Document Review (Approve / Reject)
  const handleReviewDocument = async (docId, action, reason = '') => {
    if (actionLoading) return;
    setActionLoading(true);
    try {
      const data = await reviewAdminDocument(
        docId,
        action,
        reason,
        adminUser?.name || 'Central RTO Director'
      );
      if (data.statusCode === 401 && onLogout) {
        onLogout();
        return;
      }
      if (data.ok && data.status === 'success') {
        setFeedbackNotice({ type: 'success', message: data.message || `Document successfully ${action}d.` });
        setSelectedDoc(null);
        setRejectReason('');
        await loadAdminData();
      } else {
        setFeedbackNotice({ type: 'error', message: data.error || data.message || 'Failed to update document.' });
      }
    } catch {
      setFeedbackNotice({ type: 'error', message: 'Network error communicating with review authority.' });
    } finally {
      setActionLoading(false);
      setTimeout(() => setFeedbackNotice(null), 4000);
    }
  };

  // 3. Handle Vehicle Action (Approve / Reject / Suspend / Reactivate)
  const handleVehicleAction = async (vehicleNo, action, remarks = '') => {
    if (actionLoading) return;
    setActionLoading(true);
    try {
      const data = await adminVehicleAction(
        vehicleNo,
        action,
        adminUser?.name || 'Central RTO Director',
        remarks
      );
      if (data.statusCode === 401 && onLogout) {
        onLogout();
        return;
      }
      if (data.ok && data.status === 'success') {
        setFeedbackNotice({ type: 'success', message: data.message || `Vehicle ${vehicleNo} marked as ${action}d.` });
        setSelectedVehicleReject(null);
        setVehicleRejectReason('');
        await loadAdminData();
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

  // Safely inspect uploaded file with authenticated session cookie
  const handleInspectDocument = async (doc) => {
    if (!doc?.id || !doc?.file_path) return;
    setPreviewModal({ doc, loading: true, url: null, isPdf: false, error: '' });
    try {
      const response = await fetchDocumentFile(doc.id);
      if (response.status === 401 && onLogout) {
        setPreviewModal(null);
        onLogout();
        return;
      }
      if (!response.ok) {
        const errData = await response.json().catch(() => ({}));
        setPreviewModal({
          doc,
          loading: false,
          url: null,
          isPdf: false,
          error: errData.error || 'Unable to load uploaded document file.'
        });
        return;
      }
      const contentType = (response.headers.get('content-type') || '').toLowerCase();
      const blob = await response.blob();
      const objectUrl = URL.createObjectURL(blob);
      const isPdf = contentType.includes('pdf') || (doc.file_path || '').toLowerCase().endsWith('.pdf');
      setPreviewModal({ doc, loading: false, url: objectUrl, isPdf, error: '' });
    } catch {
      setPreviewModal({
        doc,
        loading: false,
        url: null,
        isPdf: false,
        error: 'Network error fetching document file.'
      });
    }
  };

  const closePreviewModal = () => {
    if (previewModal?.url) {
      URL.revokeObjectURL(previewModal.url);
    }
    setPreviewModal(null);
  };

  // 4. Handle Tax Update
  const handleSaveTaxRate = async (e) => {
    e.preventDefault();
    if (!editingTax || !newTaxAmount) return;
    try {
      const data = await updateAdminTaxRate({
        state_name: editingTax.state_name,
        vehicle_type: editingTax.vehicle_type,
        tax_amount: parseFloat(newTaxAmount),
        adminName: adminUser?.name || 'Central RTO Director'
      });
      if (data.ok && data.status === 'success') {
        setFeedbackNotice({ type: 'success', message: `Statutory tax for ${editingTax.state_name} updated.` });
        setEditingTax(null);
        setNewTaxAmount('');
        loadAdminData();
      } else {
        setFeedbackNotice({ type: 'error', message: data.error || 'Failed to update tax tariff.' });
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

  const pendingOnlyDocs = documents.filter(
    (d) => (d.admin_status || 'approved').toLowerCase() === 'pending'
  );

  const filteredDocuments = documents.filter((d) => {
    const reviewStatus = (d.admin_status || 'approved').toLowerCase();
    const validity = (d.status || 'valid').toLowerCase();
    if (docStatusFilter === 'pending') return reviewStatus === 'pending';
    if (docStatusFilter === 'approved') return reviewStatus === 'approved';
    if (docStatusFilter === 'rejected') return reviewStatus === 'rejected';
    if (docStatusFilter === 'expired') return validity === 'expired';
    return true;
  });

  const getValidityBadge = (doc) => {
    const v = (doc.status || 'valid').toLowerCase();
    if (v === 'expired') return { cls: 'badge-expired', label: 'Expired' };
    if (v === 'expiring') return { cls: 'badge-expiring', label: 'Expiring Soon' };
    if (v === 'invalid') return { cls: 'badge-pending', label: 'Not Uploaded' };
    return { cls: 'badge-valid', label: 'Valid Date' };
  };

  const getReviewOutcome = (doc) => {
    const reviewStatus = (d => (d.admin_status || 'approved').toLowerCase())(doc);
    const validity = (doc.status || 'valid').toLowerCase();
    if (reviewStatus === 'pending') return { cls: 'badge-pending', label: 'Pending Review' };
    if (reviewStatus === 'rejected') return { cls: 'badge-expired', label: 'Rejected' };
    if (validity === 'expired') return { cls: 'badge-expired', label: 'Expired (Accepted)' };
    return { cls: 'badge-valid', label: 'Accepted / Approved' };
  };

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
            { id: 'documents', label: `Docs (${documents.length})`, icon: FileCheck },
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

          {loadError && (
            <div style={{
              padding: '12px 18px',
              borderRadius: '8px',
              marginBottom: '20px',
              background: 'var(--status-expired-bg)',
              color: 'var(--status-expired)',
              border: '1px solid var(--status-expired-border)',
              display: 'flex',
              justifyContent: 'space-between',
              alignItems: 'center',
              gap: '12px'
            }}>
              <span style={{ fontSize: '0.88rem', fontWeight: 600 }}>{loadError}</span>
              <button onClick={loadAdminData} className="btn btn-secondary btn-sm">Retry</button>
            </div>
          )}

          {/* ===================================================================
              MODULE 1: OVERVIEW DASHBOARD
              =================================================================== */}
          {activeTab === 'overview' && (
            <div>
              {/* Metric Cards Row */}
              <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(210px, 1fr))', gap: '20px', marginBottom: '32px' }}>
                <div className="card-clean">
                  <span style={{ fontSize: '0.75rem', fontWeight: 700, color: 'var(--text-secondary)', textTransform: 'uppercase' }}>Total Fleet Vehicles</span>
                  <div style={{ fontSize: '2.1rem', fontWeight: 900, color: 'var(--text-primary)', margin: '6px 0 2px' }}>
                    {stats.total_vehicles ?? 0}
                  </div>
                  <span style={{ fontSize: '0.78rem', color: 'var(--status-valid)', fontWeight: 600 }}>
                    {stats.approved_vehicles ?? 0} approved • {stats.total_drivers ?? 0} drivers
                  </span>
                </div>

                <div className="card-clean">
                  <span style={{ fontSize: '0.75rem', fontWeight: 700, color: 'var(--text-secondary)', textTransform: 'uppercase' }}>Pending Vehicles</span>
                  <div style={{ fontSize: '2.1rem', fontWeight: 900, color: (stats.pending_vehicle_approvals || 0) > 0 ? 'var(--status-expiring)' : 'var(--text-secondary)', margin: '6px 0 2px' }}>
                    {stats.pending_vehicle_approvals ?? 0}
                  </div>
                  <span style={{ fontSize: '0.78rem', color: 'var(--text-secondary)', fontWeight: 600 }}>Awaiting Fleet Review</span>
                </div>

                <div className="card-clean">
                  <span style={{ fontSize: '0.75rem', fontWeight: 700, color: 'var(--text-secondary)', textTransform: 'uppercase' }}>Pending Documents</span>
                  <div style={{ fontSize: '2.1rem', fontWeight: 900, color: (stats.pending_document_approvals || 0) > 0 ? 'var(--warm-accent)' : 'var(--text-secondary)', margin: '6px 0 2px' }}>
                    {stats.pending_document_approvals ?? 0}
                  </div>
                  <span style={{ fontSize: '0.78rem', color: 'var(--text-secondary)' }}>Awaiting Official RTO Seal</span>
                </div>

                <div className="card-clean">
                  <span style={{ fontSize: '0.75rem', fontWeight: 700, color: 'var(--text-secondary)', textTransform: 'uppercase' }}>Expired Documents</span>
                  <div style={{ fontSize: '2.1rem', fontWeight: 900, color: (stats.expired_documents || 0) > 0 ? 'var(--status-expired)' : 'var(--text-secondary)', margin: '6px 0 2px' }}>
                    {stats.expired_documents ?? 0}
                  </div>
                  <span style={{ fontSize: '0.78rem', color: 'var(--status-expired)', fontWeight: 600 }}>
                    {stats.expiring_documents ?? 0} expiring soon
                  </span>
                </div>
              </div>

              {/* Pending Review Fast Action Table */}
              <div className="card-clean" style={{ marginBottom: '32px', padding: '28px' }}>
                <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '20px' }}>
                  <div>
                    <h3 style={{ fontSize: '1.15rem', fontWeight: 800 }}>Pending Document Verification Queue</h3>
                    <p style={{ fontSize: '0.825rem', color: 'var(--text-secondary)' }}>Review driver-submitted certificates and inspect expiry dates separately from review acceptance</p>
                  </div>
                  <button onClick={() => setActiveTab('documents')} className="btn btn-outline btn-sm">
                    Open Full Workspace &rarr;
                  </button>
                </div>

                {pendingOnlyDocs.length === 0 ? (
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
                          <th>Expiry Date</th>
                          <th>Actions</th>
                        </tr>
                      </thead>
                      <tbody>
                        {pendingOnlyDocs.slice(0, 5).map((doc) => {
                          const validity = getValidityBadge(doc);
                          return (
                            <tr key={doc.id}>
                              <td>
                                <span style={{ fontFamily: 'monospace', fontWeight: 800, color: 'var(--primary-accent)' }}>
                                  {doc.vehicle_no}
                                </span>
                              </td>
                              <td>{doc.driver_name}</td>
                              <td><strong>{doc.name || doc.doc_type}</strong></td>
                              <td>
                                <div style={{ display: 'flex', alignItems: 'center', gap: '8px', flexWrap: 'wrap' }}>
                                  <span>{doc.expiry || doc.expiry_date || 'Unspecified'}</span>
                                  <span className={`badge ${validity.cls}`}>{validity.label}</span>
                                </div>
                              </td>
                              <td>
                                <div style={{ display: 'flex', gap: '8px', flexWrap: 'wrap' }}>
                                  {doc.file_path && (
                                    <button
                                      onClick={() => handleInspectDocument(doc)}
                                      className="btn btn-secondary btn-sm"
                                    >
                                      <Eye size={13} /> View
                                    </button>
                                  )}
                                  <button
                                    onClick={() => handleReviewDocument(doc.id, 'approve')}
                                    disabled={actionLoading}
                                    className="btn btn-teal btn-sm"
                                  >
                                    <Check size={13} /> Approve
                                  </button>
                                  <button
                                    onClick={() => {
                                      setRejectReason('');
                                      setSelectedDoc(doc);
                                    }}
                                    disabled={actionLoading}
                                    className="btn btn-danger btn-sm"
                                  >
                                    <X size={13} /> Reject
                                  </button>
                                </div>
                              </td>
                            </tr>
                          );
                        })}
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
                    {filteredVehicles.length === 0 ? (
                      <tr>
                        <td colSpan={7} style={{ textAlign: 'center', padding: '28px', color: 'var(--text-secondary)' }}>
                          No vehicles match the selected filters.
                        </td>
                      </tr>
                    ) : filteredVehicles.map((v) => {
                      const approval = (v.approval_status || 'approved').toLowerCase();
                      const badgeCls =
                        approval === 'approved'
                          ? 'badge-valid'
                          : approval === 'rejected' || approval === 'suspended'
                          ? 'badge-expired'
                          : 'badge-pending';
                      const statusLabel =
                        approval === 'approved'
                          ? 'Approved'
                          : approval === 'rejected'
                          ? 'Rejected'
                          : approval === 'suspended'
                          ? 'Suspended'
                          : 'Pending';

                      return (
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
                            <div style={{ display: 'flex', flexDirection: 'column', gap: '4px' }}>
                              <span className={`badge ${badgeCls}`}>{statusLabel}</span>
                              {approval === 'rejected' && v.rejection_reason && (
                                <span style={{ fontSize: '0.75rem', color: 'var(--status-expired)' }}>
                                  Reason: {v.rejection_reason}
                                </span>
                              )}
                            </div>
                          </td>
                          <td>
                            <div style={{ display: 'flex', gap: '6px', flexWrap: 'wrap' }}>
                              {approval !== 'approved' && (
                                <button
                                  onClick={() => handleVehicleAction(v.vehicle_no, 'approve')}
                                  disabled={actionLoading}
                                  className="btn btn-teal btn-sm"
                                >
                                  Approve
                                </button>
                              )}
                              {approval !== 'rejected' && (
                                <button
                                  onClick={() => {
                                    setVehicleRejectReason('');
                                    setSelectedVehicleReject(v);
                                  }}
                                  disabled={actionLoading}
                                  className="btn btn-danger btn-sm"
                                >
                                  Reject
                                </button>
                              )}
                              {approval === 'suspended' ? (
                                <button
                                  onClick={() => handleVehicleAction(v.vehicle_no, 'reactivate')}
                                  disabled={actionLoading}
                                  className="btn btn-secondary btn-sm"
                                >
                                  Reactivate
                                </button>
                              ) : (
                                <button
                                  onClick={() => handleVehicleAction(v.vehicle_no, 'suspend')}
                                  disabled={actionLoading}
                                  className="btn btn-secondary btn-sm"
                                >
                                  Suspend
                                </button>
                              )}
                            </div>
                          </td>
                        </tr>
                      );
                    })}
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
              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: '12px', marginBottom: '24px' }}>
                <p style={{ color: 'var(--text-secondary)', fontSize: '0.9rem', margin: 0 }}>
                  Inspect uploaded certificates and verify compliance. Review acceptance does not mark an expired certificate valid.
                </p>
                <div style={{ display: 'flex', gap: '8px', flexWrap: 'wrap' }}>
                  {['all', 'pending', 'approved', 'rejected', 'expired'].map((filterKey) => (
                    <button
                      key={filterKey}
                      onClick={() => setDocStatusFilter(filterKey)}
                      className={`btn btn-sm ${docStatusFilter === filterKey ? 'btn-primary' : 'btn-secondary'}`}
                    >
                      {filterKey.toUpperCase()}
                    </button>
                  ))}
                </div>
              </div>

              {filteredDocuments.length === 0 ? (
                <div className="card-clean" style={{ textAlign: 'center', padding: '36px', color: 'var(--text-secondary)' }}>
                  No documents found in this filter.
                </div>
              ) : (
                <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(340px, 1fr))', gap: '20px' }}>
                  {filteredDocuments.map((doc) => {
                    const reviewStatus = (doc.admin_status || 'approved').toLowerCase();
                    const validity = getValidityBadge(doc);
                    const outcome = getReviewOutcome(doc);
                    const borderAccent =
                      reviewStatus === 'rejected' || validity.label === 'Expired'
                        ? 'var(--status-expired)'
                        : reviewStatus === 'pending'
                        ? 'var(--warm-accent)'
                        : 'var(--status-valid)';

                    return (
                      <div key={doc.id} className="card-clean" style={{ borderLeft: `4px solid ${borderAccent}` }}>
                        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start', gap: '10px', marginBottom: '14px' }}>
                          <div>
                            <span style={{ fontFamily: 'monospace', fontSize: '1.05rem', fontWeight: 800, color: 'var(--primary-accent)' }}>
                              {doc.vehicle_no}
                            </span>
                            <h4 style={{ fontSize: '1.05rem', fontWeight: 800, color: 'var(--text-primary)', marginTop: '2px' }}>
                              {doc.name || doc.doc_type}
                            </h4>
                          </div>
                          <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'flex-end', gap: '4px' }}>
                            <span className={`badge ${outcome.cls}`}>{outcome.label}</span>
                            <span className={`badge ${validity.cls}`}>{validity.label}</span>
                          </div>
                        </div>

                        <div style={{ background: 'var(--surface-subtle)', padding: '12px 14px', borderRadius: '8px', marginBottom: '16px', fontSize: '0.84rem' }}>
                          <div style={{ display: 'flex', justifyContent: 'space-between', marginBottom: '4px' }}>
                            <span style={{ color: 'var(--text-secondary)' }}>Registered Driver:</span>
                            <strong>{doc.driver_name}</strong>
                          </div>
                          <div style={{ display: 'flex', justifyContent: 'space-between', marginBottom: '4px' }}>
                            <span style={{ color: 'var(--text-secondary)' }}>Expiry Date:</span>
                            <strong>{doc.expiry || doc.expiry_date || 'Unspecified'}</strong>
                          </div>
                          <div style={{ display: 'flex', justifyContent: 'space-between' }}>
                            <span style={{ color: 'var(--text-secondary)' }}>Uploaded File:</span>
                            <strong style={{ color: doc.file_path ? 'var(--primary-accent)' : 'var(--text-secondary)' }}>
                              {doc.file_path ? 'Digital Copy Attached' : 'Awaiting Scan'}
                            </strong>
                          </div>
                          {reviewStatus === 'rejected' && doc.rejection_reason && (
                            <div style={{ marginTop: '8px', paddingTop: '8px', borderTop: '1px solid var(--border-light)', color: 'var(--status-expired)', fontSize: '0.8rem', fontWeight: 600 }}>
                              Rejection reason: {doc.rejection_reason}
                            </div>
                          )}
                        </div>

                        <div style={{ display: 'flex', gap: '8px', flexWrap: 'wrap' }}>
                          {doc.file_path && (
                            <button
                              onClick={() => handleInspectDocument(doc)}
                              className="btn btn-secondary"
                            >
                              <Eye size={15} /> Inspect File
                            </button>
                          )}
                          {reviewStatus !== 'approved' && (
                            <button
                              onClick={() => handleReviewDocument(doc.id, 'approve')}
                              disabled={actionLoading}
                              className="btn btn-teal"
                              style={{ flex: 1 }}
                            >
                              <Check size={16} /> Approve
                            </button>
                          )}
                          {reviewStatus !== 'rejected' && (
                            <button
                              onClick={() => {
                                setRejectReason('');
                                setSelectedDoc(doc);
                              }}
                              disabled={actionLoading}
                              className="btn btn-danger"
                              style={{ flex: 1 }}
                            >
                              <X size={16} /> Reject
                            </button>
                          )}
                        </div>
                      </div>
                    );
                  })}
                </div>
              )}
            </div>
          )}

          {/* ===================================================================
              MODULE 4: STATE TAX MANAGEMENT
              =================================================================== */}
          {activeTab === 'taxes' && (
            <div>
              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '16px', flexWrap: 'wrap', marginBottom: '24px' }}>
                <p style={{ color: 'var(--text-secondary)', fontSize: '0.9rem' }}>
                  State commercial vehicle entry taxes governed by State Motor Vehicle Taxation Acts. Changes update live calculations across the platform.
                </p>
                <a
                  href={getStateTaxDatasetUrl()}
                  download="borderpass_28_state_tax_rates.csv"
                  className="btn btn-secondary btn-sm"
                  style={{ textDecoration: 'none', whiteSpace: 'nowrap' }}
                >
                  <Download size={14} /> Download Tax Dataset (CSV)
                </a>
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
              Specify the statutory rejection reason for {selectedDoc.vehicle_no} ({selectedDoc.name || selectedDoc.doc_type}).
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
          FLEET VEHICLE REJECTION MODAL
          ========================================================================= */}
      {selectedVehicleReject && (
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
              Reject Vehicle Registration
            </h3>
            <p style={{ fontSize: '0.85rem', color: 'var(--text-secondary)', marginBottom: '18px' }}>
              Provide a rejection reason for {selectedVehicleReject.vehicle_no} ({selectedVehicleReject.driver_name}).
            </p>

            <textarea
              rows={3}
              value={vehicleRejectReason}
              onChange={(e) => setVehicleRejectReason(e.target.value)}
              placeholder="e.g. Mismatched chassis/RC details or invalid fleet permit class."
              className="input-field"
              style={{ marginBottom: '20px', resize: 'vertical' }}
            />

            <div style={{ display: 'flex', justifyContent: 'flex-end', gap: '10px' }}>
              <button
                onClick={() => setSelectedVehicleReject(null)}
                className="btn btn-secondary"
              >
                Cancel
              </button>
              <button
                onClick={() => handleVehicleAction(selectedVehicleReject.vehicle_no, 'reject', vehicleRejectReason)}
                disabled={actionLoading}
                className="btn btn-danger"
              >
                Confirm Rejection
              </button>
            </div>
          </div>
        </div>
      )}

      {/* =========================================================================
          SAFE DOCUMENT FILE INSPECTION MODAL
          ========================================================================= */}
      {previewModal && (
        <div style={{
          position: 'fixed',
          inset: 0,
          background: 'rgba(16, 24, 39, 0.75)',
          backdropFilter: 'blur(8px)',
          display: 'flex',
          alignItems: 'center',
          justifyContent: 'center',
          zIndex: 110,
          padding: '20px'
        }}>
          <div style={{
            width: '100%',
            maxWidth: '720px',
            maxHeight: '90vh',
            display: 'flex',
            flexDirection: 'column',
            background: 'var(--surface-white)',
            borderRadius: 'var(--radius-lg)',
            padding: '24px',
            boxShadow: 'var(--shadow-lg)'
          }}>
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '14px' }}>
              <div>
                <h3 style={{ fontSize: '1.15rem', fontWeight: 800, margin: 0 }}>
                  {previewModal.doc.name || previewModal.doc.doc_type} • {previewModal.doc.vehicle_no}
                </h3>
                <span style={{ fontSize: '0.8rem', color: 'var(--text-secondary)' }}>
                  Driver: {previewModal.doc.driver_name} • Expiry: {previewModal.doc.expiry || previewModal.doc.expiry_date || 'Unspecified'}
                </span>
              </div>
              <button onClick={closePreviewModal} className="btn btn-secondary btn-sm">
                <X size={14} /> Close
              </button>
            </div>

            <div style={{ flex: 1, minHeight: '280px', overflow: 'auto', background: 'var(--surface-subtle)', borderRadius: '8px', display: 'flex', alignItems: 'center', justifyContent: 'center', padding: '12px' }}>
              {previewModal.loading && <span style={{ color: 'var(--text-secondary)' }}>Loading uploaded document...</span>}
              {!previewModal.loading && previewModal.error && (
                <span style={{ color: 'var(--status-expired)', fontWeight: 600 }}>{previewModal.error}</span>
              )}
              {!previewModal.loading && previewModal.url && (
                previewModal.isPdf ? (
                  <iframe
                    src={previewModal.url}
                    title="Document PDF Preview"
                    style={{ width: '100%', height: '480px', border: 0, borderRadius: '6px' }}
                  />
                ) : (
                  <img
                    src={previewModal.url}
                    alt={`${previewModal.doc.name || 'Document'} upload`}
                    style={{ maxWidth: '100%', maxHeight: '480px', objectFit: 'contain', borderRadius: '6px' }}
                  />
                )
              )}
            </div>

            {previewModal.url && (
              <div style={{ display: 'flex', justifyContent: 'flex-end', marginTop: '14px' }}>
                <a
                  href={previewModal.url}
                  download={`${previewModal.doc.vehicle_no}_${previewModal.doc.name || 'document'}${previewModal.isPdf ? '.pdf' : ''}`}
                  className="btn btn-primary btn-sm"
                >
                  <Download size={14} /> Download Copy
                </a>
              </div>
            )}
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

