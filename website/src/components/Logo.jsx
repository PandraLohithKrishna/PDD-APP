import React from 'react';

const Logo = ({ size = 32, withText = false, subtitle = true, className = "" }) => {
  return (
    <div className={`flex items-center gap-3 ${className}`} style={{ display: 'inline-flex', alignItems: 'center', gap: '12px' }}>
      <svg
        width={size}
        height={size}
        viewBox="0 0 40 40"
        fill="none"
        xmlns="http://www.w3.org/2000/svg"
        style={{ filter: 'drop-shadow(0 0 12px rgba(59, 130, 246, 0.4))', flexShrink: 0 }}
      >
        <defs>
          <linearGradient id="bpassGrad" x1="0%" y1="0%" x2="100%" y2="100%">
            <stop offset="0%" stopColor="#3B82F6" />
            <stop offset="100%" stopColor="#22D3EE" />
          </linearGradient>
        </defs>

        {/* Shield Frame */}
        <path
          d="M20 3L6 8V18C6 27.5 12 34.5 20 37C28 34.5 34 27.5 34 18V8L20 3Z"
          fill="#111D32"
          stroke="url(#bpassGrad)"
          strokeWidth="2.2"
        />

        {/* Dynamic Route / Transit Lines */}
        <path
          d="M12 20L18 26L28 14"
          stroke="url(#bpassGrad)"
          strokeWidth="2.5"
          strokeLinecap="round"
          strokeLinejoin="round"
        />

        {/* Truck Silhouette inside Badge */}
        <rect x="15" y="10" width="10" height="6" rx="1.5" stroke="#22D3EE" strokeWidth="1.2" strokeOpacity="0.8" />
        <circle cx="17.5" cy="17.5" r="1.5" fill="#3B82F6" />
        <circle cx="22.5" cy="17.5" r="1.5" fill="#3B82F6" />
      </svg>

      {withText && (
        <div style={{ display: 'flex', flexDirection: 'column' }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: '6px' }}>
            <span style={{
              fontWeight: 900,
              fontSize: `${Math.max(16, size * 0.65)}px`,
              letterSpacing: '-0.03em',
              background: 'linear-gradient(135deg, #FFFFFF 30%, #93C5FD 100%)',
              WebkitBackgroundClip: 'text',
              WebkitTextFillColor: 'transparent',
              textTransform: 'uppercase'
            }}>
              B-Pass
            </span>
            <span style={{
              fontSize: '0.65rem',
              fontWeight: 700,
              color: '#22D3EE',
              background: 'rgba(34, 211, 238, 0.12)',
              border: '1px solid rgba(34, 211, 238, 0.3)',
              padding: '1px 6px',
              borderRadius: '4px',
              letterSpacing: '0.05em'
            }}>
              TRANSIT
            </span>
          </div>
          {subtitle && (
            <span style={{ fontSize: '0.7rem', color: '#94A3B8', fontWeight: 500, letterSpacing: '0.02em', marginTop: '-2px' }}>
              Every Border. One Pass.
            </span>
          )}
        </div>
      )}
    </div>
  );
};

export default Logo;
