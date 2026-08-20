import http from 'k6/http';
import { check, sleep } from 'k6';

export const options = {
  vus: 1,
  iterations: 5,
  thresholds: {
    http_req_failed: ['rate<0.01'],
    http_req_duration: ['p(95)<500'],
  },
};

const BASE_URL = __ENV.BASE_URL || 'http://localhost:8080';

export default function () {
  const responses = http.batch([
    ['GET', `${BASE_URL}/api/port/overview`],
    ['GET', `${BASE_URL}/api/vessels`],
    ['GET', `${BASE_URL}/api/berths/availability`],
    ['GET', `${BASE_URL}/api/cargo`],
    ['GET', `${BASE_URL}/api/notifications/stats`],
  ]);

  for (const res of responses) {
    check(res, { 'status is 200': (r) => r.status === 200 });
  }

  sleep(0.5);
}
