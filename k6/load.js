import http from 'k6/http';
import { check, sleep } from 'k6';
import { randomIntBetween, randomItem } from 'https://jslib.k6.io/k6-utils/1.4.0/index.js';

export const options = {
  stages: [
    { duration: '30s', target: 10 },
    { duration: '1m', target: 50 },
    { duration: '30s', target: 0 },
  ],
  thresholds: {
    http_req_failed: ['rate<0.01'],
    http_req_duration: ['p(95)<500'],
    http_req_duration: ['p(99)<1000'],
  },
};

const BASE_URL = __ENV.BASE_URL || 'http://localhost:8080';

const ORIGINS = ['Rotterdam', 'Singapore', 'Hamburg', 'Shanghai', 'Antwerp'];
const DESTINATIONS = ['Felixstowe', 'Hamburg', 'Rotterdam', 'Singapore', 'Shanghai'];
const TYPES = ['Container', 'Bulk', 'Liquid', 'Breakbulk', 'Refrigerated'];

export default function () {
  const booking = {
    vesselName: `MV Test-${randomIntBetween(1000, 9999)}`,
    originPort: randomItem(ORIGINS),
    destinationPort: randomItem(DESTINATIONS),
    cargoType: randomItem(TYPES),
    weightKg: randomIntBetween(100, 25000),
  };

  const create = http.post(
    `${BASE_URL}/api/cargo`,
    JSON.stringify(booking),
    { headers: { 'Content-Type': 'application/json' } },
  );

  const ok = check(create, { 'booking created': (r) => r.status === 201 });

  if (ok) {
    const ref = create.json('bookingReference');
    http.get(`${BASE_URL}/api/cargo/${ref}`);
    http.patch(
      `${BASE_URL}/api/cargo/${ref}/status`,
      JSON.stringify({ status: 'IN_TRANSIT', location: 'at sea' }),
      { headers: { 'Content-Type': 'application/json' } },
    );
  }

  http.batch([
    ['GET', `${BASE_URL}/api/port/overview`],
    ['GET', `${BASE_URL}/api/cargo/stats`],
    ['GET', `${BASE_URL}/api/berths/availability`],
  ]);

  sleep(randomIntBetween(0.1, 0.5));
}
