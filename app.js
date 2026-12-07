// Lahore Feeder Bus ITMS – frontend (real-road geometry via OSRM; standalone on GitHub Pages; backend optional)
const TIME_SCALE = 60;          // 1 real sec = 60 sim sec
const TICK_MS = 2000;
const WS_URL = 'ws://localhost:3000';
const OSRM = 'https://router.project-osrm.org/route/v1/driving/';
const S = { routes: [], buses: [], alerts: [], map: null, markers: {}, view: 'dashboard', live: false };
const COLORS = ['#38bdf8','#f472b6','#a3e635','#fb923c','#c084fc','#2dd4bf','#facc15','#f87171','#60a5fa','#34d399','#e879f9','#fbbf24','#4ade80','#f97316'];
const DRIVERS = ['M. Aslam','Tariq Mehmood','Shahid Iqbal','Nadeem Khan','Imran Butt','Waqas Ali','Rizwan Ahmed','Asif Javed','Kashif Raza','Bilal Hussain'];
const busSvg = c => `<svg width="22" height="22" viewBox="0 0 24 24"><rect x="3" y="2" width="18" height="18" rx="4" fill="${c}" stroke="#fff" stroke-width="1.5"/><rect x="6" y="5" width="12" height="7" rx="1" fill="#0b1220" opacity=".85"/><circle cx="7.5" cy="16" r="1.6" fill="#fff"/><circle cx="16.5" cy="16" r="1.6" fill="#fff"/><rect x="6" y="20" width="3" height="2.5" rx="1" fill="${c}"/><rect x="15" y="20" width="3" height="2.5" rx="1" fill="${c}"/></svg>`;

async function init() {
  const data = await (await fetch('routes.json')).json();
  S.routes = data.routes.map((r, i) => ({ speed: 18, headway: 5, phase: '-', type: 'Feeder', ...r, color: COLORS[i % COLORS.length] }));
  mode.textContent = 'LOADING ROADS…';
  await loadGeometry();
  S.routes.forEach(r => { if (!r.path) r.path = straightPath(r); r.cum = cumulative(r.path); r.len = r.cum[r.cum.length - 1]; });
  mode.textContent = 'SIMULATION';
  buildMap(); spawnBuses(); renderRoutes(); bindNav(); connectBackend();
  setInterval(tick, TICK_MS); setInterval(() => clock.textContent = new Date().toLocaleString('en-PK'), 1000);
  tick();
}

// ---- Real-road geometry from OSRM (cached in localStorage) ----
async function loadGeometry() {
  let cache = {}; try { cache = JSON.parse(localStorage.getItem('itms_geom_v1') || '{}'); } catch (e) {}
  const todo = S.routes.filter(r => !cache[r.id]); let idx = 0;
  async function worker() {
    while (idx < todo.length) {
      const r = todo[idx++];
      try {
        const u = `${OSRM}${r.from[1]},${r.from[0]};${r.to[1]},${r.to[0]}?overview=full&geometries=geojson`;
        const j = await (await fetch(u)).json();
        if (j.routes && j.routes[0]) cache[r.id] = j.routes[0].geometry.coordinates.filter((_, k) => k % 2 === 0).map(c => [+c[1].toFixed(5), +c[0].toFixed(5)]);
      } catch (e) { /* fallback to straight line */ }
      mode.textContent = `LOADING ROADS… ${idx}/${todo.length}`;
    }
  }
  await Promise.all([0, 1, 2, 3].map(worker));
  try { localStorage.setItem('itms_geom_v1', JSON.stringify(cache)); } catch (e) {}
  S.routes.forEach(r => { if (cache[r.id] && cache[r.id].length > 1) r.path = cache[r.id]; });
}
function straightPath(r) { return [r.from, r.to]; }
function km(a, b) { const dy = (b[0] - a[0]) * 111, dx = (b[1] - a[1]) * 111 * Math.cos(a[0] * Math.PI / 180); return Math.sqrt(dx * dx + dy * dy); }
function cumulative(p) { const c = [0]; for (let i = 1; i < p.length; i++) c.push(c[i - 1] + km(p[i - 1], p[i])); return c; }
// position at fraction t (0..1) along the real path, by distance
function pointAt(r, t) {
  const d = Math.min(Math.max(t, 0), 1) * r.len, c = r.cum, p = r.path;
  let lo = 0, hi = c.length - 1; while (hi - lo > 1) { const m = (lo + hi) >> 1; if (c[m] <= d) lo = m; else hi = m; }
  const seg = c[hi] - c[lo] || 1, lt = (d - c[lo]) / seg;
  return [p[lo][0] + (p[hi][0] - p[lo][0]) * lt, p[lo][1] + (p[hi][1] - p[lo][1]) * lt];
}

