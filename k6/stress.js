import http from 'k6/http';
import { check, sleep } from 'k6';
import { randomIntBetween } from 'https://jslib.k6.io/k6-utils/1.4.0/index.js';

export const options = {
  stages: [
    { duration: '1m', target: 20 },
    { duration: '2m', target: 100 },
    { duration: '2m', target: 250 },
    { duration: '1m', target: 0 },
  ],
  thresholds: {
    http_req_failed: ['rate<0.05'],
    http_req_duration: ['p(95)<2000'],
  },
};

const BASE_URL = __ENV.BASE_URL || 'http://localhost:8080';

export default function () {
  http.get(`${BASE_URL}/api/port/overview`);
  http.get(`${BASE_URL}/api/vessels`);
  http.get(`${BASE_URL}/api/berths/availability`);
  http.get(`${BASE_URL}/api/notifications/stats`);

  const booking = {
    vesselName: `MV Stress-${randomIntBetween(1, 9999)}`,
    originPort: 'Rotterdam',
    destinationPort: 'Singapore',
    cargoType: 'Container',
    weightKg: randomIntBetween(100, 20000),
  };
  http.post(
    `${BASE_URL}/api/cargo`,
    JSON.stringify(booking),
    { headers: { 'Content-Type': 'application/json' } },
  );

  sleep(randomIntBetween(0.05, 0.2));
}
