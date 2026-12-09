// Steady traffic pattern: a constant arrival rate through the ALB.
//   k6 run -e BASE_URL=https://<alb-dns> -e RATE=60 -e DURATION=15m loadtest/steady.js
import http from "k6/http";
import { check } from "k6";

const BASE_URL = __ENV.BASE_URL;

export const options = {
  insecureSkipTLSVerify: true,
  scenarios: {
    steady: {
      executor: "constant-arrival-rate",
      rate: Number(__ENV.RATE || 60),
      timeUnit: "1s",
      duration: __ENV.DURATION || "15m",
      preAllocatedVUs: 50,
      maxVUs: 300,
    },
  },
  thresholds: {
    http_req_failed: ["rate<0.01"],
    http_req_duration: ["p(95)<1000"],
  },
};

export default function () {
  if (Math.random() < 0.1) {
    const res = http.post(
      `${BASE_URL}/api/items`,
      JSON.stringify({ title: `Room ${Math.ceil(Math.random() * 6)} rehearsal`, description: "k6" }),
      { headers: { "content-type": "application/json" } },
    );
    check(res, { "created": (r) => r.status === 201 });
  } else {
    const res = http.get(`${BASE_URL}/api/items?limit=50`);
    check(res, { "listed": (r) => r.status === 200 });
  }
}
