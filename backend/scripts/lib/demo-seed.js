/**
 * Fills an empty database with made-up test data through the real API: an admin, drivers with
 * documents and vehicles, published and completed trips, passengers and bookings. Used by
 * scripts/demo-server.js for UI screenshots and by scripts/load-test.js.
 *
 * Every name, phone number, NIC, licence and plate here is invented. The phone numbers use the
 * 0700 00x xxx range so they are easy to spot as test data.
 */
const zlib = require('node:zlib');
const db = require('../../src/db');
const seedAdmin = require('../../src/db/seed-admin');
const sms = require('../../src/services/sms');

const PASSWORD = 'Demo1234';

const ADMIN = { name: 'Demo Admin', phone: '0700000001', password: 'DemoAdmin1' };

const DRIVERS = [
  { key: 'kasun', firstName: 'Kasun', lastName: 'Perera', phone: '0700000101', nic: '199012345678' },
  { key: 'nadeesha', firstName: 'Nadeesha', lastName: 'Fernando', phone: '0700000102', nic: '199234567890' },
  { key: 'ruwan', firstName: 'Ruwan', lastName: 'Silva', phone: '0700000103', nic: '198845678901' },
  { key: 'tharindu', firstName: 'Tharindu', lastName: 'Jayasinghe', phone: '0700000104', nic: '199156789012' },
];

const PASSENGERS = [
  { key: 'dilani', firstName: 'Dilani', lastName: 'Wickramasinghe', phone: '0700000201' },
  { key: 'amal', firstName: 'Amal', lastName: 'Gunawardena', phone: '0700000202' },
  { key: 'sachini', firstName: 'Sachini', lastName: 'Rathnayake', phone: '0700000203' },
  { key: 'isuru', firstName: 'Isuru', lastName: 'Bandara', phone: '0700000204' },
];

const VEHICLES = {
  kasun: { vehicleType: 'CAR', make: 'Toyota', model: 'Axio', year: 2017, color: 'White', plateNumber: 'WP CAB-4521', totalSeats: 5 },
  nadeesha: { vehicleType: 'VAN', make: 'Toyota', model: 'KDH', year: 2015, color: 'Silver', plateNumber: 'WP PH-7310', totalSeats: 10 },
  ruwan: { vehicleType: 'CAR', make: 'Suzuki', model: 'Wagon R', year: 2019, color: 'Blue', plateNumber: 'SP CAD-1188', totalSeats: 4 },
  tharindu: { vehicleType: 'CAR', make: 'Honda', model: 'Vezel', year: 2018, color: 'Black', plateNumber: 'CP CAE-2290', totalSeats: 5 },
};

const PLACES = {
  colombo: { name: 'Colombo Fort', lat: 6.9344, lng: 79.8428 },
  kadawatha: { name: 'Kadawatha', lat: 7.001, lng: 79.953 },
  kegalle: { name: 'Kegalle', lat: 7.2513, lng: 80.3464 },
  kandy: { name: 'Kandy', lat: 7.2906, lng: 80.6337 },
  panadura: { name: 'Panadura', lat: 6.7132, lng: 79.9026 },
  kalutara: { name: 'Kalutara', lat: 6.5854, lng: 79.9607 },
  galle: { name: 'Galle', lat: 6.0329, lng: 80.2168 },
  kurunegala: { name: 'Kurunegala', lat: 7.4863, lng: 80.3623 },
};

const ROUTES = {
  colomboKandy: ['colombo', 'kadawatha', 'kegalle', 'kandy'].map((k) => PLACES[k]),
  colomboGalle: ['colombo', 'panadura', 'kalutara', 'galle'].map((k) => PLACES[k]),
  kandyColombo: ['kandy', 'kegalle', 'kadawatha', 'colombo'].map((k) => PLACES[k]),
  colomboKurunegala: ['colombo', 'kadawatha', 'kurunegala'].map((k) => PLACES[k]),
};

