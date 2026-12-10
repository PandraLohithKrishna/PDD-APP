import { useState, useEffect, useCallback } from 'react';
import { Link } from 'react-router-dom';
import {
  FileText, Clock, Loader2, Navigation,
  RefreshCw, Sun, Cloud, CloudRain, CloudFog, CloudLightning,
  Thermometer, MapPin, Truck, TrendingUp
} from 'lucide-react';
import {
  ResponsiveContainer, BarChart, Bar, XAxis, YAxis, Tooltip, CartesianGrid
} from 'recharts';
import { getCompliance, getDocuments, getTaxAnalytics, getTransitHistory } from '../services/api';
import { fetchCurrentLocationWeather } from '../services/weatherService';

const Dashboard = ({ activeVehicle }) => {
  const [loading, setLoading] = useState(true);
  const [complianceData, setComplianceData] = useState(null);
  const [documents, setDocuments] = useState([]);
  const [taxAnalytics, setTaxAnalytics] = useState([]);
  const [recentTrips, setRecentTrips] = useState([]);
  const [weather, setWeather] = useState(null);
  const [weatherLoading, setWeatherLoading] = useState(true);

  const loadWeather = useCallback(async () => {
    setWeatherLoading(true);
    try {
      const data = await fetchCurrentLocationWeather(activeVehicle);
      setWeather(data);
    } catch {
      setWeather(null);
    } finally {
      setWeatherLoading(false);
    }
  }, [activeVehicle]);

  const loadDashboardData = useCallback(async () => {
    if (!activeVehicle) return;
    setLoading(true);
    try {
      const [compRes, docsRes, taxRes, tripsRes] = await Promise.all([
        getCompliance(activeVehicle).catch(() => null),
        getDocuments(activeVehicle).catch(() => null),
        getTaxAnalytics(activeVehicle).catch(() => null),
        getTransitHistory(activeVehicle).catch(() => null),
      ]);

      if (compRes && compRes.status === 'success') {
        setComplianceData(compRes);
      }
      if (docsRes && docsRes.documents) {
        setDocuments(docsRes.documents);
      }
      if (taxRes && taxRes.analytics) {
        setTaxAnalytics(taxRes.analytics);
      }
      if (tripsRes && tripsRes.trips) {
        setRecentTrips(tripsRes.trips.slice(0, 3));
      }
    } catch (err) {
      console.warn('Dashboard data fetch note:', err);
    } finally {
      setLoading(false);
    }
  }, [activeVehicle]);

  useEffect(() => {
    let active = true;
    const init = async () => {
      if (active) {
        await Promise.all([loadDashboardData(), loadWeather()]);
      }
    };
    init();
    return () => {
      active = false;
    };
  }, [loadDashboardData, loadWeather]);

  if (loading) {
    return (
      <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', height: '65vh', gap: '16px' }}>
        <Loader2 className="animate-spin" size={42} color="var(--primary-accent)" />
        <p style={{ color: 'var(--text-secondary)', fontSize: '0.9rem' }}>
          Querying VAHAN Gateway & BorderPass Cloud for {activeVehicle}...
        </p>
      </div>
    );
  }

  const isClear = complianceData?.compliance_status === 'valid';
  const isExpired = complianceData?.compliance_status === 'invalid' || complianceData?.compliance_status === 'expired';

  const renderDocBadge = (doc) => {
    const adminStatus = doc.admin_status || 'approved';
    const validity = doc.status || 'valid';

    if (adminStatus === 'pending') {
      return <span className="badge badge-pending">Pending Review</span>;
    }
    if (adminStatus === 'rejected') {
      return <span className="badge badge-rejected">Rejected</span>;
    }
    if (validity === 'valid') {
      return <span className="badge badge-valid">Approved & Valid</span>;
    }
    if (validity === 'expiring') {
      return <span className="badge badge-expiring">Expiring Soon</span>;
    }
    return <span className="badge badge-expired">Expired</span>;
  };

  const renderWeatherIcon = (kind) => {
    if (kind === 'rain') return <CloudRain size={18} color="var(--primary-accent)" />;
    if (kind === 'cloudy') return <Cloud size={18} color="var(--text-secondary)" />;
    if (kind === 'fog') return <CloudFog size={18} color="var(--text-secondary)" />;
    if (kind === 'storm') return <CloudLightning size={18} color="var(--warm-accent)" />;
    if (kind === 'clear') return <Sun size={18} color="var(--warm-accent)" />;
    return <Thermometer size={18} color="var(--primary-accent)" />;
  };

  return (
    <div className="animate-fade-in">
      {/* Top Header Bar */}
      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: '16px', marginBottom: '28px' }}>
        <div>
          <div style={{ display: 'flex', alignItems: 'center', gap: '10px' }}>
            <h1 style={{ fontSize: '1.75rem', fontWeight: 800, color: 'var(--text-primary)' }}>Fleet Command Center</h1>
            <button
              onClick={loadDashboardData}
              title="Refresh Data"
              className="btn btn-ghost btn-sm"
              style={{ padding: '6px', border: '1px solid var(--border-light)' }}
            >
              <RefreshCw size={14} />
            </button>
          </div>
          <p style={{ color: 'var(--text-secondary)', fontSize: '0.875rem', marginTop: '4px' }}>
            Real-time compliance surveillance for Active Commercial Vehicle: <strong style={{ color: 'var(--text-primary)', fontFamily: 'monospace' }}>{activeVehicle}</strong>
          </p>
        </div>

        {/* Live Current-Location Temperature Bar */}
        <div style={{
          display: 'flex',
          alignItems: 'center',
          gap: '12px',
          padding: '8px 14px',
          background: 'var(--surface-white)',
          border: '1px solid var(--border-light)',
          borderRadius: 'var(--radius-md)',
          boxShadow: 'var(--shadow-xs)'
        }}>
          <div style={{
            width: '34px',
            height: '34px',
            borderRadius: '8px',
            background: 'var(--surface-subtle)',
            border: '1px solid var(--border-light)',
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'center',
            flexShrink: 0
          }}>
            {weatherLoading ? <Loader2 size={16} className="animate-spin" color="var(--primary-accent)" /> : renderWeatherIcon(weather?.kind)}
          </div>

          <div style={{ display: 'flex', alignItems: 'center', gap: '10px' }}>
            <div>
              <div style={{ display: 'flex', alignItems: 'baseline', gap: '6px' }}>
                <span style={{ fontSize: '1.15rem', fontWeight: 800, color: 'var(--text-primary)', lineHeight: 1 }}>
                  {weather && weather.temperature !== null ? `${weather.temperature}°C` : (weatherLoading ? '--°C' : 'N/A')}
                </span>
                <span style={{ fontSize: '0.75rem', fontWeight: 600, color: 'var(--text-secondary)' }}>
                  {weather?.condition || (weatherLoading ? 'Locating...' : 'Weather unavailable')}
                </span>
              </div>
              <div style={{ display: 'flex', alignItems: 'center', gap: '4px', fontSize: '0.72rem', color: 'var(--text-secondary)', marginTop: '3px' }}>
                <MapPin size={11} color="var(--primary-accent)" />
                <span>
                  {weather
                    ? (weather.state && weather.state !== weather.city ? `${weather.city}, ${weather.state}` : weather.city)
                    : 'Detecting location'}
                </span>
                {weather?.humidity !== null && weather?.humidity !== undefined && (
                  <span style={{ color: 'var(--text-muted)' }}>• {weather.humidity}% RH</span>
                )}
              </div>
            </div>

            <button
              type="button"
              onClick={loadWeather}
              disabled={weatherLoading}
              title="Sync current location temperature"
              className="btn btn-ghost btn-sm"
              style={{ padding: '5px', border: '1px solid var(--border-light)', borderRadius: '6px' }}
            >
              <RefreshCw size={12} className={weatherLoading ? 'animate-spin' : ''} />
            </button>
          </div>
        </div>
      </div>

      {/* Hero Status + Vehicle Overview Grid */}
      <div style={{ display: 'grid', gridTemplateColumns: '1.45fr 1fr', gap: '24px', marginBottom: '28px' }}>
        {/* Main Status Hero Card */}
        <div className="card-clean" style={{
          display: 'flex',
          flexDirection: 'column',
          justifyContent: 'space-between',
          borderLeft: `4px solid ${isClear ? 'var(--status-valid)' : isExpired ? 'var(--status-expired)' : 'var(--status-expiring)'}`
        }}>
          <div>
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start', marginBottom: '16px' }}>
              <span style={{ fontSize: '0.75rem', color: 'var(--text-secondary)', textTransform: 'uppercase', letterSpacing: '0.06em', fontWeight: 700 }}>
                Interstate Corridor Status
              </span>
              <span className={`badge ${isClear ? 'badge-valid' : isExpired ? 'badge-expired' : 'badge-expiring'}`}>
                {isClear ? 'CLEARED FOR TRANSIT' : isExpired ? 'ACTION REQUIRED: EXPIRED' : 'CAUTION: EXPIRING SOON'}
              </span>
            </div>

            <h2 style={{ fontSize: '1.5rem', fontWeight: 800, marginBottom: '8px', color: 'var(--text-primary)' }}>
              {isClear
                ? 'All Clear for Interstate Highway Transit'
                : isExpired
                ? 'Checkpost Entry Warning: Expired Certificates'
                : 'Attention: Review Expiring Certificates Soon'}
            </h2>

            <p style={{ fontSize: '0.88rem', color: 'var(--text-secondary)', lineHeight: 1.6, maxWidth: '520px' }}>
              {isClear
                ? 'Vehicle documents meet all statutory National Permit, Tax, and Insurance mandates. Speed clearance authorized across all state border checkposts.'
                : 'One or more certificates failed compliance check. Please update papers in the Digital Locker prior to crossing state boundaries.'}
            </p>
          </div>

          <div style={{ display: 'flex', gap: '12px', marginTop: '24px' }}>
            <Link to="/app/route" className="btn btn-primary btn-sm">
              <Navigation size={15} />
              Plan Next Route
            </Link>
            <Link to="/app/documents" className="btn btn-secondary btn-sm">
              <FileText size={15} />
              Manage Locker
            </Link>
          </div>
        </div>

        {/* Vehicle Specifications Card */}
        <div className="card-clean" style={{ display: 'flex', flexDirection: 'column', justifyContent: 'space-between' }}>
          <div>
            <h3 style={{ fontSize: '1.05rem', marginBottom: '16px', display: 'flex', alignItems: 'center', gap: '8px' }}>
              <Truck size={17} color="var(--primary-accent)" />
              Vehicle Specifications
            </h3>

            <div style={{ display: 'flex', flexDirection: 'column', gap: '10px' }}>
              <div style={{ display: 'flex', justifyContent: 'space-between', paddingBottom: '8px', borderBottom: '1px solid var(--border-light)' }}>
                <span style={{ fontSize: '0.825rem', color: 'var(--text-secondary)' }}>Registration Number:</span>
                <strong style={{ color: 'var(--text-primary)', fontSize: '0.9rem', fontFamily: 'monospace' }}>{activeVehicle}</strong>
              </div>

              <div style={{ display: 'flex', justifyContent: 'space-between', paddingBottom: '8px', borderBottom: '1px solid var(--border-light)' }}>
                <span style={{ fontSize: '0.825rem', color: 'var(--text-secondary)' }}>Classification:</span>
                <span style={{ color: 'var(--primary-accent)', fontWeight: 700, fontSize: '0.825rem' }}>{complianceData?.type || 'Heavy Wheeler (3+ Axle Freight)'}</span>
              </div>

              <div style={{ display: 'flex', justifyContent: 'space-between', paddingBottom: '8px', borderBottom: '1px solid var(--border-light)' }}>
                <span style={{ fontSize: '0.825rem', color: 'var(--text-secondary)' }}>Registered Operator:</span>
                <span style={{ color: 'var(--text-primary)', fontSize: '0.85rem', fontWeight: 600 }}>{complianceData?.driver_name || 'Registered Driver'} (Verified)</span>
              </div>

              <div style={{ display: 'flex', justifyContent: 'space-between' }}>
                <span style={{ fontSize: '0.825rem', color: 'var(--text-secondary)' }}>FASTag & Transit Link:</span>
                <span style={{ color: 'var(--status-valid)', fontWeight: 700, fontSize: '0.825rem' }}>Active / Linked</span>
              </div>
            </div>
          </div>

          <div style={{ background: 'var(--surface-subtle)', padding: '10px 14px', borderRadius: 'var(--radius-sm)', fontSize: '0.75rem', color: 'var(--text-secondary)', marginTop: '16px', border: '1px solid var(--border-light)' }}>
            National Permit valid for all-India transit under Section 88(9) of Motor Vehicles Act.
          </div>
        </div>
      </div>

      {/* 6-Month State Tax Analytics Chart */}
      <div className="card-clean" style={{ marginBottom: '28px', padding: '28px' }}>
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '20px', flexWrap: 'wrap', gap: '12px' }}>
          <div>
            <h3 style={{ fontSize: '1.15rem', fontWeight: 800, display: 'flex', alignItems: 'center', gap: '8px' }}>
              <TrendingUp size={18} color="var(--primary-accent)" />
              6-Month Interstate Tax & Toll Analytics
            </h3>
            <p style={{ fontSize: '0.825rem', color: 'var(--text-secondary)' }}>
              Historical audit of state border entry road taxes and national highway toll debits.
            </p>
          </div>

          <div style={{ display: 'flex', gap: '16px', fontSize: '0.8rem', color: 'var(--text-secondary)' }}>
            <span style={{ display: 'flex', alignItems: 'center', gap: '6px' }}>
              <span style={{ width: '10px', height: '10px', background: 'var(--primary-accent)', borderRadius: '2px' }}></span>
              State Border Tax
            </span>
            <span style={{ display: 'flex', alignItems: 'center', gap: '6px' }}>
              <span style={{ width: '10px', height: '10px', background: 'var(--secondary-accent)', borderRadius: '2px' }}></span>
              Toll Plaza Charges
            </span>
          </div>
        </div>

        <div style={{ height: '260px', width: '100%' }}>
          <ResponsiveContainer width="100%" height="100%">
            <BarChart data={taxAnalytics} margin={{ top: 10, right: 10, left: -10, bottom: 0 }}>
              <CartesianGrid strokeDasharray="3 3" stroke="#E5E9F0" vertical={false} />
              <XAxis dataKey="month" stroke="#667085" fontSize={12} tickLine={false} />
              <YAxis stroke="#667085" fontSize={12} tickLine={false} axisLine={false} tickFormatter={(val) => `₹${val / 1000}k`} />
              <Tooltip
                contentStyle={{
                  backgroundColor: '#FFFFFF',
                  borderColor: '#E5E9F0',
                  borderRadius: '8px',
                  boxShadow: '0 4px 12px rgba(16, 24, 39, 0.1)',
                  fontSize: '0.8rem'
                }}
                labelFormatter={(_, payload) => payload?.[0]?.payload?.fullMonth || ''}
                formatter={(value) => [`₹${value.toLocaleString('en-IN')}`, '']}
              />
              <Bar dataKey="stateTax" name="State Border Tax" fill="#315EFB" radius={[4, 4, 0, 0]} />
              <Bar dataKey="tollCharges" name="Toll Charges" fill="#0F9D91" radius={[4, 4, 0, 0]} />
            </BarChart>
          </ResponsiveContainer>
        </div>
      </div>

      {/* Bottom Row: Document Matrix & Recent Transit History */}
      <div style={{ display: 'grid', gridTemplateColumns: '1.2fr 1fr', gap: '24px' }}>
        {/* Document Compliance Matrix */}
        <div className="card-clean" style={{ padding: '24px' }}>
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '16px' }}>
            <h3 style={{ fontSize: '1.05rem', fontWeight: 800, display: 'flex', alignItems: 'center', gap: '8px' }}>
              <FileText size={17} color="var(--primary-accent)" />
              Mandatory Compliance Matrix
            </h3>
            <Link to="/app/documents" style={{ fontSize: '0.8rem', color: 'var(--primary-accent)', fontWeight: 600 }}>
              View All &rarr;
            </Link>
          </div>

          <div style={{ display: 'flex', flexDirection: 'column', gap: '10px' }}>
            {documents.slice(0, 4).map((doc, i) => (
              <div key={i} style={{
                display: 'flex',
                justifyContent: 'space-between',
                alignItems: 'center',
                padding: '10px 14px',
                background: 'var(--surface-subtle)',
                borderRadius: '8px',
                border: '1px solid var(--border-light)'
              }}>
                <div>
                  <strong style={{ fontSize: '0.86rem', display: 'block', color: 'var(--text-primary)' }}>
                    {doc.name || doc.type}
                  </strong>
                  <span style={{ fontSize: '0.72rem', color: 'var(--text-secondary)' }}>
                    Exp: {doc.expiry || 'Active'}
                  </span>
                </div>
                {renderDocBadge(doc)}
              </div>
            ))}
          </div>
        </div>

        {/* Recent Transit History */}
        <div className="card-clean" style={{ padding: '24px' }}>
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '16px' }}>
            <h3 style={{ fontSize: '1.05rem', fontWeight: 800, display: 'flex', alignItems: 'center', gap: '8px' }}>
              <Clock size={17} color="var(--secondary-accent)" />
              Recent Transit Corridors
            </h3>
            <Link to="/app/history" style={{ fontSize: '0.8rem', color: 'var(--secondary-accent)', fontWeight: 600 }}>
              Full Ledger &rarr;
            </Link>
          </div>

          <div style={{ display: 'flex', flexDirection: 'column', gap: '10px' }}>
            {recentTrips.length === 0 ? (
              <div style={{ padding: '20px', textAlign: 'center', color: 'var(--text-secondary)', fontSize: '0.84rem' }}>
                No recent trips on ledger. Dispatch a transit journey from Route Planner.
              </div>
            ) : (
              recentTrips.map((t, idx) => (
                <div key={idx} style={{
                  padding: '10px 14px',
                  background: 'var(--surface-subtle)',
                  borderRadius: '8px',
                  border: '1px solid var(--border-light)',
                  display: 'flex',
                  justifyContent: 'space-between',
                  alignItems: 'center'
                }}>
                  <div>
                    <strong style={{ fontSize: '0.86rem', color: 'var(--text-primary)' }}>
                      {t.start_location} &rarr; {t.end_location}
                    </strong>
                    <span style={{ display: 'block', fontSize: '0.72rem', color: 'var(--text-secondary)', marginTop: '2px' }}>
                      {new Date(t.created_at).toLocaleDateString('en-IN', { day: 'numeric', month: 'short', year: 'numeric' })}
                    </span>
                  </div>
                  <strong style={{ color: 'var(--primary-accent)', fontSize: '0.9rem' }}>
                    ₹{t.total_tax ? parseFloat(t.total_tax).toLocaleString('en-IN') : '2,800'}
                  </strong>
                </div>
              ))
            )}
          </div>
        </div>
      </div>
    </div>
  );
};

export default Dashboard;
