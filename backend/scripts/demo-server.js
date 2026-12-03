/**
 * Starts the API on an in-process PostgreSQL (PGlite) filled with made-up test data, for UI
 * screenshots and load tests. Nothing is written to the real database, and the data is gone
 * when the process stops.
 *
 *   npm run demo                  # port 4000, for the admin web (3000) and mobile web (3001)
 *   node scripts/demo-server.js --port 4100 --json
 *
 * --json prints one line, DEMO_READY {...}, with the seeded ids and tokens, for scripts.
 */
const os = require('node:os');
const path = require('node:path');

const args = process.argv.slice(2);
const option = (name) => {
  const index = args.indexOf(name);
  return index === -1 ? undefined : args[index + 1];
};
const port = Number(option('--port') || 4000);
const json = args.includes('--json');

// Set before any application module reads the environment. These values only exist for this
// throwaway server, and dotenv does not override variables that are already set.
Object.assign(process.env, {
  NODE_ENV: 'development',
  PORT: String(port),
  DATABASE_URL: 'pglite://in-memory',
  PUBLIC_BASE_URL: `http://localhost:${port}`,
  CORS_ORIGINS: 'http://localhost:3000,http://localhost:3001',
  UPLOAD_DIR: path.join(os.tmpdir(), `rideshare-demo-uploads-${port}`),
  JWT_ACCESS_SECRET: 'demo-only-jwt-secret-0123456789abcdef',
  OTP_HMAC_SECRET: 'demo-only-otp-secret-0123456789abcdef',
  BCRYPT_ROUNDS: '12',
  RATE_LIMIT_ENABLED: 'false',
  SMS_PROVIDER: 'console',
});

const { startTestDb } = require('../tests/helpers/test-db');
const createApp = require('../src/app');
const { seed } = require('./lib/demo-seed');

async function main() {
  await startTestDb();
  const server = createApp().listen(port);
  await new Promise((resolve) => server.once('listening', resolve));

  const log = json ? () => {} : (message) => console.log(message);
  const data = await seed(`http://localhost:${port}`, { log });

  if (json) {
    console.log(`DEMO_READY ${JSON.stringify(data)}`);
  } else {
    console.log(`\nDemo API ready on http://localhost:${port} (test data only)`);
    console.log(`  Admin web:  ${data.admin.phone} / ${data.admin.password}`);
    console.log(`  Driver:     ${data.drivers.kasun.phone} / ${data.drivers.kasun.password}`);
    console.log(`  Passenger:  ${data.passengers.dilani.phone} / ${data.passengers.dilani.password}`);
  }

  const stop = () => server.close(() => process.exit(0));
  process.on('SIGINT', stop);
  process.on('SIGTERM', stop);
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
