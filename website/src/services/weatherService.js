// Live location + Open-Meteo temperature lookup for the driver's current position

const VEHICLE_STATE_CENTERS = {
  AP: { city: 'Vijayawada', state: 'Andhra Pradesh', lat: 16.5062, lon: 80.6480 },
  AR: { city: 'Itanagar', state: 'Arunachal Pradesh', lat: 27.0844, lon: 93.6053 },
  AS: { city: 'Guwahati', state: 'Assam', lat: 26.1445, lon: 91.7362 },
  BR: { city: 'Patna', state: 'Bihar', lat: 25.5941, lon: 85.1376 },
  CG: { city: 'Raipur', state: 'Chhattisgarh', lat: 21.2514, lon: 81.6296 },
  DL: { city: 'New Delhi', state: 'Delhi', lat: 28.6139, lon: 77.2090 },
  GA: { city: 'Panaji', state: 'Goa', lat: 15.4909, lon: 73.8278 },
  GJ: { city: 'Ahmedabad', state: 'Gujarat', lat: 23.0225, lon: 72.5714 },
  HP: { city: 'Shimla', state: 'Himachal Pradesh', lat: 31.1048, lon: 77.1734 },
  HR: { city: 'Gurugram', state: 'Haryana', lat: 28.4595, lon: 77.0266 },
  JH: { city: 'Ranchi', state: 'Jharkhand', lat: 23.3441, lon: 85.3096 },
  JK: { city: 'Srinagar', state: 'Jammu & Kashmir', lat: 34.0837, lon: 74.7973 },
  KA: { city: 'Bengaluru', state: 'Karnataka', lat: 12.9716, lon: 77.5946 },
  KL: { city: 'Kochi', state: 'Kerala', lat: 9.9312, lon: 76.2673 },
  MH: { city: 'Mumbai', state: 'Maharashtra', lat: 19.0760, lon: 72.8777 },
  ML: { city: 'Shillong', state: 'Meghalaya', lat: 25.5788, lon: 91.8933 },
  MN: { city: 'Imphal', state: 'Manipur', lat: 24.8170, lon: 93.9368 },
  MP: { city: 'Bhopal', state: 'Madhya Pradesh', lat: 23.2599, lon: 77.4126 },
  MZ: { city: 'Aizawl', state: 'Mizoram', lat: 23.7271, lon: 92.7176 },
  NL: { city: 'Kohima', state: 'Nagaland', lat: 25.6751, lon: 94.1086 },
  OD: { city: 'Bhubaneswar', state: 'Odisha', lat: 20.2961, lon: 85.8245 },
  OR: { city: 'Bhubaneswar', state: 'Odisha', lat: 20.2961, lon: 85.8245 },
  PB: { city: 'Ludhiana', state: 'Punjab', lat: 30.9010, lon: 75.8573 },
  RJ: { city: 'Jaipur', state: 'Rajasthan', lat: 26.9124, lon: 75.7873 },
  SK: { city: 'Gangtok', state: 'Sikkim', lat: 27.3314, lon: 88.6138 },
  TN: { city: 'Chennai', state: 'Tamil Nadu', lat: 13.0827, lon: 80.2707 },
  TR: { city: 'Agartala', state: 'Tripura', lat: 23.8315, lon: 91.2868 },
  TS: { city: 'Hyderabad', state: 'Telangana', lat: 17.3850, lon: 78.4867 },
  UK: { city: 'Dehradun', state: 'Uttarakhand', lat: 30.3165, lon: 78.0322 },
  UP: { city: 'Lucknow', state: 'Uttar Pradesh', lat: 26.8467, lon: 80.9462 },
  WB: { city: 'Kolkata', state: 'West Bengal', lat: 22.5726, lon: 88.3639 }
};

export const describeWeatherCode = (code) => {
  if (code === 0) return { label: 'Clear Sky', kind: 'clear' };
  if (code >= 1 && code <= 3) return { label: 'Partly Cloudy', kind: 'cloudy' };
  if (code === 45 || code === 48) return { label: 'Haze / Fog', kind: 'fog' };
  if (code >= 51 && code <= 67) return { label: 'Rain', kind: 'rain' };
  if (code >= 71 && code <= 77) return { label: 'Snow', kind: 'snow' };
  if (code >= 80 && code <= 82) return { label: 'Showers', kind: 'rain' };
  if (code >= 95) return { label: 'Thunderstorm', kind: 'storm' };
  return { label: 'Clear', kind: 'clear' };
};