function buildMap() {
  S.map = L.map('map', { zoomControl: true }).setView([31.54, 74.32], 11);
  L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png', { attribution: '© OpenStreetMap contributors', className: 'dark-tiles' }).addTo(S.map);
  S.stopLayer = L.layerGroup().addTo(S.map);
  S.routes.forEach(r => {
    L.polyline(r.path, { color: r.color, weight: 3, opacity: .7 }).addTo(S.map).bindTooltip(`${r.id} ${r.name}`);
    r.stops.forEach((s, i) => L.circleMarker(pointAt(r, (i + 1) / (r.stops.length + 1)), { radius: 3, color: r.color, fillColor: '#0b1220', fillOpacity: 1, weight: 2 }).addTo(S.stopLayer).bindTooltip(`${s} (${r.id})`));
  });
  const toggleStops = () => { const z = S.map.getZoom(); if (z >= 13 && !S.map.hasLayer(S.stopLayer)) S.map.addLayer(S.stopLayer); if (z < 13 && S.map.hasLayer(S.stopLayer)) S.map.removeLayer(S.stopLayer); };
  S.map.on('zoomend', toggleStops); toggleStops();
}

function spawnBuses() {
  let n = 1;
  S.routes.forEach(r => {
    for (let i = 0; i < r.buses; i++) {
      const id = `LFB-${String(n++).padStart(4, '0')}`;
      S.buses.push({ id, route: r.id, type: r.bus, driver: DRIVERS[n % DRIVERS.length], t: i / r.buses, dir: i % 2 ? -1 : 1,
        speed: r.speed, status: 'In Service', trips: 0, km: 0 });
    }
  });
}

function tick() {
  if (!S.live) simulate();
  S.buses.forEach(b => {
    const r = S.routes.find(x => x.id === b.route), pos = pointAt(r, b.t);
    if (!S.markers[b.id]) {
      S.markers[b.id] = L.marker(pos, { icon: L.divIcon({ className: '', html: busSvg(r.color), iconSize: [22, 22], iconAnchor: [11, 11] }) }).addTo(S.map);
    }
    S.markers[b.id].setLatLng(pos).bindTooltip(`${b.id} · ${r.id} · ${b.speed} km/h · ${b.status}`);
  });
  renderKPIs(); renderAlerts(); renderLive(); renderFleet();
}

function simulate() {
  const dtH = TICK_MS / 1000 * TIME_SCALE / 3600;
  S.buses.forEach(b => {
    const r = S.routes.find(x => x.id === b.route);
    if (b.status === 'Breakdown') { b.speed = 0; if (Math.random() < .05) b.status = 'In Service'; return; }
    b.speed = Math.max(0, Math.round(r.speed + (Math.random() - .5) * 14));
    const d = b.speed * dtH; b.km += d; b.t += (d / r.len) * b.dir;
    if (b.t >= 1 || b.t <= 0) { b.t = Math.min(1, Math.max(0, b.t)); b.dir *= -1; b.trips++; }
    if (b.speed > r.speed + 10) addAlert('Speeding', b, `${b.speed} km/h (limit ${r.speed + 7})`, 'warn');
    if (Math.random() < .0005) { b.status = 'Breakdown'; addAlert('Breakdown', b, 'Driver reported mechanical fault', 'bad'); }
    if (Math.random() < .0003) addAlert('Off-route', b, 'Deviated >150 m from corridor', 'warn');
  });
  S.routes.forEach(r => {
    const bs = S.buses.filter(b => b.route === r.id).sort((a, b) => a.t - b.t);
    for (let i = 1; i < bs.length; i++) if (bs[i].dir === bs[i-1].dir && bs[i].t - bs[i-1].t < .02 && Math.random() < .05)
      addAlert('Bunching', bs[i], `Too close to ${bs[i-1].id}; hold at next stop`, 'info');
  });
}

function addAlert(type, b, detail, sev) {
  S.alerts.unshift({ time: new Date(), type, bus: b.id, route: b.route, detail, sev });
  if (S.alerts.length > 300) S.alerts.pop();
}

