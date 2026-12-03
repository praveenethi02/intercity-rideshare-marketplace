# SCRUM-280: Performance and load test report

Date: 4 December 2026
Branch: `feature/SCRUM-280-performance-test`

## Summary

- The main read endpoints (trip search, trip details, my bookings, driver earnings) handled
  **50 users at the same time** with **no failed requests**. 99% of answers came back within
  **300 ms**, well inside the 1 second target.
- When 4 passengers tried to book **the last seat at the same moment**, exactly one booking was
  confirmed. The other 3 got `409 NOT_ENOUGH_SEATS`, and the trip ended with 0 seats left. Seats
  were not overbooked.
- **Login is the slowest endpoint.** Checking a password takes about 0.4 s, and the server can
  handle about **2 logins per second**. With 10 logins at the same moment, some took up to 5.4 s,
  which misses the 3 s target. See [Findings](#findings).

## How the test was run

| | |
|---|---|
| Tool | [autocannon](https://github.com/mcollina/autocannon) 9, an HTTP load generator for Node.js |
| Script | `backend/scripts/load-test.js` (`npm run perf` in `backend/`) |
| Duration | 20 seconds per endpoint |
| Users | 50 connections for the reads, 10 and 1 for login |
| Data | `backend/scripts/demo-server.js` fills a fresh database with made-up test data: 4 drivers, 4 passengers, 11 trips (6 completed), bookings |
| Database | PGlite 0.5, PostgreSQL compiled to WebAssembly, running inside the API process |
| Machine | Laptop, Intel Core i3-1005G1 (2 cores, 4 threads, 1.2 GHz), 12 GB RAM, Windows 10, Node.js 24.22 |
| Rate limits | Turned off (`RATE_LIMIT_ENABLED=false`), so the test measures the API and not the limiter |

The script starts the demo server in its own process, so the load generator and the API do not
share one CPU thread. It then calls each endpoint for 20 seconds, one after the other, and
finally runs the overbooking check.

To run it again:

```
cd backend
npm install
npm run perf
npm run perf -- --duration 30 --connections 100
```

## Results

| Endpoint | Users | Requests | Requests/s | p50 | p97.5 | p99 | Max | Failed | Target | Result |
|---|---|---|---|---|---|---|---|---|---|---|
| `GET /health` | 50 | 45,798 | 2,290 | 19 ms | 39 ms | 43 ms | 58 ms | 0 | p99 ≤ 1 s | PASS |
| `GET /trips/search` (Colombo to Kandy) | 50 | 4,703 | 235 | 209 ms | 279 ms | 288 ms | 446 ms | 0 | p99 ≤ 1 s | PASS |
| `GET /trips/:id` | 50 | 6,091 | 305 | 157 ms | 225 ms | 244 ms | 518 ms | 0 | p99 ≤ 1 s | PASS |
| `GET /bookings/mine` | 50 | 4,579 | 229 | 215 ms | 275 ms | 292 ms | 525 ms | 0 | p99 ≤ 1 s | PASS |
| `GET /drivers/me/earnings` | 50 | 5,734 | 287 | 172 ms | 227 ms | 244 ms | 461 ms | 0 | p99 ≤ 1 s | PASS |
| `POST /auth/login` | 10 | 44 | 2 | 3,794 ms | 4,893 ms | 5,394 ms | 5,394 ms | 0 | p99 ≤ 3 s | **FAIL** |
| `POST /auth/login`, one at a time | 1 | 43 | 2 | 413 ms | 932 ms | 2,023 ms | 2,023 ms | 0 | p99 ≤ 3 s | PASS |

p50 is the time within which half of the requests were answered. p97.5 and p99 cover 97.5% and
99% of requests, so they show what the slowest users saw.

### Overbooking check

A trip with 1 seat was published, and 4 passengers sent `POST /bookings` at the same moment.

| Attempts | Confirmed | Refused | Seats left | Result |
|---|---|---|---|---|
| 4 | 1 | 3 × `409 NOT_ENOUGH_SEATS` | 0 | PASS |

The booking service locks the trip and its legs in a transaction before it checks the seats, so
two bookings cannot both take the same seat.

## Findings

1. **Reads are fast enough for the expected load.** At 50 users at once, every read endpoint
   answered 99% of requests in under 300 ms with no errors. A busy day for an intercity service
   in Sri Lanka is far below 230 searches per second.
2. **Login is limited by password hashing.** Passwords are hashed with `bcryptjs`, a pure
   JavaScript library, at 12 rounds. One check takes about 0.4 s of CPU on the main thread, so a
   single server handles about 2 logins per second, and logins that arrive together wait for
   each other. This is expected for bcrypt and keeps stolen password hashes hard to crack, but
   a crowd of logins (for example, after a mobile app update signs everyone out) would be slow.
   Options, from least to most work:
   - Keep 12 rounds. Logins are rare compared to reads, and the app keeps users signed in with
     refresh tokens.
   - Switch to the native `bcrypt` package, which hashes on a worker thread and is several times
     faster. The hashes stay compatible, so no user has to reset their password.
   - Run more than one API process (for example with PM2 cluster mode) to use every CPU core.
3. **No failed or timed-out requests** in any test.

## Limits of this test

- **The database is PGlite, not the production PostgreSQL server.** PGlite runs inside the API
  process on one thread, so the API and the database compete for the same CPU. A separate
  PostgreSQL server would most likely make the reads faster, so these numbers are a cautious
  lower limit. The SQL, indexes, migrations and transactions are the same as in production.
- The test data is small (11 trips). Search times will grow with thousands of trips, so the
  test should be repeated on a database with more data before launch.
- The test ran on a low-power laptop with other programs open, and network time is not
  included because the client and server were on the same machine.
- Each endpoint was tested on its own. Real traffic mixes them.
- Uploads, the admin web and the mobile app were not part of this test.

## Next steps

- Repeat the test against the staging server and its PostgreSQL database, with more trips.
- Decide whether to switch to the native `bcrypt` package (finding 2).
- Keep the rate limits on in production. They protect login and OTP from abuse, and this test
  shows that login cannot absorb a flood of requests anyway.