const getVehicleFallbackLocation = (vehicleNo) => {
  const prefix = String(vehicleNo || '').trim().toUpperCase().slice(0, 2);
  return VEHICLE_STATE_CENTERS[prefix] || VEHICLE_STATE_CENTERS.TN;
};

const fetchJsonWithTimeout = async (url, timeoutMs = 5000) => {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  try {
    const res = await fetch(url, { signal: controller.signal });
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    return await res.json();
  } finally {
    clearTimeout(timer);
  }
};

const getBrowserPosition = () => {
  return new Promise((resolve, reject) => {
    if (typeof navigator === 'undefined' || !('geolocation' in navigator)) {
      reject(new Error('Geolocation unsupported'));
      return;
    }
    navigator.geolocation.getCurrentPosition(
      (pos) => resolve({ lat: pos.coords.latitude, lon: pos.coords.longitude }),
      (err) => reject(err),
      { enableHighAccuracy: false, timeout: 5000, maximumAge: 300000 }
    );
  });
};

const resolveCurrentCoordinates = async (activeVehicle) => {
  // 1. Prefer live browser GPS coordinates for the driver's exact current location
  try {
    const { lat, lon } = await getBrowserPosition();
    let city = 'Current Location';
    let state = '';
    try {
      const geo = await fetchJsonWithTimeout(
        `https://api.bigdatacloud.net/data/reverse-geocode-client?latitude=${lat}&longitude=${lon}&localityLanguage=en`,
        4000
      );
      city = geo.city || geo.locality || geo.principalSubdivision || 'Current Location';
      state = geo.principalSubdivision || '';
    } catch {
      // Keep coordinates even if reverse-geocoding fails
    }
    return { lat, lon, city, state, source: 'GPS' };
  } catch {
    // Fall through to network IP location if browser GPS is denied/unavailable
  }

  // 2. Fallback to current network IP location
  try {
    const ipGeo = await fetchJsonWithTimeout('https://get.geojs.io/v1/ip/geo.json', 4500);
    if (ipGeo?.latitude && ipGeo?.longitude) {
      return {
        lat: parseFloat(ipGeo.latitude),
        lon: parseFloat(ipGeo.longitude),
        city: ipGeo.city || ipGeo.region || 'Current Area',
        state: ipGeo.region || '',
        source: 'Live Network'
      };
    }
  } catch {
    // Try secondary IP provider
  }

  try {
    const ipApi = await fetchJsonWithTimeout('https://ipapi.co/json/', 4500);
    if (ipApi?.latitude && ipApi?.longitude) {
      return {
        lat: parseFloat(ipApi.latitude),
        lon: parseFloat(ipApi.longitude),
        city: ipApi.city || ipApi.region || 'Current Area',
        state: ipApi.region || '',
        source: 'Live Network'
      };
    }
  } catch {
    // Fall through to registered vehicle home state
  }

  // 3. Final fallback to vehicle's registered RTO state center
  const fallback = getVehicleFallbackLocation(activeVehicle);
  return { ...fallback, source: 'RTO Region' };
};

export const fetchCurrentLocationWeather = async (activeVehicle) => {
  const loc = await resolveCurrentCoordinates(activeVehicle);
  const weather = await fetchJsonWithTimeout(
    `https://api.open-meteo.com/v1/forecast?latitude=${loc.lat}&longitude=${loc.lon}&current=temperature_2m,weather_code,relative_humidity_2m`,
    6000
  );

  const current = weather?.current || {};
  const meta = describeWeatherCode(current.weather_code);

  return {
    temperature: typeof current.temperature_2m === 'number' ? Math.round(current.temperature_2m) : null,
    humidity: current.relative_humidity_2m ?? null,
    condition: meta.label,
    kind: meta.kind,
    city: loc.city,
    state: loc.state,
    source: loc.source
  };
};