const DRIVER_DOCUMENTS = ['LICENCE_FRONT', 'LICENCE_BACK', 'NIC_FRONT', 'NIC_BACK', 'PROFILE_PHOTO'];
const VEHICLE_DOCUMENTS = ['REGISTRATION_CERT', 'REVENUE_LICENSE', 'INSURANCE', 'PHOTO_FRONT'];

/** A plain PNG with soft stripes, standing in for a scanned document or photo. */
function placeholderPng(width, height, [r, g, b]) {
  const rows = [];
  for (let y = 0; y < height; y += 1) {
    const row = Buffer.alloc(1 + width * 3);
    for (let x = 0; x < width; x += 1) {
      const shade = Math.floor((x + y) / 24) % 2 === 0 ? 0 : 18;
      row[1 + x * 3] = Math.max(0, r - shade);
      row[2 + x * 3] = Math.max(0, g - shade);
      row[3 + x * 3] = Math.max(0, b - shade);
    }
    rows.push(row);
  }
  const chunk = (type, data) => {
    const length = Buffer.alloc(4);
    length.writeUInt32BE(data.length);
    const body = Buffer.concat([Buffer.from(type, 'ascii'), data]);
    const crc = Buffer.alloc(4);
    crc.writeUInt32BE(zlib.crc32(body));
    return Buffer.concat([length, body, crc]);
  };
  const header = Buffer.alloc(13);
  header.writeUInt32BE(width, 0);
  header.writeUInt32BE(height, 4);
  header[8] = 8; // bit depth
  header[9] = 2; // RGB
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk('IHDR', header),
    chunk('IDAT', zlib.deflateSync(Buffer.concat(rows))),
    chunk('IEND', Buffer.alloc(0)),
  ]);
}

const DOCUMENT_IMAGE = placeholderPng(480, 300, [206, 220, 236]);
const PHOTO_IMAGE = placeholderPng(300, 300, [214, 206, 236]);

/** Colombo date and time (UTC+5:30) `days` from today, as an ISO timestamp. */
function colomboAt(days, hour, minute = 0) {
  const colomboNow = new Date(Date.now() + 5.5 * 3600 * 1000);
  colomboNow.setUTCDate(colomboNow.getUTCDate() + days);
  const date = colomboNow.toISOString().slice(0, 10);
  const time = `${String(hour).padStart(2, '0')}:${String(minute).padStart(2, '0')}`;
  return new Date(`${date}T${time}:00+05:30`).toISOString();
}

function colomboDate(days) {
  return colomboAt(days, 12).slice(0, 10);
}

