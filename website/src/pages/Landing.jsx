import React, { useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import {
  ShieldCheck, ArrowRight, MapPin, QrCode, FileText, CheckCircle2,
  Clock, Shield, Award, Navigation, Truck, Zap, Lock, ChevronRight,
  Sparkles, Layers, Activity, Smartphone, BarChart3, AlertCircle,
  Building2, Check, ExternalLink, Globe, KeyRound, RefreshCw, UserCheck
} from 'lucide-react';
import Logo from '../components/Logo';
import Truck3DCanvas from '../components/Truck3DCanvas';
import { analyzeRoute } from '../services/api';
import { getOfficialStateTax, getOfficialStateAct } from '../utils/govtTaxRates';

const INDIAN_STATES = [
  'Andhra Pradesh', 'Arunachal Pradesh', 'Assam', 'Bihar', 'Chhattisgarh',
  'Goa', 'Gujarat', 'Haryana', 'Himachal Pradesh', 'Jharkhand', 'Karnataka',
  'Kerala', 'Madhya Pradesh', 'Maharashtra', 'Manipur', 'Meghalaya', 'Mizoram',
  'Nagaland', 'Odisha', 'Punjab', 'Rajasthan', 'Sikkim', 'Tamil Nadu',
  'Telangana', 'Tripura', 'Uttar Pradesh', 'Uttarakhand', 'West Bengal'
];

const Landing = () => {
  const navigate = useNavigate();

  // Route Demonstration States
  const [startState, setStartState] = useState('Gujarat');
  const [destState, setDestState] = useState('Maharashtra');
  const [vehicleClass, setVehicleClass] = useState('Heavy Wheeler');
  const [calcLoading, setCalcLoading] = useState(false);
  const [calcResult, setCalcResult] = useState({
    route: ['Gujarat', 'Maharashtra'],
    taxBreakdown: [
      { state: 'Maharashtra', tax: 2800, act: 'Bombay Motor Vehicles Tax Act (Sec 3)' }
    ],
    totalTax: 2800,
    distanceKm: 460
  });

  const handleCalculateDemo = async () => {
    if (startState === destState) return;
    setCalcLoading(true);
    try {
      const res = await analyzeRoute(startState, destState, 'DEMO-TRUCK', vehicleClass);
      if (res && res.status === 'success') {
        setCalcResult({
          route: [startState, ...(res.intermediate_states || []), destState],
          taxBreakdown: res.tax_breakdown || [{ state: destState, tax: res.total_tax || 2500, act: `${destState} Motor Vehicles Taxation Act` }],
          totalTax: res.total_tax || 2500,
          distanceKm: (res.intermediate_states?.length || 1) * 360 + 240
        });
      } else {
        const defaultRate = getOfficialStateTax(destState, vehicleClass);
        setCalcResult({
          route: [startState, destState],
          taxBreakdown: [{ state: destState, tax: defaultRate, act: getOfficialStateAct(destState) }],
          totalTax: defaultRate,
          distanceKm: 420
        });
      }
    } catch {
      const defaultRate = getOfficialStateTax(destState, vehicleClass);
      setCalcResult({
        route: [startState, destState],
        taxBreakdown: [{ state: destState, tax: defaultRate, act: getOfficialStateAct(destState) }],
        totalTax: defaultRate,
        distanceKm: 420
      });
    } finally {
      setCalcLoading(false);
    }
  };

  return (
    <div style={{ minHeight: '100vh', background: 'var(--primary-dark)', color: 'var(--dark-text-primary)', overflowX: 'hidden' }}>
      
      {/* 1. Global Navigation Bar */}
      <nav style={{
        position: 'fixed',
        top: 0,
        left: 0,
        right: 0,
        height: '74px',
        background: 'rgba(16, 24, 39, 0.92)',
        backdropFilter: 'blur(16px)',
        borderBottom: '1px solid var(--dark-border)',
        zIndex: 100,
        display: 'flex',
        alignItems: 'center',
        justifyContent: 'space-between',
        padding: '0 36px'
      }}>
        <div style={{ display: 'flex', alignItems: 'center', gap: '32px' }}>
          <Logo size={34} withText={true} />
          
          <div style={{ display: 'flex', alignItems: 'center', gap: '26px' }} className="hidden-mobile">
            <a href="#problem" style={{ fontSize: '0.88rem', color: 'var(--dark-text-secondary)', fontWeight: 500, transition: 'color 0.2s' }}>The Problem</a>
            <a href="#solution" style={{ fontSize: '0.88rem', color: 'var(--dark-text-secondary)', fontWeight: 500 }}>Solution</a>
            <a href="#how-it-works" style={{ fontSize: '0.88rem', color: 'var(--dark-text-secondary)', fontWeight: 500 }}>How It Works</a>
            <a href="#features" style={{ fontSize: '0.88rem', color: 'var(--dark-text-secondary)', fontWeight: 500 }}>Features</a>
            <a href="#route-demo" style={{ fontSize: '0.88rem', color: 'var(--dark-text-secondary)', fontWeight: 500 }}>Route Demo</a>
            <a href="#security" style={{ fontSize: '0.88rem', color: 'var(--dark-text-secondary)', fontWeight: 500 }}>Security</a>
          </div>
        </div>

        {/* Unified Platform Entry Points */}
        <div style={{ display: 'flex', alignItems: 'center', gap: '12px' }}>
          {/* Admin Authority Pill */}
          <button
            onClick={() => navigate('/app/admin')}
            className="btn btn-ghost btn-sm"
            style={{ color: 'var(--dark-text-secondary)', border: '1px solid var(--dark-border)', background: 'rgba(255, 255, 255, 0.04)' }}
          >
            <Shield size={14} color="var(--warm-accent)" />
            RTO Admin Authority
          </button>

          {/* Unified Auth */}
          <button
            onClick={() => navigate('/auth')}
            className="btn btn-ghost btn-sm"
            style={{ color: 'var(--dark-text-primary)' }}
          >
            Sign In / Register
          </button>

          {/* Primary CTA: Launch Platform */}
          <button
            onClick={() => navigate('/app/dashboard')}
            className="btn btn-primary btn-sm"
          >
            Launch Transit Platform
            <ArrowRight size={14} />
          </button>
        </div>
      </nav>

      {/* 2. Hero Section: Cinematic 3D Truck & Mission */}
      <section style={{
        paddingTop: '136px',
        paddingBottom: '90px',
        position: 'relative',
        background: 'linear-gradient(180deg, #101827 0%, #152033 100%)',
        borderBottom: '1px solid var(--dark-border)'
      }}>
        <div style={{ maxWidth: '1280px', margin: '0 auto', padding: '0 32px', display: 'grid', gridTemplateColumns: '1.15fr 0.85fr', gap: '48px', alignItems: 'center' }}>
          <div>
            {/* National Telemetry Pill */}
            <div style={{
              display: 'inline-flex',
              alignItems: 'center',
              gap: '8px',
              padding: '6px 14px',
              background: 'rgba(49, 94, 251, 0.12)',
              border: '1px solid rgba(49, 94, 251, 0.28)',
              borderRadius: '999px',
              fontSize: '0.78rem',
              color: '#93C5FD',
              fontWeight: 600,
              marginBottom: '24px'
            }}>
              <span className="pulse-indicator"></span>
              India's National Commercial Freight Transit Corridor
            </div>

            {/* Main Headline */}
            <h1 style={{
              fontSize: 'clamp(2.6rem, 4.6vw, 4.2rem)',
              lineHeight: 1.08,
              fontWeight: 900,
              letterSpacing: '-0.035em',
              marginBottom: '22px',
              color: '#FFFFFF'
            }}>
              EVERY BORDER.<br />
              <span style={{
                background: 'linear-gradient(135deg, #315EFB 0%, #0F9D91 100%)',
                WebkitBackgroundClip: 'text',
                WebkitTextFillColor: 'transparent'
              }}>ONE PASS.</span><br />
              ZERO HASSLES.
            </h1>

            {/* Supporting Text */}
            <p style={{
              fontSize: '1.12rem',
              color: 'var(--dark-text-secondary)',
              lineHeight: 1.6,
              maxWidth: '540px',
              marginBottom: '36px'
            }}>
              A smarter way to manage interstate vehicle compliance, state-wise taxes, digital documents and commercial transit across India.
            </p>

            {/* Hero CTAs */}
            <div style={{ display: 'flex', flexWrap: 'wrap', gap: '16px', alignItems: 'center' }}>
              <button
                onClick={() => navigate('/app/dashboard')}
                className="btn btn-primary btn-lg"
              >
                Launch Transit Platform
                <ArrowRight size={18} />
              </button>

              <button
                onClick={() => navigate('/app/admin')}
                className="btn btn-secondary btn-lg"
                style={{ background: 'rgba(255, 255, 255, 0.05)', color: '#FFFFFF', borderColor: 'var(--dark-border)', display: 'flex', alignItems: 'center', gap: '8px' }}
              >
                <Shield size={18} color="var(--warm-accent)" />
                RTO Authority Console
              </button>
            </div>

            {/* Trust Badges */}
            <div style={{ display: 'flex', alignItems: 'center', gap: '28px', marginTop: '42px', paddingTop: '28px', borderTop: '1px solid var(--dark-border)' }}>
              <div>
                <strong style={{ display: 'block', fontSize: '1.35rem', fontWeight: 800, color: '#FFFFFF' }}>28 States</strong>
                <span style={{ fontSize: '0.78rem', color: 'var(--dark-text-secondary)' }}>Statutory Motor Vehicle Acts</span>
              </div>
              <div style={{ width: '1px', height: '36px', background: 'var(--dark-border)' }}></div>
              <div>
                <strong style={{ display: 'block', fontSize: '1.35rem', fontWeight: 800, color: '#FFFFFF' }}>100% Offline</strong>
                <span style={{ fontSize: '0.78rem', color: 'var(--dark-text-secondary)' }}>Cryptographic Valley Tokens</span>
              </div>
              <div style={{ width: '1px', height: '36px', background: 'var(--dark-border)' }}></div>
              <div>
                <strong style={{ display: 'block', fontSize: '1.35rem', fontWeight: 800, color: '#FFFFFF' }}>Rule 87</strong>
                <span style={{ fontSize: '0.78rem', color: 'var(--dark-text-secondary)' }}>MoRTH National Permit Ready</span>
              </div>
            </div>
          </div>

          {/* Right Column: Interactive 3D Commercial Truck Model */}
          <div style={{
            position: 'relative',
            height: '460px',
            background: 'radial-gradient(circle at center, rgba(49, 94, 251, 0.12) 0%, rgba(16, 24, 39, 0) 70%)',
            borderRadius: 'var(--radius-xl)',
            overflow: 'hidden',
            border: '1px solid var(--dark-border)',
            boxShadow: 'var(--shadow-dark-card)'
          }}>
            <Truck3DCanvas />
          </div>
        </div>
      </section>

      {/* 3. Section 2 – The Problem (Visual Storytelling) */}
      <section id="problem" style={{ padding: '96px 0', background: 'var(--primary-dark)', borderBottom: '1px solid var(--dark-border)' }}>
        <div style={{ maxWidth: '1280px', margin: '0 auto', padding: '0 32px' }}>
          <div style={{ textAlign: 'center', maxWidth: '680px', margin: '0 auto 64px' }}>
            <span style={{ fontSize: '0.78rem', color: 'var(--warm-accent)', fontWeight: 800, letterSpacing: '0.08em', textTransform: 'uppercase' }}>
              The Transit Challenge
            </span>
            <h2 style={{ fontSize: '2.4rem', fontWeight: 800, color: '#FFFFFF', marginTop: '10px' }}>
              Why Interstate Commercial Transit Stalls at Borders
            </h2>
            <p style={{ color: 'var(--dark-text-secondary)', marginTop: '12px', fontSize: '1.05rem', lineHeight: 1.6 }}>
              Indian freight operators face severe operational friction crossing state boundaries, draining time and profit.
            </p>
          </div>

          <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(260px, 1fr))', gap: '24px' }}>
            {[
              {
                step: '01',
                title: 'Disjointed State Road Taxes',
                desc: '28 independent State Motor Vehicle Taxation Acts with conflicting temporary entry permits, calculation tables, and punitive penalties.'
              },
              {
                step: '02',
                title: 'Paper Document Friction',
                desc: 'Physical RC, PUC, Fitness, and Insurance certificates get lost, damaged, or expired mid-transit without driver forewarning.'
              },
              {
                step: '03',
                title: 'Checkpost Bottlenecks',
                desc: 'Hours wasted in kilometer-long highway queues at border toll plazas waiting for manual RTO officer paper inspection.'
              },
              {
                step: '04',
                title: 'Remote Valley Dead Zones',
                desc: 'Mobile networks drop at remote mountain passes and rural highway sectors, blocking digital verification when needed most.'
              }
            ].map((p, i) => (
              <div key={i} className="card-dark" style={{ position: 'relative', overflow: 'hidden' }}>
                <span style={{ fontSize: '2.5rem', fontWeight: 900, color: 'rgba(255, 255, 255, 0.06)', position: 'absolute', top: '16px', right: '20px' }}>
                  {p.step}
                </span>
                <h3 style={{ fontSize: '1.2rem', color: '#FFFFFF', marginBottom: '10px', marginTop: '12px' }}>{p.title}</h3>
                <p style={{ color: 'var(--dark-text-secondary)', fontSize: '0.88rem', lineHeight: 1.55 }}>{p.desc}</p>
              </div>
            ))}
          </div>
        </div>
      </section>

      {/* 4. Section 3 – B-Pass Solution */}
      <section id="solution" style={{ padding: '96px 0', background: 'linear-gradient(180deg, #152033 0%, #101827 100%)', borderBottom: '1px solid var(--dark-border)' }}>
        <div style={{ maxWidth: '1280px', margin: '0 auto', padding: '0 32px' }}>
          <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '56px', alignItems: 'center' }}>
            <div>
              <span style={{ fontSize: '0.78rem', color: 'var(--secondary-accent)', fontWeight: 800, letterSpacing: '0.08em', textTransform: 'uppercase' }}>
                Unified Platform
              </span>
              <h2 style={{ fontSize: '2.4rem', fontWeight: 800, color: '#FFFFFF', marginTop: '10px', marginBottom: '20px' }}>
                Every Border. One Unified Digital Pass.
              </h2>
              <p style={{ color: 'var(--dark-text-secondary)', fontSize: '1.05rem', lineHeight: 1.6, marginBottom: '28px' }}>
                BorderPass bridges state tax authorities, commercial carriers, and highway checkpost inspectors into a single synchronized digital ecosystem.
              </p>

              <div style={{ display: 'flex', flexDirection: 'column', gap: '18px' }}>
                {[
                  { title: 'Statutory Interstate Tax Engine', desc: 'Pre-calculated border fees pursuant to official State Motor Vehicle Taxation Acts.' },
                  { title: 'Centralized Digital Document Locker', desc: 'Secure repository for RC, Insurance, National Permit, PUC, and Fitness with admin verification.' },
                  { title: 'High-Contrast Scannable B-Pass QR', desc: 'Optical verification in milliseconds with dual online and cryptographic offline fallback.' }
                ].map((item, idx) => (
                  <div key={idx} style={{ display: 'flex', gap: '14px', alignItems: 'flex-start' }}>
                    <div style={{ width: '28px', height: '28px', borderRadius: '50%', background: 'var(--secondary-accent-soft)', border: '1px solid rgba(15, 157, 145, 0.3)', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0, marginTop: '2px' }}>
                      <Check size={14} color="var(--secondary-accent)" />
                    </div>
                    <div>
                      <h4 style={{ fontSize: '1rem', color: '#FFFFFF', marginBottom: '4px' }}>{item.title}</h4>
                      <p style={{ fontSize: '0.86rem', color: 'var(--dark-text-secondary)' }}>{item.desc}</p>
                    </div>
                  </div>
                ))}
              </div>
            </div>

            {/* Visual Feature Showcase Mockup */}
            <div className="card-dark" style={{ padding: '32px', border: '1px solid var(--dark-border)', background: 'rgba(23, 33, 52, 0.85)' }}>
              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '20px', paddingBottom: '16px', borderBottom: '1px solid var(--dark-border)' }}>
                <div style={{ display: 'flex', alignItems: 'center', gap: '10px' }}>
                  <Building2 size={20} color="var(--primary-accent)" />
                  <span style={{ fontSize: '0.85rem', fontWeight: 700, color: '#FFFFFF' }}>PARIVAHAN DIGITAL B-PASS</span>
                </div>
                <span className="badge badge-valid">Fast-Track Cleared</span>
              </div>

              <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '14px', marginBottom: '20px' }}>
                <div style={{ background: 'rgba(16, 24, 39, 0.6)', padding: '12px', borderRadius: '8px', border: '1px solid var(--dark-border)' }}>
                  <span style={{ fontSize: '0.7rem', color: 'var(--dark-text-muted)', textTransform: 'uppercase' }}>Vehicle Number</span>
                  <p style={{ fontSize: '1.05rem', fontWeight: 800, color: '#FFFFFF', fontFamily: 'monospace', margin: '2px 0 0' }}>GJ 08 AS 5432</p>
                </div>
                <div style={{ background: 'rgba(16, 24, 39, 0.6)', padding: '12px', borderRadius: '8px', border: '1px solid var(--dark-border)' }}>
                  <span style={{ fontSize: '0.7rem', color: 'var(--dark-text-muted)', textTransform: 'uppercase' }}>Corridor Class</span>
                  <p style={{ fontSize: '0.95rem', fontWeight: 700, color: '#FFFFFF', margin: '2px 0 0' }}>Heavy 3+ Axle</p>
                </div>
              </div>

              <div style={{ background: 'rgba(16, 24, 39, 0.5)', padding: '14px', borderRadius: '8px', border: '1px solid var(--dark-border)', fontSize: '0.8rem', color: 'var(--dark-text-secondary)' }}>
                <div style={{ display: 'flex', justifyContent: 'space-between', marginBottom: '6px' }}>
                  <span>Verified National Permit:</span>
                  <strong style={{ color: 'var(--secondary-accent)' }}>MoRTH Rule 87 Valid</strong>
                </div>
                <div style={{ display: 'flex', justifyContent: 'space-between' }}>
                  <span>Statutory Transit Tax:</span>
                  <strong style={{ color: '#FFFFFF' }}>All-India Composite Covered</strong>
                </div>
              </div>
            </div>
          </div>
        </div>
      </section>

      {/* 5. Section 4 – How It Works (4-Step Animated Process) */}
      <section id="how-it-works" style={{ padding: '96px 0', background: 'var(--primary-dark)', borderBottom: '1px solid var(--dark-border)' }}>
        <div style={{ maxWidth: '1280px', margin: '0 auto', padding: '0 32px' }}>
          <div style={{ textAlign: 'center', maxWidth: '640px', margin: '0 auto 64px' }}>
            <span style={{ fontSize: '0.78rem', color: 'var(--primary-accent)', fontWeight: 800, letterSpacing: '0.08em', textTransform: 'uppercase' }}>
              Simple 4-Step Process
            </span>
            <h2 style={{ fontSize: '2.4rem', fontWeight: 800, color: '#FFFFFF', marginTop: '10px' }}>
              From Depot to Destination in 4 Steps
            </h2>
          </div>

          <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(260px, 1fr))', gap: '24px' }}>
            {[
              {
                step: '1',
                title: 'Register Vehicle',
                desc: 'Enter vehicle plate, commercial weight category, and driver credentials.'
              },
              {
                step: '2',
                title: 'Plan Route & Taxes',
                desc: 'Select origin and destination to compute border taxes across intermediate states.'
              },
              {
                step: '3',
                title: 'Manage Documents',
                desc: 'Upload RC, Insurance, National Permit, PUC, and Fitness for RTO admin review.'
              },
              {
                step: '4',
                title: 'Scan B-Pass QR',
                desc: 'Present unique encrypted QR at highway checkposts for automated green-channel transit.'
              }
            ].map((step, idx) => (
              <div key={idx} className="card-dark" style={{ borderTop: '3px solid var(--primary-accent)' }}>
                <span style={{ display: 'inline-flex', width: '36px', height: '36px', borderRadius: '50%', background: 'var(--primary-accent-soft)', color: 'var(--primary-accent)', alignItems: 'center', justifyContent: 'center', fontWeight: 800, fontSize: '1rem', marginBottom: '16px' }}>
                  {step.step}
                </span>
                <h3 style={{ fontSize: '1.2rem', color: '#FFFFFF', marginBottom: '8px' }}>{step.title}</h3>
                <p style={{ color: 'var(--dark-text-secondary)', fontSize: '0.88rem', lineHeight: 1.55 }}>{step.desc}</p>
              </div>
            ))}
          </div>
        </div>
      </section>

      {/* 6. Section 5 – Interactive Interstate Route Demonstration */}
      <section id="route-demo" style={{ padding: '96px 0', background: 'linear-gradient(180deg, #152033 0%, #101827 100%)', borderBottom: '1px solid var(--dark-border)' }}>
        <div style={{ maxWidth: '1280px', margin: '0 auto', padding: '0 32px' }}>
          <div style={{ textAlign: 'center', maxWidth: '680px', margin: '0 auto 56px' }}>
            <span style={{ fontSize: '0.78rem', color: 'var(--secondary-accent)', fontWeight: 800, letterSpacing: '0.08em', textTransform: 'uppercase' }}>
              Interactive Demonstration
            </span>
            <h2 style={{ fontSize: '2.4rem', fontWeight: 800, color: '#FFFFFF', marginTop: '10px' }}>
              Calculate Interstate Transit Tax
            </h2>
            <p style={{ color: 'var(--dark-text-secondary)', marginTop: '8px', fontSize: '1rem' }}>
              Test our real-time state adjacency routing engine and statutory government tax schedules.
            </p>
          </div>

          <div className="card-dark" style={{ maxWidth: '880px', margin: '0 auto', padding: '36px' }}>
            <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(220px, 1fr))', gap: '20px', marginBottom: '28px' }}>
              <div>
                <label style={{ display: 'block', fontSize: '0.825rem', fontWeight: 600, color: 'var(--dark-text-secondary)', marginBottom: '8px' }}>
                  Starting State (Origin)
                </label>
                <select
                  value={startState}
                  onChange={(e) => setStartState(e.target.value)}
                  className="select-field"
                  style={{ background: '#101827', color: '#FFFFFF', borderColor: 'var(--dark-border)' }}
                >
                  {INDIAN_STATES.map((s) => (
                    <option key={s} value={s}>{s}</option>
                  ))}
                </select>
              </div>

              <div>
                <label style={{ display: 'block', fontSize: '0.825rem', fontWeight: 600, color: 'var(--dark-text-secondary)', marginBottom: '8px' }}>
                  Destination State
                </label>
                <select
                  value={destState}
                  onChange={(e) => setDestState(e.target.value)}
                  className="select-field"
                  style={{ background: '#101827', color: '#FFFFFF', borderColor: 'var(--dark-border)' }}
                >
                  {INDIAN_STATES.map((s) => (
                    <option key={s} value={s}>{s}</option>
                  ))}
                </select>
              </div>

              <div>
                <label style={{ display: 'block', fontSize: '0.825rem', fontWeight: 600, color: 'var(--dark-text-secondary)', marginBottom: '8px' }}>
                  Vehicle Category
                </label>
                <select
                  value={vehicleClass}
                  onChange={(e) => setVehicleClass(e.target.value)}
                  className="select-field"
                  style={{ background: '#101827', color: '#FFFFFF', borderColor: 'var(--dark-border)' }}
                >
                  <option value="Heavy Wheeler">Heavy Wheeler</option>
                  <option value="Medium Wheeler">Medium Wheeler</option>
                  <option value="Light Wheeler">Light Commercial Vehicle</option>
                </select>
              </div>
            </div>

            <div style={{ textAlign: 'center', marginBottom: '32px' }}>
              <button
                onClick={handleCalculateDemo}
                disabled={calcLoading || startState === destState}
                className="btn btn-primary btn-lg"
              >
                {calcLoading ? 'Computing Corridor Route...' : 'Calculate Statutory Transit Tax'}
                <Navigation size={18} />
              </button>
            </div>

            {/* Results Preview Card */}
            <div style={{
              background: 'rgba(16, 24, 39, 0.85)',
              border: '1px solid var(--dark-border)',
              borderRadius: 'var(--radius-md)',
              padding: '24px'
            }}>
              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: '16px', marginBottom: '20px', borderBottom: '1px solid var(--dark-border)', paddingBottom: '16px' }}>
                <div>
                  <span style={{ fontSize: '0.72rem', color: 'var(--dark-text-muted)', textTransform: 'uppercase', letterSpacing: '0.05em' }}>Transit Corridor</span>
                  <div style={{ display: 'flex', alignItems: 'center', gap: '8px', flexWrap: 'wrap', marginTop: '6px' }}>
                    {calcResult.route.map((st, idx) => (
                      <React.Fragment key={idx}>
                        <span style={{ fontWeight: 700, color: idx === 0 ? 'var(--primary-accent)' : idx === calcResult.route.length - 1 ? 'var(--secondary-accent)' : '#FFFFFF' }}>
                          {st}
                        </span>
                        {idx < calcResult.route.length - 1 && (
                          <ChevronRight size={16} color="var(--dark-text-muted)" />
                        )}
                      </React.Fragment>
                    ))}
                  </div>
                </div>

                <div style={{ textAlign: 'right' }}>
                  <span style={{ fontSize: '0.72rem', color: 'var(--dark-text-muted)', textTransform: 'uppercase' }}>Statutory Total Tax</span>
                  <div style={{ fontSize: '1.9rem', fontWeight: 900, color: 'var(--primary-accent)', letterSpacing: '-0.02em' }}>
                    ₹{calcResult.totalTax.toLocaleString('en-IN')}
                  </div>
                </div>
              </div>

              {/* State Breakdown */}
              <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(240px, 1fr))', gap: '12px' }}>
                {calcResult.taxBreakdown.map((item, i) => (
                  <div key={i} style={{ background: 'rgba(23, 33, 52, 0.7)', padding: '12px 16px', borderRadius: '8px', border: '1px solid var(--dark-border)' }}>
                    <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
                      <span style={{ fontSize: '0.88rem', fontWeight: 600, color: '#FFFFFF' }}>{item.state} Entry:</span>
                      <strong style={{ color: 'var(--primary-accent)', fontSize: '1rem' }}>₹{item.tax.toLocaleString('en-IN')}</strong>
                    </div>
                    {item.act && (
                      <div style={{ fontSize: '0.72rem', color: 'var(--dark-text-muted)', marginTop: '4px' }}>
                        Statute: {item.act}
                      </div>
                    )}
                  </div>
                ))}
              </div>

              <div style={{ display: 'flex', alignItems: 'center', gap: '8px', marginTop: '18px', fontSize: '0.75rem', color: 'var(--dark-text-muted)' }}>
                <AlertCircle size={14} color="var(--primary-accent)" />
                Interstate checkpost entry rates strictly governed by respective State Motor Vehicle Taxation Acts & Parivahan checkpost schedules. National Permit holders under MoRTH Rule 87 pay annual composite fee with zero single-trip border checkpost tax.
              </div>
            </div>
          </div>
        </div>
      </section>

      {/* 7. Section 6 – Security & Regulatory Architecture */}
      <section id="security" style={{ padding: '96px 0', background: 'var(--primary-dark)', borderBottom: '1px solid var(--dark-border)' }}>
        <div style={{ maxWidth: '1280px', margin: '0 auto', padding: '0 32px' }}>
          <div style={{ textAlign: 'center', maxWidth: '640px', margin: '0 auto 64px' }}>
            <span style={{ fontSize: '0.78rem', color: 'var(--secondary-accent)', fontWeight: 800, letterSpacing: '0.08em', textTransform: 'uppercase' }}>
              Compliance & Security
            </span>
            <h2 style={{ fontSize: '2.4rem', fontWeight: 800, color: '#FFFFFF', marginTop: '10px' }}>
              Multi-Layered Cryptographic Transit Verification
            </h2>
          </div>

          <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(280px, 1fr))', gap: '24px' }}>
            {[
              {
                icon: <Lock size={22} color="var(--primary-accent)" />,
                title: 'Signed Offline Pass Tokens',
                desc: 'Tamper-evident SHA-256 signed payload cached locally for seamless checkpost scanning in remote mountain passes with zero connectivity.'
              },
              {
                icon: <ShieldCheck size={22} color="var(--secondary-accent)" />,
                title: 'Admin Verification Gate',
                desc: 'Strict two-tier document workflow: drivers upload certificates; authorized administrators verify and seal official expiry dates.'
              },
              {
                icon: <UserCheck size={22} color="var(--warm-accent)" />,
                title: 'Biometric Anti-Spoofing',
                desc: 'Driver face cross-checking ensures only registered operators drive designated commercial vehicles, preventing identity fraud.'
              }
            ].map((card, i) => (
              <div key={i} className="card-dark">
                <div style={{ width: '48px', height: '48px', borderRadius: '12px', background: 'rgba(255, 255, 255, 0.05)', display: 'flex', alignItems: 'center', justifyContent: 'center', marginBottom: '16px' }}>
                  {card.icon}
                </div>
                <h3 style={{ fontSize: '1.2rem', color: '#FFFFFF', marginBottom: '8px' }}>{card.title}</h3>
                <p style={{ color: 'var(--dark-text-secondary)', fontSize: '0.88rem', lineHeight: 1.55 }}>{card.desc}</p>
              </div>
            ))}
          </div>
        </div>
      </section>

      {/* 8. Final CTA Section */}
      <section style={{ padding: '80px 0', background: 'linear-gradient(135deg, #1E3A8A 0%, #101827 100%)', borderBottom: '1px solid var(--dark-border)', textAlign: 'center' }}>
        <div style={{ maxWidth: '800px', margin: '0 auto', padding: '0 32px' }}>
          <h2 style={{ fontSize: '2.6rem', fontWeight: 900, color: '#FFFFFF', marginBottom: '16px' }}>
            Ready to Clear Every Border Fast?
          </h2>
          <p style={{ color: '#E0E7FF', fontSize: '1.1rem', marginBottom: '32px', lineHeight: 1.6 }}>
            Join thousands of interstate commercial carriers managing multi-state taxes, compliance certificates, and fast-track checkposts.
          </p>
          <div style={{ display: 'flex', justifyContent: 'center', gap: '16px', flexWrap: 'wrap' }}>
            <button
              onClick={() => navigate('/driver/register')}
              className="btn btn-primary btn-lg"
              style={{ background: '#FFFFFF', color: 'var(--primary-dark)', fontWeight: 800 }}
            >
              Register Commercial Fleet
              <ArrowRight size={18} />
            </button>
            <button
              onClick={() => navigate('/driver/login')}
              className="btn btn-secondary btn-lg"
              style={{ background: 'transparent', color: '#FFFFFF', borderColor: 'rgba(255, 255, 255, 0.3)' }}
            >
              Sign In to Command Center
            </button>
          </div>
        </div>
      </section>

      {/* 9. Professional Footer */}
      <footer style={{ padding: '60px 0 36px', background: '#0B0F19', color: 'var(--dark-text-secondary)' }}>
        <div style={{ maxWidth: '1280px', margin: '0 auto', padding: '0 32px' }}>
          <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(200px, 1fr))', gap: '40px', marginBottom: '48px' }}>
            <div>
              <Logo size={32} withText={true} />
              <p style={{ fontSize: '0.85rem', marginTop: '16px', lineHeight: 1.6, color: 'var(--dark-text-muted)' }}>
                National digital compliance and interstate border pass platform for commercial freight transit across India.
              </p>
            </div>

            <div>
              <h4 style={{ fontSize: '0.85rem', fontWeight: 800, color: '#FFFFFF', textTransform: 'uppercase', letterSpacing: '0.06em', marginBottom: '16px' }}>
                Driver Portal
              </h4>
              <ul style={{ listStyle: 'none', display: 'flex', flexDirection: 'column', gap: '10px', fontSize: '0.88rem' }}>
                <li><Link to="/auth?role=driver" style={{ color: 'var(--dark-text-secondary)' }}>Driver Sign In</Link></li>
                <li><Link to="/auth?role=driver&mode=signup" style={{ color: 'var(--dark-text-secondary)' }}>Vehicle Registration</Link></li>
                <li><Link to="/app/dashboard" style={{ color: 'var(--dark-text-secondary)' }}>Fleet Command Center</Link></li>
                <li><Link to="/app/route" style={{ color: 'var(--dark-text-secondary)' }}>Route Planner</Link></li>
              </ul>
            </div>

            <div>
              <h4 style={{ fontSize: '0.85rem', fontWeight: 800, color: '#FFFFFF', textTransform: 'uppercase', letterSpacing: '0.06em', marginBottom: '16px' }}>
                Admin & Authority
              </h4>
              <ul style={{ listStyle: 'none', display: 'flex', flexDirection: 'column', gap: '10px', fontSize: '0.88rem' }}>
                <li><Link to="/auth?role=admin" style={{ color: 'var(--dark-text-secondary)' }}>Admin Portal Login</Link></li>
                <li><Link to="/app/admin" style={{ color: 'var(--dark-text-secondary)' }}>Authority Dashboard</Link></li>
                <li><Link to="/app/admin/documents" style={{ color: 'var(--dark-text-secondary)' }}>Document Review Queue</Link></li>
                <li><Link to="/app/admin/taxes" style={{ color: 'var(--dark-text-secondary)' }}>State Tax Configuration</Link></li>
              </ul>
            </div>

            <div>
              <h4 style={{ fontSize: '0.85rem', fontWeight: 800, color: '#FFFFFF', textTransform: 'uppercase', letterSpacing: '0.06em', marginBottom: '16px' }}>
                Statutory Reference
              </h4>
              <p style={{ fontSize: '0.8rem', lineHeight: 1.6, color: 'var(--dark-text-muted)' }}>
                MoRTH Central Motor Vehicles Rules (Rule 87 - All India Permits). Official checkpost tariffs conform to State Motor Vehicles Taxation Schedules.
              </p>
            </div>
          </div>

          <div style={{ paddingTop: '28px', borderTop: '1px solid rgba(255, 255, 255, 0.08)', display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: '16px', fontSize: '0.78rem', color: 'var(--dark-text-muted)' }}>
            <span>© {new Date().getFullYear()} BorderPass (B-Pass). All rights reserved.</span>
            <div style={{ display: 'flex', gap: '20px' }}>
              <a href="#">Privacy Policy</a>
              <a href="#">Terms of Carriage</a>
              <a href="#">Parivahan Checkpost Guidelines</a>
            </div>
          </div>
        </div>
      </footer>
    </div>
  );
};

export default Landing;