function renderKPIs() {
  const active = S.buses.filter(b => b.status === 'In Service').length;
  const avg = (S.buses.reduce((a, b) => a + b.speed, 0) / S.buses.length).toFixed(1);
  const onTime = Math.max(70, 92 - S.alerts.filter(a => a.type === 'Bunching' && Date.now() - a.time < 60000).length * .2).toFixed(1);
  const km = Math.round(S.buses.reduce((a, b) => a + b.km, 0));
  kpis.innerHTML = [['Buses in service', `${active}/${S.buses.length}`], ['Routes operating', S.routes.length], ['Avg speed', `${avg} km/h`],
    ['On-time %', `${onTime}%`], ['Open alerts (1h)', S.alerts.filter(a => Date.now() - a.time < 3600000).length], ['Km today', km.toLocaleString()]]
    .map(([l, v]) => `<div class="kpi"><div class="l">${l}</div><div class="v">${v}</div></div>`).join('');
}
function renderAlerts() {
  const f = alertFilter.value, rows = S.alerts.filter(a => !f || a.type === f);
  recentAlerts.innerHTML = S.alerts.slice(0, 8).map(a => `<div class="alert ${a.sev}"><b>${a.type}</b> — ${a.bus} (${a.route})<small>${a.detail} · ${a.time.toLocaleTimeString()}</small></div>`).join('') || '<small>No alerts</small>';
  alertsTable.innerHTML = rows.slice(0, 100).map(a => `<tr><td>${a.time.toLocaleTimeString()}</td><td>${a.type}</td><td>${a.bus}</td><td>${a.route}</td><td>${a.detail}</td><td><span class="tag ${a.sev}">${a.sev.toUpperCase()}</span></td></tr>`).join('');
}
function renderRoutes() {
  const f = phaseFilter.value;
  routesTable.innerHTML = S.routes.filter(r => !f || r.phase === f).map(r => `<tr><td><span class="tag" style="background:${r.color}22;color:${r.color}">${r.id}</span></td><td>${r.name}</td><td>${r.phase}</td><td>${r.type}</td><td>${r.bus}</td><td>${r.km}</td><td>${r.rtt}</td><td>${r.headway} min</td><td>${r.buses}</td><td style="color:var(--muted)">${r.stops.join(' → ')}</td></tr>`).join('');
  if (liveRoute.options.length <= 1) liveRoute.innerHTML += S.routes.map(r => `<option>${r.id}</option>`).join('');
}
function renderLive() {
  const f = liveRoute.value;
  liveTable.innerHTML = S.buses.filter(b => !f || b.route === f).slice(0, 60).map(b => `<tr><td>${b.id}</td><td>${b.route}</td><td>${b.speed}</td><td>${tag(b.status)}</td></tr>`).join('');
}
function renderFleet() {
  const q = fleetSearch.value.toLowerCase();
  fleetTable.innerHTML = S.buses.filter(b => !q || `${b.id} ${b.route} ${b.driver}`.toLowerCase().includes(q)).slice(0, 80)
    .map(b => `<tr><td>${b.id}</td><td>${b.type}</td><td>${b.route}</td><td>${b.driver}</td><td>${b.trips}</td><td>${b.km.toFixed(1)}</td><td>${tag(b.status)}</td></tr>`).join('');
}
const tag = s => `<span class="tag ${s === 'In Service' ? 'ok' : s === 'Breakdown' ? 'bad' : 'warn'}">${s}</span>`;

function bindNav() {
  document.querySelectorAll('nav button').forEach(btn => btn.onclick = () => {
    document.querySelectorAll('nav button,.view').forEach(e => e.classList.remove('active'));
    btn.classList.add('active'); document.getElementById(btn.dataset.view).classList.add('active');
    const host = btn.dataset.view === 'live' ? mapHost : document.querySelector('#dashboard .card');
    host.appendChild(document.getElementById('map')); setTimeout(() => S.map.invalidateSize(), 50);
  });
  [liveRoute, alertFilter, fleetSearch].forEach(e => e.oninput = tick);
  phaseFilter.oninput = renderRoutes;
}

// Optional backend: receives {buses:[{id,t,dir,speed,status}], alerts:[...]}
function connectBackend() {
  try {
    const ws = new WebSocket(WS_URL);
    ws.onopen = () => { S.live = true; mode.textContent = 'LIVE · backend'; mode.style.color = '#86efac'; };
    ws.onmessage = e => { const d = JSON.parse(e.data); d.buses?.forEach(u => Object.assign(S.buses.find(b => b.id === u.id) || {}, u)); d.alerts?.forEach(a => S.alerts.unshift({ ...a, time: new Date(a.time) })); };
    ws.onclose = ws.onerror = () => { S.live = false; if (mode.textContent.startsWith('LIVE')) mode.textContent = 'SIMULATION'; };
  } catch { S.live = false; }
}
init();