async function seed(baseUrl, { log = () => {} } = {}) {
  // The console SMS provider only prints codes, so they are caught here to verify phones.
  const codes = new Map();
  sms.send = async (phone, message) => {
    const code = message.match(/\b\d{6}\b/);
    if (code) codes.set(phone, code[0]);
  };

  async function call(method, path, { token, body, form } = {}) {
    const headers = {};
    if (token) headers.Authorization = `Bearer ${token}`;
    let payload;
    if (form) {
      payload = form;
    } else if (body !== undefined) {
      headers['Content-Type'] = 'application/json';
      payload = JSON.stringify(body);
    }
    const res = await fetch(`${baseUrl}/api/v1${path}`, { method, headers, body: payload });
    const json = await res.json().catch(() => ({}));
    if (!res.ok) {
      throw new Error(`${method} ${path} failed with ${res.status}: ${JSON.stringify(json)}`);
    }
    return json.data;
  }

  const upload = (path, token, field, value, image) => {
    const form = new FormData();
    form.append(field, value);
    form.append('file', new Blob([image], { type: 'image/png' }), 'document.png');
    return call('POST', path, { token, form });
  };

  async function signUp({ firstName, lastName, phone }, role) {
    await call('POST', '/auth/register', { body: { firstName, lastName, phone, password: PASSWORD } });
    const normalized = `+94${phone.slice(1)}`;
    const verified = await call('POST', '/auth/otp/verify', {
      body: { phone, otp: codes.get(normalized) },
    });
    let { user } = verified;
    const token = verified.tokens.accessToken;
    if (role !== 'PASSENGER') {
      ({ user } = await call('PUT', '/users/me/role', { token, body: { role } }));
    }
    return { user, token, phone, password: PASSWORD };
  }

  log('Creating the admin');
  await seedAdmin({ ADMIN_NAME: ADMIN.name, ADMIN_PHONE: ADMIN.phone, ADMIN_PASSWORD: ADMIN.password });
  const admin = await call('POST', '/auth/login', {
    body: { phone: ADMIN.phone, password: ADMIN.password },
  });
  const adminToken = admin.tokens.accessToken;

  log('Creating drivers, documents and vehicles');
  const drivers = {};
  for (const [index, d] of DRIVERS.entries()) {
    const account = await signUp(d, 'DRIVER');
    const { token } = account;
    await call('POST', '/drivers', {
      token,
      body: {
        licenceNumber: `B${d.nic.slice(-7)}`,
        licenceExpiry: `${2028 + index}-06-30`,
        nic: d.nic,
        dateOfBirth: `19${d.nic.slice(2, 4)}-0${index + 2}-14`,
        address: `${12 + index * 7}, Temple Road, ${['Maharagama', 'Negombo', 'Matara', 'Kurunegala'][index]}`,
        emergencyContactName: 'Test Contact',
        emergencyContactPhone: `07000003${String(index + 1).padStart(2, '0')}`,
      },
    });
    for (const type of DRIVER_DOCUMENTS) {
      const image = type === 'PROFILE_PHOTO' ? PHOTO_IMAGE : DOCUMENT_IMAGE;
      await upload('/drivers/me/documents', token, 'type', type, image);
    }
    const vehicle = await call('POST', '/vehicles', { token, body: VEHICLES[d.key] });
    for (const docType of VEHICLE_DOCUMENTS) {
      const image = docType === 'PHOTO_FRONT' ? PHOTO_IMAGE : DOCUMENT_IMAGE;
      await upload(`/vehicles/${vehicle.id}/documents`, token, 'docType', docType, image);
    }
    await call('POST', `/vehicles/${vehicle.id}/verification/submit`, { token });
    drivers[d.key] = { ...account, vehicleId: vehicle.id };
  }

  // Ruwan stays in the queue so the admin pages show a pending review. The others are approved.
  for (const key of ['kasun', 'nadeesha', 'tharindu']) {
    const { verification } = await call('GET', '/drivers/me/verification', { token: drivers[key].token });
    await call('PATCH', `/admin/verifications/${verification.id}`, {
      token: adminToken,
      body: { decision: 'APPROVED' },
    });
    await call('PATCH', `/admin/vehicles/${drivers[key].vehicleId}/verification`, {
      token: adminToken,
      body: { decision: 'APPROVE' },
    });
  }

  log('Creating passengers');
  const passengers = {};
  for (const p of PASSENGERS) passengers[p.key] = await signUp(p, 'PASSENGER');

  async function publishTrip(driver, route, departureAt, { seats = 3, priceCents = 250000, notes } = {}) {
    const { trip } = await call('POST', '/trips', {
      token: driver.token,
      body: {
        vehicleId: driver.vehicleId,
        pricingMode: 'FIXED',
        departureAt,
        seatsOffered: seats,
        basePriceCents: priceCents,
        stops: route,
        ...(notes ? { notes } : {}),
      },
    });
    const published = await call('POST', `/trips/${trip.id}/publish`, { token: driver.token });
    return published.trip;
  }

  const book = (passenger, trip, { fromStop = 0, toStop = trip.stops.length - 1, seats = 1 } = {}) =>
    call('POST', '/bookings', {
      token: passenger.token,
      body: { tripId: trip.id, fromStop, toStop, seats },
    }).then((data) => data.booking);

  log('Creating completed trips');
  // Trips are created in the future (the API refuses past departures) and then moved back in
  // time and marked COMPLETED, so the driver earnings chart has several months of data.
  const history = [
    [5, 2, ROUTES.colomboKandy, 250000],
    [4, 3, ROUTES.colomboGalle, 200000],
    [3, 2, ROUTES.kandyColombo, 250000],
    [2, 4, ROUTES.colomboKandy, 260000],
    [1, 3, ROUTES.colomboKurunegala, 180000],
    [0, 2, ROUTES.colomboGalle, 210000],
  ];
  const passengerList = Object.values(passengers);
  for (const [monthsAgo, bookings, route, priceCents] of history) {
    const trip = await publishTrip(drivers.kasun, route, colomboAt(2, 6), { seats: 4, priceCents });
    for (let i = 0; i < bookings; i += 1) await book(passengerList[i], trip);
    const daysBack = monthsAgo * 30 + 3;
    await db.query(
      `UPDATE trips SET
         departure_at = departure_at - make_interval(days => $2::int + 2),
         estimated_arrival_at = estimated_arrival_at - make_interval(days => $2::int + 2),
         published_at = published_at - make_interval(days => $2::int + 3),
         created_at = created_at - make_interval(days => $2::int + 3),
         status = 'COMPLETED',
         started_at = departure_at - make_interval(days => $2::int + 2),
         completed_at = COALESCE(estimated_arrival_at, departure_at + interval '3 hours')
           - make_interval(days => $2::int + 2)
       WHERE id = $1`,
      [trip.id, daysBack],
    );
    await db.query(
      `UPDATE trip_stops SET planned_at = planned_at - make_interval(days => $2::int + 2)
       WHERE trip_id = $1 AND planned_at IS NOT NULL`,
      [trip.id, daysBack],
    );
    await db.query(
      `UPDATE bookings SET created_at = created_at - make_interval(days => $2::int + 3),
         updated_at = updated_at - make_interval(days => $2::int + 3)
       WHERE trip_id = $1`,
      [trip.id, daysBack],
    );
  }

  log('Creating upcoming trips and bookings');
  const upcoming = {
    kandyMorning: await publishTrip(drivers.kasun, ROUTES.colomboKandy, colomboAt(2, 7, 30), {
      seats: 4,
      priceCents: 250000,
      notes: 'One medium bag per passenger. AC car.',
    }),
    kandyNoon: await publishTrip(drivers.nadeesha, ROUTES.colomboKandy, colomboAt(2, 13), {
      seats: 8,
      priceCents: 220000,
    }),
    galle: await publishTrip(drivers.nadeesha, ROUTES.colomboGalle, colomboAt(3, 8), {
      seats: 6,
      priceCents: 200000,
    }),
    kurunegala: await publishTrip(drivers.kasun, ROUTES.colomboKurunegala, colomboAt(4, 17, 30), {
      seats: 3,
      priceCents: 180000,
    }),
  };
  await book(passengers.dilani, upcoming.kandyMorning, { seats: 2 });
  await book(passengers.amal, upcoming.kandyMorning, { fromStop: 1, toStop: 3 });
  await book(passengers.dilani, upcoming.galle);
  await book(passengers.sachini, upcoming.kandyNoon);
  const cancelled = await book(passengers.isuru, upcoming.galle, { fromStop: 0, toStop: 2 });
  await call('POST', `/bookings/${cancelled.id}/cancel`, {
    token: passengers.isuru.token,
    body: { reason: 'Plans changed' },
  });

  // Tharindu is approved but suspended, to show the account status in the admin pages.
  await call('PATCH', `/admin/drivers/${drivers.tharindu.user.id}/account-status`, {
    token: adminToken,
    body: { status: 'SUSPENDED', reason: 'Test data: repeated late cancellations' },
  });

  return {
    admin: { phone: ADMIN.phone, password: ADMIN.password, token: adminToken },
    drivers,
    passengers,
    trips: upcoming,
    search: {
      from: PLACES.colombo,
      to: PLACES.kandy,
      date: colomboDate(2),
    },
  };
}

module.exports = { seed, ADMIN, PASSWORD, DRIVERS, PASSENGERS, PLACES, ROUTES, colomboAt };
