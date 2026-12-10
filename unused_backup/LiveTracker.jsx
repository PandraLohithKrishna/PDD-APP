import React from 'react';
import { MapContainer, TileLayer, Marker, Popup, Polyline } from 'react-leaflet';
import 'leaflet/dist/leaflet.css';
import L from 'leaflet';
import { Truck } from 'lucide-react';

// Fix for default marker icons in React Leaflet
delete L.Icon.Default.prototype._getIconUrl;
L.Icon.Default.mergeOptions({
  iconRetinaUrl: 'https://cdnjs.cloudflare.com/ajax/libs/leaflet/1.7.1/images/marker-icon-2x.png',
  iconUrl: 'https://cdnjs.cloudflare.com/ajax/libs/leaflet/1.7.1/images/marker-icon.png',
  shadowUrl: 'https://cdnjs.cloudflare.com/ajax/libs/leaflet/1.7.1/images/marker-shadow.png',
});

// Custom Truck Icon (simulated using HTML DivIcon)
const truckIcon = new L.DivIcon({
  className: 'custom-div-icon',
  html: `<div style="background-color: #5c5cff; width: 40px; height: 40px; border-radius: 50%; display: flex; align-items: center; justify-content: center; box-shadow: 0 4px 10px rgba(0,0,0,0.3); border: 3px solid white;">
            <svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="white" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="lucide lucide-truck"><path d="M10 17h4V5H2v12h3"/><path d="M20 17h2v-3.34a4 4 0 0 0-1.17-2.83L19 9h-5"/><path d="M14 17h1"/><circle cx="7.5" cy="17.5" r="2.5"/><circle cx="17.5" cy="17.5" r="2.5"/></svg>
         </div>`,
  iconSize: [40, 40],
  iconAnchor: [20, 20]
});

const LiveTracker = ({ activeVehicle }) => {
  // Simulated Route Data (Mumbai to Surat)
  const routePositions = [
    [19.0760, 72.8777], // Mumbai
    [19.2183, 72.9781], // Thane
    [20.1901, 72.8596], // Talasari Checkpost
    [21.1702, 72.8311]  // Surat
  ];

  // The current active position (let's simulate they are at Talasari)
  const currentPosition = routePositions[2];

  return (
    <div style={{ backgroundColor: '#ffffff', borderRadius: '24px', padding: '16px', margin: '20px 0', boxShadow: '0 8px 32px rgba(0,0,0,0.06)' }}>
      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '16px' }}>
        <h2 style={{ fontSize: '1.2rem', fontWeight: '700', color: '#1e293b', display: 'flex', alignItems: 'center', gap: '8px' }}>
          <Truck size={20} style={{ color: '#10b981' }} /> Live Telemetry
        </h2>
        <span style={{ fontSize: '0.8rem', fontWeight: 'bold', color: '#10b981', backgroundColor: 'rgba(16, 185, 129, 0.1)', padding: '4px 12px', borderRadius: '100px', display: 'flex', alignItems: 'center', gap: '6px' }}>
          <div style={{ width: '8px', height: '8px', backgroundColor: '#10b981', borderRadius: '50%', animation: 'pulse 1.5s infinite' }}></div>
          Active Tracking
        </span>
      </div>
      
      <div style={{ height: '300px', width: '100%', borderRadius: '16px', overflow: 'hidden', border: '1px solid #e2e8f0' }}>
        <MapContainer center={currentPosition} zoom={7} style={{ height: '100%', width: '100%' }} zoomControl={false}>
          <TileLayer
            url="https://{s}.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}{r}.png"
            attribution='&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors &copy; <a href="https://carto.com/attributions">CARTO</a>'
          />
          
          <Polyline positions={routePositions} color="#5c5cff" weight={4} dashArray="8, 8" />
          
          <Marker position={routePositions[0]}>
            <Popup>Origin: Mumbai</Popup>
          </Marker>

          <Marker position={routePositions[3]}>
            <Popup>Destination: Surat</Popup>
          </Marker>

          <Marker position={currentPosition} icon={truckIcon}>
            <Popup>
              <strong>{activeVehicle}</strong><br/>
              Current Location: MH/GJ Border<br/>
              Speed: 65 km/h
            </Popup>
          </Marker>
        </MapContainer>
      </div>
      <style>{`
        @keyframes pulse {
          0% { transform: scale(0.95); box-shadow: 0 0 0 0 rgba(16, 185, 129, 0.7); }
          70% { transform: scale(1); box-shadow: 0 0 0 6px rgba(16, 185, 129, 0); }
          100% { transform: scale(0.95); box-shadow: 0 0 0 0 rgba(16, 185, 129, 0); }
        }
      `}</style>
    </div>
  );
};

export default LiveTracker;
