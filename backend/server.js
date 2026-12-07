// Node backend: REST + WebSocket feed. Run: cd backend && npm i express ws cors && node server.js
const express = require('express'), http = require('http'), { WebSocketServer } = require('ws'), cors = require('cors'), path = require('path');
const routes = require('../routes.json').routes.map(r => ({ speed: 18, headway: 5, ...r }));
const app = express(); app.use(cors()); app.use(express.json()); app.use(express.static(path.join(__dirname, '..')));
const server = http.createServer(app), wss = new WebSocketServer({ server });

// In-memory state (replace with PostgreSQL via schema.sql)
const buses = []; let n = 1;
routes.forEach(r => { for (let i = 0; i < r.buses; i++) buses.push({ id: `LFB-${String(n++).padStart(4,'0')}`, route: r.id, t: i / r.buses, dir: i % 2 ? -1 : 1, speed: r.speed, status: 'In Service', km: 0, trips: 0 }); });
const alerts = [];
const TIME_SCALE = 60, TICK = 2000;

function tick() {
  const dtH = TICK / 1000 * TIME_SCALE / 3600, fresh = [];
  buses.forEach(b => {
    const r = routes.find(x => x.id === b.route);
    if (b.status === 'Breakdown') { b.speed = 0; if (Math.random() < .05) b.status = 'In Service'; return; }
    b.speed = Math.max(0, Math.round(r.speed + (Math.random() - .5) * 14));
    const d = b.speed * dtH; b.km += d; b.t += (d / r.km) * b.dir;
    if (b.t >= 1 || b.t <= 0) { b.t = Math.min(1, Math.max(0, b.t)); b.dir *= -1; b.trips++; }
    if (b.speed > r.speed + 10) fresh.push(alert('Speeding', b, `${b.speed} km/h (limit ${r.speed + 7})`, 'warn'));
    if (Math.random() < .0005) { b.status = 'Breakdown'; fresh.push(alert('Breakdown', b, 'Mechanical fault', 'bad')); }
  });
  const msg = JSON.stringify({ buses, alerts: fresh });
  wss.clients.forEach(c => c.readyState === 1 && c.send(msg));
}
function alert(type, b, detail, sev) { const a = { time: new Date().toISOString(), type, bus: b.id, route: b.route, detail, sev }; alerts.unshift(a); if (alerts.length > 500) alerts.pop(); return a; }
setInterval(tick, TICK);

// REST API
app.get('/api/routes', (req, res) => res.json(req.query.phase ? routes.filter(r => r.phase === req.query.phase) : routes));
app.get('/api/routes/:id', (req, res) => res.json(routes.find(r => r.id === req.params.id) || {}));
app.get('/api/buses', (req, res) => res.json(req.query.route ? buses.filter(b => b.route === req.query.route) : buses));
app.get('/api/buses/:id', (req, res) => res.json(buses.find(b => b.id === req.params.id) || {}));
app.get('/api/alerts', (_, res) => res.json(alerts.slice(0, 100)));
app.get('/api/kpis', (_, res) => res.json({
  buses_total: buses.length, buses_in_service: buses.filter(b => b.status === 'In Service').length,
  routes: routes.length, phases: [...new Set(routes.map(r => r.phase))].length,
  avg_speed: +(buses.reduce((a, b) => a + b.speed, 0) / buses.length).toFixed(1),
  km_today: Math.round(buses.reduce((a, b) => a + b.km, 0)), open_alerts: alerts.length }));
// GPS ingest endpoint for real AVL units: POST {bus_id, lat, lon, speed, heading, ts}
app.post('/api/gps', (req, res) => { console.log('GPS', req.body); res.json({ ok: true }); });

server.listen(process.env.PORT || 3000, () => console.log('ITMS backend on http://localhost:3000'));
