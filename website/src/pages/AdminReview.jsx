import { useState, useEffect, useCallback } from 'react';
import { Link } from 'react-router-dom';
import {
  CheckCircle2, XCircle, FileText, ArrowLeft,
  RefreshCw, Loader2
} from 'lucide-react';
import { getAdminDocuments, reviewAdminDocument } from '../services/api';

const AdminReview = () => {
  const [docs, setDocs] = useState([]);
  const [loading, setLoading] = useState(true);
  const [filter, setFilter] = useState('all'); // 'all', 'pending', 'approved', 'rejected'
  const [actionLoading, setActionLoading] = useState(null);
  const [feedbackMessage, setFeedbackMessage] = useState(null);

  const fetchAdminDocs = useCallback(async () => {
    setLoading(true);
    try {
      const res = await getAdminDocuments();
      if (res && res.documents) {
        setDocs(res.documents);
      }
    } catch (e) {
      console.error('Error fetching admin docs:', e);
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    let active = true;
    const init = async () => {
      try {
        const res = await getAdminDocuments();
        if (active && res && res.documents) {
          setDocs(res.documents);
        }
      } catch (e) {
        console.error('Error fetching admin docs:', e);
      } finally {
        if (active) setLoading(false);
      }
    };
    init();
    return () => {
      active = false;
    };
  }, []);

  const handleAction = async (docId, action) => {
    let rejectionReason = '';
    if (action === 'reject') {
      rejectionReason = window.prompt(
        'Please enter the official rejection reason (e.g. Blurry photo, Missing stamp, Expired tax seal):',
        'Tax stamp illegible or expired'
      );
      if (!rejectionReason) return;
    }

    setActionLoading(docId);
    setFeedbackMessage(null);

    try {
      const res = await reviewAdminDocument(docId, action, rejectionReason);
      if (res && res.status === 'success') {
        setFeedbackMessage({
          type: 'success',
          text: `Document successfully ${action === 'approve' ? 'Approved & Validated' : 'Rejected'}!`
        });
        fetchAdminDocs();
      } else {
        setFeedbackMessage({ type: 'error', text: res.message || 'Action failed.' });
      }
    } catch (err) {
      setFeedbackMessage({ type: 'error', text: err.message });
    } finally {
      setActionLoading(null);
    }
  };

  const filteredDocs = docs.filter((d) => {
    const st = d.admin_status || 'approved';
    if (filter === 'all') return true;
    return st === filter;
  });

  return (
    <div className="animate-fade-in" style={{ padding: '32px' }}>
      {/* Header */}
      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: '16px', marginBottom: '28px' }}>
        <div>
          <div style={{ display: 'flex', alignItems: 'center', gap: '12px' }}>
            <Link to="/app/documents" style={{ color: 'var(--text-secondary)' }}>
              <ArrowLeft size={20} />
            </Link>
            <h1 style={{ fontSize: '1.9rem', fontWeight: 800 }}>RTO Transport Officer Review Portal</h1>
          </div>
          <p style={{ marginTop: '4px', marginLeft: '32px' }}>
            Official administration console for inspecting and approving commercial freight certificates across all fleet vehicles.
          </p>
        </div>

        <button
          onClick={fetchAdminDocs}
          className="btn btn-secondary btn-sm"
        >
          <RefreshCw size={14} />
          Refresh Queue
        </button>
      </div>

      {/* Filter Tabs */}
      <div style={{ display: 'flex', gap: '10px', marginBottom: '24px' }}>
        {['all', 'pending', 'approved', 'rejected'].map((f) => (
          <button
            key={f}
            onClick={() => setFilter(f)}
            style={{
              padding: '8px 16px',
              borderRadius: 'var(--radius-sm)',
              border: filter === f ? '1px solid var(--primary)' : '1px solid var(--border-card)',
              background: filter === f ? 'rgba(59, 130, 246, 0.2)' : 'rgba(17, 29, 50, 0.6)',
              color: filter === f ? '#FFFFFF' : 'var(--text-secondary)',
              fontSize: '0.85rem',
              fontWeight: 600,
              textTransform: 'capitalize',
              cursor: 'pointer'
            }}
          >
            {f} {f === 'pending' && `(${docs.filter(d => (d.admin_status || 'approved') === 'pending').length})`}
          </button>
        ))}
      </div>

      {feedbackMessage && (
        <div style={{
          background: feedbackMessage.type === 'success' ? 'var(--status-green-bg)' : 'var(--status-red-bg)',
          color: feedbackMessage.type === 'success' ? 'var(--status-green)' : '#FCA5A5',
          padding: '12px 16px',
          borderRadius: '8px',
          fontSize: '0.85rem',
          marginBottom: '20px'
        }}>
          {feedbackMessage.text}
        </div>
      )}

      {/* Documents Queue */}
      {loading ? (
        <div style={{ display: 'flex', justifyContent: 'center', padding: '60px' }}>
          <Loader2 className="animate-spin" size={40} color="#3B82F6" />
        </div>
      ) : filteredDocs.length === 0 ? (
        <div className="card" style={{ padding: '40px', textAlign: 'center', color: 'var(--text-secondary)' }}>
          No documents found matching "{filter}". All compliance submissions are processed.
        </div>
      ) : (
        <div style={{ display: 'flex', flexDirection: 'column', gap: '16px' }}>
          {filteredDocs.map((doc) => {
            const adminStatus = doc.admin_status || 'approved';
            const isPending = adminStatus === 'pending';

            return (
              <div
                key={doc.id}
                className="card"
                style={{
                  display: 'flex',
                  justifyContent: 'space-between',
                  alignItems: 'center',
                  flexWrap: 'wrap',
                  gap: '16px',
                  background: isPending ? 'rgba(23, 38, 65, 0.9)' : 'var(--bg-card)',
                  borderColor: isPending ? 'rgba(59, 130, 246, 0.4)' : 'var(--border-card)'
                }}
              >
                <div style={{ display: 'flex', alignItems: 'center', gap: '16px' }}>
                  <div style={{
                    width: '42px',
                    height: '42px',
                    borderRadius: '10px',
                    background: 'rgba(59, 130, 246, 0.15)',
                    display: 'flex',
                    alignItems: 'center',
                    justifyContent: 'center',
                    color: 'var(--primary-light)'
                  }}>
                    <FileText size={20} />
                  </div>

                  <div>
                    <div style={{ display: 'flex', alignItems: 'center', gap: '10px' }}>
                      <h3 style={{ fontSize: '1.05rem', fontWeight: 700 }}>{doc.name || doc.type}</h3>
                      <span className={`badge ${adminStatus === 'approved' ? 'badge-approved' : adminStatus === 'pending' ? 'badge-pending' : 'badge-rejected'}`}>
                        {adminStatus.toUpperCase()}
                      </span>
                    </div>

                    <div style={{ display: 'flex', gap: '18px', fontSize: '0.8rem', color: 'var(--text-secondary)', marginTop: '4px' }}>
                      <span>Vehicle: <strong style={{ color: 'var(--text-primary)' }}>{doc.vehicle_no}</strong></span>
                      <span>Driver: {doc.driver_name || 'Akash'} ({doc.driver_phone || '9999999999'})</span>
                      <span>Expires: <strong>{doc.expiry || 'Dec 2026'}</strong></span>
                    </div>

                    {doc.rejection_reason && (
                      <div style={{ fontSize: '0.78rem', color: '#F87171', marginTop: '6px' }}>
                        Rejection Note: {doc.rejection_reason}
                      </div>
                    )}
                  </div>
                </div>

                {/* Action Controls */}
                <div style={{ display: 'flex', gap: '10px', alignItems: 'center' }}>
                  {isPending ? (
                    <>
                      <button
                        onClick={() => handleAction(doc.id, 'approve')}
                        disabled={actionLoading === doc.id}
                        className="btn btn-primary btn-sm"
                        style={{ background: 'var(--status-green)', border: 'none' }}
                      >
                        <CheckCircle2 size={15} />
                        Approve Document
                      </button>
                      <button
                        onClick={() => handleAction(doc.id, 'reject')}
                        disabled={actionLoading === doc.id}
                        className="btn btn-danger btn-sm"
                      >
                        <XCircle size={15} />
                        Reject with Reason
                      </button>
                    </>
                  ) : adminStatus === 'approved' ? (
                    <button
                      onClick={() => handleAction(doc.id, 'reject')}
                      disabled={actionLoading === doc.id}
                      className="btn btn-danger btn-sm"
                    >
                      Revoke Approval
                    </button>
                  ) : (
                    <button
                      onClick={() => handleAction(doc.id, 'approve')}
                      disabled={actionLoading === doc.id}
                      className="btn btn-secondary btn-sm"
                    >
                      Re-approve
                    </button>
                  )}
                </div>
              </div>
            );
          })}
        </div>
      )}
    </div>
  );
};

export default AdminReview;

