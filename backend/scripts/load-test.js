/**
 * SCRUM-280 load test. Starts scripts/demo-server.js (in-process PostgreSQL with test data) in
 * its own process, runs autocannon against the busiest API endpoints, then checks that seats
 * cannot be overbooked when passengers book at the same moment.
 *
 *   npm run perf
 *   npm run perf -- --duration 30 --connections 100
 *
 * Runs locally only. It is not part of CI, because the numbers depend on the machine.
 * Results are described in docs/performance/SCRUM-280-report.md.
 */
const { spawn } = require('node:child_process');
const path = require('node:path');
const autocannon = require('autocannon');

const args = process.argv.slice(2);
const option = (name, fallback) => {
  const index = args.indexOf(name);
  return index === -1 ? fallback : Number(args[index + 1]);
};
const DURATION = option('--duration', 20);
const CONNECTIONS = option('--connections', 50);
const LOGIN_CONNECTIONS = option('--login-connections', 10);
const PORT = option('--port', 4100);
const BASE = `http://localhost:${PORT}`;

// Targets for this project: no failed requests, and 99% of reads answered within one second.
// Login hashes the password with bcrypt (12 rounds), so it gets a looser target.
const READ_P99_TARGET_MS = 1000;
const LOGIN_P99_TARGET_MS = 3000;

function startDemoServer() {
  const child = spawn(process.execPath, [path.join(__dirname, 'demo-server.js'), '--port', String(PORT), '--json'], {
    stdio: ['ignore', 'pipe', 'inherit'],
  });
  return new Promise((resolve, reject) => {
    let buffer = '';
    child.stdout.on('data', (chunk) => {
      buffer += chunk;
      const line = buffer.split('\n').find((l) => l.startsWith('DEMO_READY '));
      if (line) resolve({ child, data: JSON.parse(line.slice('DEMO_READY '.length)) });
    });
    child.once('exit', (code) => reject(new Error(`Demo server stopped with code ${code}`)));
  });
}

function run(title, options) {
  return new Promise((resolve, reject) => {
    const instance = autocannon(
      { url: BASE, duration: DURATION, connections: CONNECTIONS, ...options },
      (error, result) => (error ? reject(error) : resolve({ title, result })),
    );
    autocannon.track(instance, { renderProgressBar: false, renderResultsTable: false });
  });
}

async function api(method, url, token, body) {
  const res = await fetch(`${BASE}/api/v1${url}`, {
    method,
    headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  return { status: res.status, body: await res.json() };
}

/** Four passengers try to book the last seat of a trip at the same moment. Only one may get it. */
async function overbookingCheck(data) {
  const driver = data.drivers.nadeesha;
  const created = await api('POST', '/trips', driver.token, {
    vehicleId: driver.vehicleId,
    pricingMode: 'FIXED',
    departureAt: new Date(Date.now() + 3 * 24 * 3600 * 1000).toISOString(),
    seatsOffered: 1,
    basePriceCents: 150000,
    stops: [data.search.from, data.search.to],
  });
  const tripId = created.body.data.trip.id;
  await api('POST', `/trips/${tripId}/publish`, driver.token, {});

  const attempts = await Promise.all(
    Object.values(data.passengers).map((p) =>
      api('POST', '/bookings', p.token, { tripId, fromStop: 0, toStop: 1, seats: 1 }),
    ),
  );
  const trip = await api('GET', `/trips/${tripId}`, driver.token);
  return {
    attempts: attempts.length,
    confirmed: attempts.filter((a) => a.status === 201).length,
    refused: attempts.filter((a) => a.status === 409).map((a) => a.body.meta?.code ?? a.status),
    seatsAvailable: trip.body.data.trip.seatsAvailable,
  };
}

const ms = (value) => `${Math.round(value)} ms`;

async function main() {
  console.log('Starting the demo server and seeding test data...');
  const { child, data } = await startDemoServer();
  try {
    const passenger = { authorization: `Bearer ${data.passengers.dilani.token}` };
    const driver = { authorization: `Bearer ${data.drivers.kasun.token}` };
    const { from, to, date } = data.search;
    const search =
      `/api/v1/trips/search?fromLat=${from.lat}&fromLng=${from.lng}` +
      `&toLat=${to.lat}&toLng=${to.lng}&date=${date}`;

    const scenarios = [
      { title: 'GET /health', path: '/health' },
      { title: 'GET /trips/search', path: search, headers: passenger },
      { title: 'GET /trips/:id', path: `/api/v1/trips/${data.trips.kandyMorning.id}`, headers: passenger },
      { title: 'GET /bookings/mine', path: '/api/v1/bookings/mine', headers: passenger },
      { title: 'GET /drivers/me/earnings', path: '/api/v1/drivers/me/earnings', headers: driver },
      {
        title: 'POST /auth/login',
        path: '/api/v1/auth/login',
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ phone: data.passengers.amal.phone, password: data.passengers.amal.password }),
        connections: LOGIN_CONNECTIONS,
        login: true,
      },
    ];
    // The same login one request at a time, to show the cost of a single password check.
    scenarios.push({ ...scenarios.at(-1), title: 'POST /auth/login (one at a time)', connections: 1 });

    const rows = [];
    for (const s of scenarios) {
      console.log(`Running ${s.title} for ${DURATION}s...`);
      const { result } = await run(s.title, {
        url: `${BASE}${s.path}`,
        method: s.method || 'GET',
        headers: s.headers,
        body: s.body,
        connections: s.connections || CONNECTIONS,
      });
      const target = s.login ? LOGIN_P99_TARGET_MS : READ_P99_TARGET_MS;
      const failed = result.errors + result.timeouts + result.non2xx;
      rows.push({
        endpoint: s.title,
        connections: s.connections || CONNECTIONS,
        requests: result.requests.total,
        rps: Math.round(result.requests.average),
        p50: result.latency.p50,
        p97_5: result.latency.p97_5,
        p99: result.latency.p99,
        max: result.latency.max,
        failed,
        pass: failed === 0 && result.latency.p99 <= target,
      });
    }

    console.log('\nOverbooking check: 4 passengers book the last seat at once...');
    const overbooking = await overbookingCheck(data);
    const overbookingPass = overbooking.confirmed === 1 && overbooking.seatsAvailable === 0;

    console.log(`\nDuration ${DURATION}s per endpoint, Node ${process.version}\n`);
    console.log('| Endpoint | Connections | Requests | Req/s | p50 | p97.5 | p99 | Max | Failed | Result |');
    console.log('|---|---|---|---|---|---|---|---|---|---|');
    for (const r of rows) {
      console.log(
        `| ${r.endpoint} | ${r.connections} | ${r.requests} | ${r.rps} | ${ms(r.p50)} | ${ms(r.p97_5)} | ` +
          `${ms(r.p99)} | ${ms(r.max)} | ${r.failed} | ${r.pass ? 'PASS' : 'FAIL'} |`,
      );
    }
    console.log(
      `\nOverbooking: ${overbooking.confirmed} of ${overbooking.attempts} confirmed, ` +
        `refused ${JSON.stringify(overbooking.refused)}, seats left ${overbooking.seatsAvailable}: ` +
        `${overbookingPass ? 'PASS' : 'FAIL'}`,
    );

    if (!rows.every((r) => r.pass) || !overbookingPass) process.exitCode = 1;
  } finally {
    child.removeAllListeners('exit');
    child.kill();
  }
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
