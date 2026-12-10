import React, { useState, useEffect, useRef } from 'react';
import { Link } from 'react-router-dom';
import {
  FileText, Upload, CheckCircle2, AlertTriangle, ShieldCheck,
  AlertCircle, Eye, RefreshCw, Loader2, Sparkles, X, XCircle,
  Clock, ShieldAlert, ArrowRight, Download, Check, WifiOff, CloudUpload
} from 'lucide-react';
import { getDocuments, uploadDocument, syncOfflineDocuments, getDocumentFileUrl } from '../services/api';
import { scanDocumentForDates } from '../utils/ocrScanner';
import { getCachedFileBlob, saveCachedFileBlob } from '../utils/offlineDocVault';

const MANDATORY_DOCS = [
  'Vehicle RC',
  'Insurance Policy',
  'National Permit',
  'Pollution Under Control (PUC)',
  'Fitness Certificate'
];

const Documents = ({ activeVehicle }) => {
  const [documents, setDocuments] = useState([]);
  const [loading, setLoading] = useState(true);

  // Upload Modal States
  const [showUploadModal, setShowUploadModal] = useState(false);
  const [selectedDocType, setSelectedDocType] = useState('Vehicle RC');
  const [uploadFile, setUploadFile] = useState(null);
  const [expiryDate, setExpiryDate] = useState('');
  const [documentNo, setDocumentNo] = useState('');
  const [ocrLoading, setOcrLoading] = useState(false);
  const [uploadSubmitting, setUploadSubmitting] = useState(false);
  const [uploadMessage, setUploadMessage] = useState(null);

  // Offline / Sync States
  const [isOnline, setIsOnline] = useState(typeof navigator !== 'undefined' ? navigator.onLine : true);
  const [usingOfflineVault, setUsingOfflineVault] = useState(false);
  const [pendingSyncCount, setPendingSyncCount] = useState(0);
  const [syncingOffline, setSyncingOffline] = useState(false);
  const [syncNotice, setSyncNotice] = useState(null);
  const [ocrHint, setOcrHint] = useState('');

  // Preview Modal
  const [previewDoc, setPreviewDoc] = useState(null);
  const [previewUrl, setPreviewUrl] = useState('');
  const [previewMime, setPreviewMime] = useState('');
  const [previewLoading, setPreviewLoading] = useState(false);
  const [previewError, setPreviewError] = useState('');
  const fileInputRef = useRef(null);

  const fetchDocs = async () => {
    if (!activeVehicle) return;
    setLoading(true);
    try {
      const res = await getDocuments(activeVehicle);
      if (res && res.documents) {
        setDocuments(res.documents);
        setUsingOfflineVault(Boolean(res.offline));
        setPendingSyncCount(res.pendingSyncCount || 0);
      }
    } catch (e) {
      console.warn('Error loading documents:', e);
    } finally {
      setLoading(false);
    }
  };

  const handleSyncPending = async (silent = false) => {
    if (!activeVehicle || !navigator.onLine) return;
    setSyncingOffline(true);
    try {
      const result = await syncOfflineDocuments(activeVehicle);
      setPendingSyncCount(result.remaining || 0);
      if (result.synced > 0) {
        setSyncNotice({
          type: 'success',
          text: `Synced ${result.synced} offline certificate${result.synced > 1 ? 's' : ''} to RTO cloud.`
        });
        await fetchDocs();
      } else if (!silent && result.failed > 0) {
        setSyncNotice({
          type: 'error',
          text: `${result.failed} upload(s) could not sync yet. Will retry automatically.`
        });
      }
    } finally {
      setSyncingOffline(false);
    }
  };

  useEffect(() => {
    const onOnline = () => {
      setIsOnline(true);
      handleSyncPending(true);
    };
    const onOffline = () => {
      setIsOnline(false);
      setUsingOfflineVault(true);
      fetchDocs();
    };
    window.addEventListener('online', onOnline);
    window.addEventListener('offline', onOffline);
    return () => {
      window.removeEventListener('online', onOnline);
      window.removeEventListener('offline', onOffline);
    };
  }, [activeVehicle]);

  useEffect(() => {
    const init = async () => {
      if (navigator.onLine) {
        await handleSyncPending(true);
      }
      await fetchDocs();
    };
    init();
  }, [activeVehicle]);

  useEffect(() => {
    let active = true;
    let createdUrl = '';

    const loadPreview = async () => {
      if (!previewDoc) {
        setPreviewUrl('');
        setPreviewMime('');
        setPreviewError('');
        return;
      }

      setPreviewLoading(true);
      setPreviewError('');
      setPreviewUrl('');
      const docType = previewDoc.name || previewDoc.type;

      try {
        const cached = await getCachedFileBlob(activeVehicle, docType);
        if (cached && cached.blob) {
          createdUrl = URL.createObjectURL(cached.blob);
          if (active) {
            setPreviewUrl(createdUrl);
            setPreviewMime(cached.mimeType || cached.blob.type || '');
            setPreviewLoading(false);
          }
          return;
        }

        if (navigator.onLine && previewDoc.id) {
          const response = await fetch(getDocumentFileUrl(previewDoc.id));
          if (!response.ok) throw new Error('File unavailable on server.');
          const blob = await response.blob();
          const fileName = String(previewDoc.file_path || docType).split(/[/\\]/).pop();
          await saveCachedFileBlob(activeVehicle, docType, blob, fileName, blob.type);
          createdUrl = URL.createObjectURL(blob);
          if (active) {
            setPreviewUrl(createdUrl);
            setPreviewMime(blob.type || '');
            setPreviewLoading(false);
          }
          return;
        }

        if (active) {
          setPreviewError('Document scan is not cached on this device yet. Connect to signal once to cache the full PDF/image for offline viewing.');
          setPreviewLoading(false);
        }
      } catch (err) {
        if (active) {
          setPreviewError(err.message || 'Unable to open document preview.');
          setPreviewLoading(false);
        }
      }
    };

    loadPreview();
    return () => {
      active = false;
      if (createdUrl) URL.revokeObjectURL(createdUrl);
    };
  }, [previewDoc, activeVehicle]);

  // Handle file selection and OCR scanning
  const handleFileChange = async (e) => {
    const file = e.target.files[0];
    if (!file) return;
    setUploadFile(file);
    setOcrHint('');

    // Auto-detect dates with OCR
    setOcrLoading(true);
    try {
      const dates = await scanDocumentForDates(file);
      if (dates.toDate) setExpiryDate(dates.toDate);
      if (dates.offline && !dates.toDate) {
        setOcrHint('Offline mode: enter or verify the Expiry Date below. Your file will be stored locally and synced automatically when signal returns.');
      }
    } catch (ocrErr) {
      console.warn('OCR auto-extract note:', ocrErr);
    } finally {
      setOcrLoading(false);
    }
  };

  const handleUploadSubmit = async (e) => {
    e.preventDefault();
    if (!expiryDate) {
      setUploadMessage({ type: 'error', text: 'Please specify or verify document expiry date.' });
      return;
    }

    setUploadSubmitting(true);
    setUploadMessage(null);

    try {
      const res = await uploadDocument(activeVehicle, selectedDocType, expiryDate, uploadFile);
      if (res && res.status === 'success') {
        setUploadMessage({
          type: 'success',
          text: res.offlineQueued
            ? res.message
            : `${selectedDocType} uploaded! Status is now Pending RTO inspection.`
        });
        setTimeout(() => {
          setShowUploadModal(false);
          setUploadFile(null);
          setExpiryDate('');
          setOcrHint('');
          setUploadMessage(null);
          fetchDocs();
        }, 1500);
      } else {
        setUploadMessage({ type: 'error', text: res.error || 'Upload failed.' });
      }
    } catch (err) {
      setUploadMessage({ type: 'error', text: err.message || 'Error uploading document.' });
    } finally {
      setUploadSubmitting(false);
    }
  };

  // Helper to match documents list with mandatory list
  const getDocData = (docName) => {
    return documents.find(d =>
      d.name === docName ||
      d.type === docName ||
      (d.name && d.name.toLowerCase().includes(docName.toLowerCase().split(' ')[0]))
    );
  };

  return (
    <div className="animate-fade-in">
      {/* Header */}
      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start', flexWrap: 'wrap', gap: '16px', marginBottom: '28px' }}>
        <div>
          <h1 style={{ fontSize: '1.75rem', fontWeight: 800, color: 'var(--text-primary)' }}>Digital Document Locker</h1>
          <p style={{ color: 'var(--text-secondary)', fontSize: '0.875rem', marginTop: '4px' }}>
            Statutory commercial transport repository for Active Vehicle: <strong style={{ color: 'var(--text-primary)', fontFamily: 'monospace' }}>{activeVehicle}</strong>
          </p>
        </div>

        <div style={{ display: 'flex', gap: '10px', alignItems: 'center', flexWrap: 'wrap' }}>
          {pendingSyncCount > 0 && isOnline && (
            <button
              onClick={() => handleSyncPending(false)}
              disabled={syncingOffline}
              className="btn btn-secondary btn-sm"
            >
              {syncingOffline ? <Loader2 size={14} className="animate-spin" /> : <CloudUpload size={14} />}
              {syncingOffline ? 'Syncing...' : `Sync Pending (${pendingSyncCount})`}
            </button>
          )}

          <button
            onClick={() => {
              setSelectedDocType('Vehicle RC');
              setOcrHint('');
              setShowUploadModal(true);
            }}
            className="btn btn-primary btn-sm"
          >
            <Upload size={14} />
            Upload New Certificate
          </button>
        </div>
      </div>

      {/* Offline Vault / Sync Status Banner */}
      {(!isOnline || usingOfflineVault || pendingSyncCount > 0) && (
        <div style={{
          background: 'var(--status-expiring-bg)',
          border: '1px solid var(--status-expiring-border)',
          borderRadius: 'var(--radius-md)',
          padding: '14px 18px',
          marginBottom: '20px',
          display: 'flex',
          alignItems: 'center',
          justifyContent: 'space-between',
          flexWrap: 'wrap',
          gap: '12px'
        }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: '12px' }}>
            <WifiOff size={18} color="var(--status-expiring)" />
            <div style={{ fontSize: '0.84rem', color: 'var(--text-primary)' }}>
              <strong>{!isOnline || usingOfflineVault ? 'No Signal / Offline Vault Active: ' : 'Pending Cloud Sync: '}</strong>
              <span style={{ color: 'var(--text-secondary)' }}>
                {!isOnline || usingOfflineVault
                  ? 'Displaying locally stored certificates and expiry checks. Any certificate you upload or preview works offline and syncs automatically once signal returns.'
                  : `${pendingSyncCount} certificate upload(s) saved offline are waiting to sync with RTO cloud.`}
              </span>
            </div>
          </div>
          {pendingSyncCount > 0 && (
            <span className="badge badge-expiring">{pendingSyncCount} Queued for Sync</span>
          )}
        </div>
      )}

      {syncNotice && (
        <div style={{
          padding: '12px 16px',
          borderRadius: 'var(--radius-sm)',
          marginBottom: '20px',
          fontSize: '0.84rem',
          display: 'flex',
          alignItems: 'center',
          justifyContent: 'space-between',
          background: syncNotice.type === 'success' ? 'var(--status-valid-bg)' : 'var(--status-expired-bg)',
          color: syncNotice.type === 'success' ? 'var(--status-valid)' : 'var(--status-expired)',
          border: `1px solid ${syncNotice.type === 'success' ? 'var(--status-valid-border)' : 'var(--status-expired-border)'}`
        }}>
          <span style={{ fontWeight: 600 }}>{syncNotice.text}</span>
          <button
            onClick={() => setSyncNotice(null)}
            style={{ background: 'transparent', border: 'none', color: 'inherit', cursor: 'pointer' }}
          >
            <X size={16} />
          </button>
        </div>
      )}

      {/* Compliance Workflow Notice */}
      <div style={{
        background: 'var(--surface-white)',
        border: '1px solid var(--border-light)',
        borderRadius: 'var(--radius-md)',
        padding: '16px 20px',
        marginBottom: '28px',
        display: 'flex',
        alignItems: 'center',
        gap: '14px',
        boxShadow: 'var(--shadow-xs)'
      }}>
        <div style={{
          width: '36px',
          height: '36px',
          borderRadius: '50%',
          background: 'var(--primary-accent-soft)',
          display: 'flex',
          alignItems: 'center',
          justifyContent: 'center',
          color: 'var(--primary-accent)',
          flexShrink: 0
        }}>
          <ShieldCheck size={20} />
        </div>
        <div style={{ fontSize: '0.85rem', color: 'var(--text-secondary)' }}>
          <strong style={{ color: 'var(--text-primary)' }}>Admin-Controlled Regulatory Verification: </strong>
          Drivers cannot manually alter validity flags. Uploaded documents automatically enter <span style={{ color: 'var(--status-pending)', fontWeight: 700 }}>Pending Review</span> until approved by an authorized RTO border officer through the Admin portal.
        </div>
      </div>

      {/* Document Cards Grid */}
      {loading ? (
        <div style={{ display: 'flex', justifyContent: 'center', padding: '60px' }}>
          <Loader2 className="animate-spin" size={38} color="var(--primary-accent)" />
        </div>
      ) : (
        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(320px, 1fr))', gap: '24px' }}>
          {MANDATORY_DOCS.map((docName) => {
            const doc = getDocData(docName);
            const adminStatus = doc?.admin_status || (doc ? 'approved' : 'not_uploaded');
            const validity = doc?.status || 'valid';
            const hasFile = Boolean(doc?.file_path);

            return (
              <div
                key={docName}
                className="card-clean"
                style={{
                  display: 'flex',
                  flexDirection: 'column',
                  justifyContent: 'space-between',
                  borderLeft: adminStatus === 'approved' && validity === 'valid'
                    ? '4px solid var(--status-valid)'
                    : adminStatus === 'pending'
                    ? '4px solid var(--status-pending)'
                    : adminStatus === 'rejected'
                    ? '4px solid var(--status-expired)'
                    : '4px solid var(--status-expiring)'
                }}
              >
                <div>
                  <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start', marginBottom: '14px' }}>
                    <div style={{ display: 'flex', alignItems: 'center', gap: '10px' }}>
                      <div style={{
                        width: '38px',
                        height: '38px',
                        borderRadius: '10px',
                        background: 'var(--primary-accent-soft)',
                        display: 'flex',
                        alignItems: 'center',
                        justifyContent: 'center',
                        color: 'var(--primary-accent)'
                      }}>
                        <FileText size={18} />
                      </div>
                      <div>
                        <h3 style={{ fontSize: '1rem', fontWeight: 700, color: 'var(--text-primary)' }}>{docName}</h3>
                        <span style={{ fontSize: '0.72rem', color: 'var(--text-secondary)' }}>
                          {doc?.document_number ? `No: ${doc.document_number}` : 'Statutory Motor Vehicles Act'}
                        </span>
                      </div>
                    </div>

                    {/* Status Badge */}
                    {adminStatus === 'pending' ? (
                      <span className="badge badge-pending">
                        <Clock size={12} /> Pending Review
                      </span>
                    ) : adminStatus === 'rejected' ? (
                      <span className="badge badge-rejected">
                        <XCircle size={12} /> Rejected
                      </span>
                    ) : doc ? (
                      validity === 'valid' ? (
                        <span className="badge badge-valid">
                          <CheckCircle2 size={12} /> Approved & Valid
                        </span>
                      ) : validity === 'expiring' ? (
                        <span className="badge badge-expiring">
                          <AlertTriangle size={12} /> Expiring Soon
                        </span>
                      ) : (
                        <span className="badge badge-expired">
                          <XCircle size={12} /> Expired
                        </span>
                      )
                    ) : (
                      <span className="badge badge-pending">Not Uploaded</span>
                    )}
                  </div>

                  {/* Dates & Details */}
                  <div style={{ background: 'var(--surface-subtle)', padding: '12px 14px', borderRadius: 'var(--radius-sm)', marginBottom: '16px', display: 'flex', flexDirection: 'column', gap: '6px', fontSize: '0.825rem', border: '1px solid var(--border-light)' }}>
                    <div style={{ display: 'flex', justifyContent: 'space-between' }}>
                      <span style={{ color: 'var(--text-secondary)' }}>Valid Until / Expiry:</span>
                      <strong style={{ color: 'var(--text-primary)' }}>{doc?.expiry || 'Dec 2026'}</strong>
                    </div>
                    {doc?.from_date && (
                      <div style={{ display: 'flex', justifyContent: 'space-between' }}>
                        <span style={{ color: 'var(--text-secondary)' }}>Issued On:</span>
                        <span style={{ color: 'var(--text-secondary)' }}>{doc.from_date}</span>
                      </div>
                    )}
                  </div>

                  {/* Rejection Note if applicable */}
                  {adminStatus === 'rejected' && (
                    <div style={{
                      background: 'var(--status-expired-bg)',
                      border: '1px solid var(--status-expired-border)',
                      borderRadius: 'var(--radius-sm)',
                      padding: '10px 12px',
                      fontSize: '0.78rem',
                      color: 'var(--status-expired)',
                      marginBottom: '16px'
                    }}>
                      <strong>RTO Rejection Reason:</strong> {doc?.rejection_reason || 'Certificate illegible or mismatching chassis serial.'}
                    </div>
                  )}
                </div>

                {/* Actions */}
                <div style={{ display: 'flex', gap: '10px', paddingTop: '12px', borderTop: '1px solid var(--border-light)' }}>
                  <button
                    onClick={() => {
                      setSelectedDocType(docName);
                      setShowUploadModal(true);
                    }}
                    className="btn btn-secondary btn-sm"
                    style={{ flex: 1 }}
                  >
                    <Upload size={14} />
                    {doc ? 'Re-upload' : 'Upload'}
                  </button>

                  {(hasFile || doc?.localCached) && (
                    <button
                      onClick={() => setPreviewDoc(doc)}
                      className="btn btn-outline btn-sm"
                      title="Inspect Document (Works Offline & Online)"
                    >
                      <Eye size={14} />
                      Preview
                    </button>
                  )}
                </div>
              </div>
            );
          })}
        </div>
      )}

      {/* Upload & OCR Modal */}
      {showUploadModal && (
        <div style={{
          position: 'fixed',
          top: 0,
          left: 0,
          right: 0,
          bottom: 0,
          background: 'rgba(16, 24, 39, 0.7)',
          backdropFilter: 'blur(8px)',
          zIndex: 200,
          display: 'flex',
          alignItems: 'center',
          justifyContent: 'center',
          padding: '20px'
        }}>
          <div style={{
            width: '100%',
            maxWidth: '520px',
            background: 'var(--surface-white)',
            borderRadius: 'var(--radius-lg)',
            padding: '32px',
            boxShadow: 'var(--shadow-lg)'
          }}>
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '20px' }}>
              <h3 style={{ fontSize: '1.25rem', fontWeight: 800 }}>Upload Commercial Certificate</h3>
              <button
                onClick={() => setShowUploadModal(false)}
                style={{ background: 'transparent', border: 'none', color: 'var(--text-secondary)', cursor: 'pointer' }}
              >
                <X size={20} />
              </button>
            </div>

            {uploadMessage && (
              <div style={{
                padding: '12px 14px',
                borderRadius: '8px',
                marginBottom: '16px',
                fontSize: '0.84rem',
                display: 'flex',
                alignItems: 'center',
                gap: '8px',
                background: uploadMessage.type === 'success' ? 'var(--status-valid-bg)' : 'var(--status-expired-bg)',
                color: uploadMessage.type === 'success' ? 'var(--status-valid)' : 'var(--status-expired)',
                border: `1px solid ${uploadMessage.type === 'success' ? 'var(--status-valid-border)' : 'var(--status-expired-border)'}`
              }}>
                {uploadMessage.type === 'success' ? <CheckCircle2 size={16} /> : <AlertCircle size={16} />}
                <span>{uploadMessage.text}</span>
              </div>
            )}

            <form onSubmit={handleUploadSubmit} style={{ display: 'flex', flexDirection: 'column', gap: '16px' }}>
              <div>
                <label style={{ display: 'block', fontSize: '0.78rem', fontWeight: 600, marginBottom: '6px' }}>
                  Document Classification *
                </label>
                <select
                  value={selectedDocType}
                  onChange={(e) => setSelectedDocType(e.target.value)}
                  className="select-field"
                >
                  {MANDATORY_DOCS.map((d) => (
                    <option key={d} value={d}>{d}</option>
                  ))}
                </select>
              </div>

              {/* File Attachment Dropzone */}
              <div>
                <label style={{ display: 'block', fontSize: '0.78rem', fontWeight: 600, marginBottom: '6px' }}>
                  Upload Document Scan (PDF, PNG, JPG) *
                </label>
                <input
                  type="file"
                  ref={fileInputRef}
                  onChange={handleFileChange}
                  accept=".pdf,image/*"
                  style={{ display: 'none' }}
                />
                <div
                  onClick={() => fileInputRef.current?.click()}
                  style={{
                    border: '2px dashed var(--border-light-strong)',
                    borderRadius: 'var(--radius-md)',
                    padding: '24px',
                    textAlign: 'center',
                    cursor: 'pointer',
                    background: uploadFile ? 'var(--surface-subtle)' : 'transparent',
                    transition: 'all 0.15s ease'
                  }}
                >
                  <Upload size={28} color="var(--primary-accent)" style={{ margin: '0 auto 8px' }} />
                  {uploadFile ? (
                    <div>
                      <strong style={{ fontSize: '0.88rem', color: 'var(--text-primary)' }}>{uploadFile.name}</strong>
                      <span style={{ display: 'block', fontSize: '0.75rem', color: 'var(--text-secondary)' }}>
                        {(uploadFile.size / 1024).toFixed(1)} KB • Click to choose another
                      </span>
                    </div>
                  ) : (
                    <div>
                      <strong style={{ fontSize: '0.88rem', color: 'var(--text-primary)' }}>Click to browse or drop document scan</strong>
                      <span style={{ display: 'block', fontSize: '0.75rem', color: 'var(--text-secondary)', marginTop: '2px' }}>
                        Tesseract OCR will automatically extract the expiry date
                      </span>
                    </div>
                  )}
                </div>
              </div>

              {ocrLoading && (
                <div style={{ display: 'flex', alignItems: 'center', gap: '8px', padding: '10px 14px', background: 'var(--primary-accent-soft)', borderRadius: '8px', fontSize: '0.8rem', color: 'var(--primary-accent)' }}>
                  <Loader2 className="animate-spin" size={14} />
                  <span>OCR neural network reading certificate dates...</span>
                </div>
              )}

              {ocrHint && (
                <div style={{ padding: '10px 14px', background: 'var(--status-expiring-bg)', border: '1px solid var(--status-expiring-border)', borderRadius: '8px', fontSize: '0.78rem', color: 'var(--status-expiring)' }}>
                  {ocrHint}
                </div>
              )}

              {/* Extracted Expiry Date Input */}
              <div>
                <label style={{ display: 'block', fontSize: '0.78rem', fontWeight: 600, marginBottom: '6px' }}>
                  Expiry Date *
                </label>
                <input
                  type="date"
                  required
                  value={expiryDate}
                  onChange={(e) => setExpiryDate(e.target.value)}
                  className="input-field"
                  style={{ fontWeight: 700 }}
                />
              </div>

              <div style={{ display: 'flex', justifyContent: 'flex-end', gap: '10px', marginTop: '12px' }}>
                <button
                  type="button"
                  onClick={() => setShowUploadModal(false)}
                  className="btn btn-secondary"
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  disabled={uploadSubmitting}
                  className="btn btn-primary"
                >
                  {uploadSubmitting ? 'Saving...' : (isOnline ? 'Submit for RTO Approval' : 'Save to Offline Vault')}
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      {/* Document Preview Modal (Offline & Online) */}
      {previewDoc && (
        <div style={{
          position: 'fixed',
          top: 0,
          left: 0,
          right: 0,
          bottom: 0,
          background: 'rgba(16, 24, 39, 0.78)',
          backdropFilter: 'blur(8px)',
          zIndex: 220,
          display: 'flex',
          alignItems: 'center',
          justifyContent: 'center',
          padding: '20px'
        }}>
          <div style={{
            width: '100%',
            maxWidth: '780px',
            maxHeight: '90vh',
            background: 'var(--surface-white)',
            borderRadius: 'var(--radius-lg)',
            padding: '24px',
            boxShadow: 'var(--shadow-lg)',
            display: 'flex',
            flexDirection: 'column',
            gap: '16px'
          }}>
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: '12px' }}>
              <div>
                <h3 style={{ fontSize: '1.15rem', fontWeight: 800 }}>
                  {previewDoc.name || previewDoc.type}
                </h3>
                <span style={{ fontSize: '0.78rem', color: 'var(--text-secondary)' }}>
                  Vehicle: <strong>{activeVehicle}</strong> • Valid Until: <strong>{previewDoc.expiry || '---'}</strong>
                </span>
              </div>
              <div style={{ display: 'flex', alignItems: 'center', gap: '8px' }}>
                {previewUrl && (
                  <a
                    href={previewUrl}
                    download={`${activeVehicle}_${(previewDoc.name || previewDoc.type || 'document').replace(/\s+/g, '_')}`}
                    className="btn btn-secondary btn-sm"
                    style={{ textDecoration: 'none' }}
                  >
                    <Download size={14} />
                    Download
                  </a>
                )}
                <button
                  onClick={() => setPreviewDoc(null)}
                  style={{ background: 'transparent', border: 'none', color: 'var(--text-secondary)', cursor: 'pointer' }}
                >
                  <X size={20} />
                </button>
              </div>
            </div>

            <div style={{
              flex: 1,
              minHeight: '380px',
              maxHeight: '65vh',
              background: 'var(--surface-subtle)',
              borderRadius: 'var(--radius-md)',
              border: '1px solid var(--border-light)',
              overflow: 'auto',
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'center',
              padding: '12px'
            }}>
              {previewLoading ? (
                <div style={{ textAlign: 'center', color: 'var(--text-secondary)' }}>
                  <Loader2 className="animate-spin" size={32} style={{ margin: '0 auto 8px' }} />
                  <p style={{ fontSize: '0.84rem' }}>Loading certificate from {isOnline ? 'vault / server' : 'offline vault'}...</p>
                </div>
              ) : previewUrl ? (
                previewMime.includes('pdf') || String(previewDoc.file_path || '').toLowerCase().endsWith('.pdf') ? (
                  <iframe
                    src={previewUrl}
                    title="Certificate Preview"
                    style={{ width: '100%', height: '58vh', border: 0, borderRadius: '8px', background: '#fff' }}
                  />
                ) : (
                  <img
                    src={previewUrl}
                    alt={previewDoc.name || 'Certificate'}
                    style={{ maxWidth: '100%', maxHeight: '58vh', objectFit: 'contain', borderRadius: '8px' }}
                  />
                )
              ) : (
                <div style={{ textAlign: 'center', padding: '24px', maxWidth: '420px' }}>
                  <AlertCircle size={32} color="var(--status-expiring)" style={{ margin: '0 auto 10px' }} />
                  <p style={{ fontSize: '0.88rem', color: 'var(--text-primary)', fontWeight: 700, marginBottom: '6px' }}>
                    Offline Metadata Available
                  </p>
                  <p style={{ fontSize: '0.8rem', color: 'var(--text-secondary)', lineHeight: 1.5 }}>
                    {previewError || 'File preview is unavailable right now.'}
                  </p>
                </div>
              )}
            </div>
          </div>
        </div>
      )}
    </div>
  );
};

export default Documents;
