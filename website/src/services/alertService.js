// Pure HTML5 implementation without Capacitor
// Common National Highway Border Crossing Coordinates (Major Corridors)
const COMMON_BORDERS = [
  { from: 'Maharashtra', to: 'Gujarat', name: 'Talasari Checkpost (NH-48)', lat: 20.125, lng: 72.914 },
  { from: 'Gujarat', to: 'Rajasthan', name: 'Ratanpur Border (NH-48)', lat: 23.842, lng: 73.498 },
  { from: 'Delhi', to: 'Haryana', name: 'Gurugram Border (NH-48)', lat: 28.508, lng: 77.086 },
  { from: 'Karnataka', to: 'Tamil Nadu', name: 'Attibele/Hosur (NH-44)', lat: 12.782, lng: 77.776 },
  { from: 'Tamil Nadu', to: 'Kerala', name: 'Walayar Border (NH-544)', lat: 10.845, lng: 76.848 },
  { from: 'Haryana', to: 'Punjab', name: 'Shambhu Border (NH-44)', lat: 30.456, lng: 76.897 },
  { from: 'Uttar Pradesh', to: 'Madhya Pradesh', name: 'Jhansi Border (NH-44)', lat: 25.124, lng: 78.542 },
  { from: 'Maharashtra', to: 'Telangana', name: 'Jhara Border (NH-44)', lat: 18.942, lng: 77.854 },
  { from: 'West Bengal', to: 'Odisha', name: 'Jaleswar Border (NH-16)', lat: 21.815, lng: 87.214 }
];

let watchId = null;
let activeRouteCheckpoints = [];
let notifiedIds = new Set();
const ALERT_DISTANCE_KM = 5;

// Haversine distance
function calculateDistance(lat1, lon1, lat2, lng2) {
  const R = 6371;
  const dLat = (lat2 - lat1) * (Math.PI / 180);
  const dLon = (lng2 - lon1) * (Math.PI / 180);
  const a = Math.sin(dLat/2) * Math.sin(dLat/2) + Math.cos(lat1 * (Math.PI/180)) * Math.cos(lat2 * (Math.PI/180)) * Math.sin(dLon/2) * Math.sin(dLon/2);
  return R * (2 * Math.atan2(Math.sqrt(a), Math.sqrt(1-a)));
}

/**
 * Sets the current monitoring checkpoints based on the user's route
 */
export const setMonitoringRoute = (statesList) => {
  activeRouteCheckpoints = [];
  notifiedIds.clear();

  // Find all border crossing points that match the planned route
  for (let i = 0; i < statesList.length - 1; i++) {
    const from = statesList[i].name;
    const to = statesList[i+1].name;
    const border = COMMON_BORDERS.find(b => b.from === from && b.to === to);
    if (border) activeRouteCheckpoints.push(border);
  }

  console.log(`Monitoring ${activeRouteCheckpoints.length} borders for the current route.`);
};

export const initBorderAlerts = async () => {
  try {
    // Request HTML5 Notification permissions
    if ("Notification" in window) {
      if (Notification.permission !== "granted" && Notification.permission !== "denied") {
        await Notification.requestPermission();
      }
    }

    // Start watching position automatically using HTML5 Geolocation
    if ("geolocation" in navigator) {
      watchId = navigator.geolocation.watchPosition(
        (position) => {
          const { latitude, longitude } = position.coords;

          activeRouteCheckpoints.forEach((border) => {
            const distance = calculateDistance(latitude, longitude, border.lat, border.lng);

            // AUTOMATIC TRIGGER: If within 5km and not already notified
            if (distance <= ALERT_DISTANCE_KM && !notifiedIds.has(border.name)) {
              if (Notification.permission === "granted") {
                new Notification('🚛 Border 5km Away!', {
                  body: `Approaching ${border.name}. Please open B-pass and keep your QR code ready for verification.`,
                });
              } else {
                // Fallback alert for WebViews that don't support native notifications
                alert(`🚨 B-PASS ALERT: You are 5km from ${border.name}. Keep your QR code ready!`);
              }
              
              // Trigger mobile device vibration (if supported)
              if ("vibrate" in navigator) {
                navigator.vibrate([500, 250, 500, 250, 1000]);
              }
              
              notifiedIds.add(border.name);
            }
          });
        },
        (err) => {
          console.error("Geolocation Error:", err);
        },
        {
          enableHighAccuracy: true,
          timeout: 10000
        }
      );
    }
  } catch (e) {
    console.error("Alert System Error:", e);
  }
};
