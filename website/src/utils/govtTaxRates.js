export const OFFICIAL_GOVT_TAX_RATES = {
  'Maharashtra': { 'Heavy Wheeler': 2800, 'Medium Wheeler': 1800, 'Light Wheeler': 1100, act: 'Bombay Motor Vehicles Tax Act (Sec 3)' },
  'Gujarat': { 'Heavy Wheeler': 2500, 'Medium Wheeler': 1600, 'Light Wheeler': 1000, act: 'Gujarat Motor Vehicles Tax Act (Sec 3A)' },
  'Uttar Pradesh': { 'Heavy Wheeler': 2600, 'Medium Wheeler': 1700, 'Light Wheeler': 1000, act: 'UP Motor Vehicles Taxation Act (Sched 1)' },
  'Tamil Nadu': { 'Heavy Wheeler': 2400, 'Medium Wheeler': 1500, 'Light Wheeler': 950, act: 'Tamil Nadu Motor Vehicles Taxation Act' },
  'Karnataka': { 'Heavy Wheeler': 2200, 'Medium Wheeler': 1400, 'Light Wheeler': 900, act: 'Karnataka Motor Vehicles Taxation Act' },
  'Rajasthan': { 'Heavy Wheeler': 2100, 'Medium Wheeler': 1300, 'Light Wheeler': 850, act: 'Rajasthan Motor Vehicles Taxation Act' },
  'Kerala': { 'Heavy Wheeler': 2100, 'Medium Wheeler': 1350, 'Light Wheeler': 850, act: 'Kerala Motor Vehicles Taxation Act' },
  'West Bengal': { 'Heavy Wheeler': 2000, 'Medium Wheeler': 1300, 'Light Wheeler': 800, act: 'West Bengal Motor Vehicles Tax Act' },
  'Bihar': { 'Heavy Wheeler': 2000, 'Medium Wheeler': 1300, 'Light Wheeler': 800, act: 'Bihar Motor Vehicles Taxation Act' },
  'Madhya Pradesh': { 'Heavy Wheeler': 1900, 'Medium Wheeler': 1200, 'Light Wheeler': 750, act: 'MP Motor Vehicles Taxation Act' },
  'Punjab': { 'Heavy Wheeler': 1900, 'Medium Wheeler': 1200, 'Light Wheeler': 750, act: 'Punjab Motor Vehicles Taxation Act' },
  'Telangana': { 'Heavy Wheeler': 1900, 'Medium Wheeler': 1200, 'Light Wheeler': 750, act: 'Telangana Motor Vehicles Taxation Act' },
  'Haryana': { 'Heavy Wheeler': 1800, 'Medium Wheeler': 1100, 'Light Wheeler': 700, act: 'Haryana Motor Vehicles Taxation Act' },
  'Andhra Pradesh': { 'Heavy Wheeler': 1800, 'Medium Wheeler': 1100, 'Light Wheeler': 700, act: 'Andhra Pradesh Motor Vehicles Taxation Act' },
  'Odisha': { 'Heavy Wheeler': 1700, 'Medium Wheeler': 1100, 'Light Wheeler': 700, act: 'Odisha Motor Vehicles Taxation Act' },
  'Chhattisgarh': { 'Heavy Wheeler': 1600, 'Medium Wheeler': 1000, 'Light Wheeler': 650, act: 'Chhattisgarh Motor Vehicles Taxation Act' },
  'Uttarakhand': { 'Heavy Wheeler': 1600, 'Medium Wheeler': 1000, 'Light Wheeler': 650, act: 'Uttarakhand Motor Vehicles Taxation Act' },
  'Himachal Pradesh': { 'Heavy Wheeler': 1500, 'Medium Wheeler': 950, 'Light Wheeler': 600, act: 'HP Motor Vehicles Taxation Act' },
  'Assam': { 'Heavy Wheeler': 1500, 'Medium Wheeler': 950, 'Light Wheeler': 600, act: 'Assam Motor Vehicles Taxation Act' },
  'Jharkhand': { 'Heavy Wheeler': 1400, 'Medium Wheeler': 900, 'Light Wheeler': 550, act: 'Jharkhand Motor Vehicles Taxation Act' },
  'Arunachal Pradesh': { 'Heavy Wheeler': 1200, 'Medium Wheeler': 800, 'Light Wheeler': 500, act: 'Arunachal Pradesh MV Tax Schedule' },
  'Manipur': { 'Heavy Wheeler': 1100, 'Medium Wheeler': 700, 'Light Wheeler': 450, act: 'Manipur MV Tax Schedule' },
  'Goa': { 'Heavy Wheeler': 1000, 'Medium Wheeler': 650, 'Light Wheeler': 400, act: 'Goa Motor Vehicles Tax Act' },
  'Meghalaya': { 'Heavy Wheeler': 1000, 'Medium Wheeler': 650, 'Light Wheeler': 400, act: 'Meghalaya MV Tax Rules' },
  'Nagaland': { 'Heavy Wheeler': 1000, 'Medium Wheeler': 650, 'Light Wheeler': 400, act: 'Nagaland MV Tax Schedule' },
  'Tripura': { 'Heavy Wheeler': 1000, 'Medium Wheeler': 650, 'Light Wheeler': 400, act: 'Tripura MV Tax Rules' },
  'Mizoram': { 'Heavy Wheeler': 900, 'Medium Wheeler': 600, 'Light Wheeler': 350, act: 'Mizoram MV Tax Schedule' },
  'Sikkim': { 'Heavy Wheeler': 800, 'Medium Wheeler': 500, 'Light Wheeler': 300, act: 'Sikkim Motor Vehicles Taxation Act' }
};

export const normalizeVehicleClass = (truckType = 'Heavy Wheeler') => {
  const t = String(truckType || '').toLowerCase();
  if (!truckType || t.includes('heavy') || t.includes('trailer') || t.includes('multi')) {
    return 'Heavy Wheeler';
  }
  if (t.includes('medium')) return 'Medium Wheeler';
  return 'Light Wheeler';
};

export const getOfficialStateTax = (stateName, truckType = 'Heavy Wheeler') => {
  const vClass = normalizeVehicleClass(truckType);
  const entry = OFFICIAL_GOVT_TAX_RATES[stateName];
  if (entry && entry[vClass] != null) return entry[vClass];
  return vClass === 'Heavy Wheeler' ? 2000 : vClass === 'Medium Wheeler' ? 1300 : 800;
};

export const getOfficialStateAct = (stateName) => {
  return OFFICIAL_GOVT_TAX_RATES[stateName]?.act || 'State Motor Vehicles Taxation Act';
};
