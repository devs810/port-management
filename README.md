# Port Management System

A production-style, event-driven microservices portfolio project built with
**Spring Boot**, **Spring Cloud**, **Kafka**, **PostgreSQL**, and **MongoDB**,
packaged for **Docker Compose** and **Kubernetes (AWS EKS)**, with
**Prometheus**/**Grafana** monitoring and **k6** load testing.

## Highlights

- **Microservices** (6 deployables) with **Eureka** service discovery and a
  **Spring Cloud Gateway** single entry point (`lb://` routing).
- **Event-driven architecture** on **Kafka**: vessels, berths, and cargo publish
  domain events; berth allocation is *auto-triggered* when a vessel arrives.
- **CQRS** in the cargo domain: PostgreSQL write model + MongoDB read model,
  rebuilt by an event projector (eventual consistency).
- **Resilience**: the `/api/port/overview` aggregation endpoint uses a
  **circuit breaker** (resilience4j) with retry + fallback so the gateway stays
  up when a downstream service fails.
- **Observability**: Micrometer + `/actuator/prometheus`, Prometheus scraping,
  and a pre-provisioned Grafana dashboard.
- **Testing**: 23 JUnit 5 + Mockito unit/context tests (all green).

## Architecture

```
                 ┌─────────────────────┐
                 │  api-gateway :8080  │  (Spring Cloud Gateway + resilience4j)
                 └──────────┬──────────┘
                            │ lb:// routes / Eureka discovery
   ┌──────────────┬─────────┼──────────┬──────────────┐
   ▼              ▼         ▼          ▼              ▼
vessel-service berth-service cargo-service    notification-service
   :8081           :8082        :8083              :8084
   (PG)            (PG)    PG (write)             (in-memory feed)
                         Mongo (read - CQRS)
        └─────────── Kafka (vessel.events / berth.events / cargo.events) ───┘
                 service-registry :8761 (Eureka)
```

- **vessel-service** publishes `VESSEL_*` events; an `arrive` call emits
  `VESSEL_ARRIVED`.
- **berth-service** consumes `VESSEL_ARRIVED` and **auto-allocates** the first
  free berth, publishing `BERTH_ALLOCATED`.
- **cargo-service** writes bookings to PostgreSQL and projects every
  `CARGO_*` event into the MongoDB read model.
- **notification-service** consumes all topics and keeps a rolling feed +
  counters (exposed as Micrometer metrics, e.g. `port_notifications_delivered`).

## Getting started

### Prerequisites

- JDK 25 (any distribution) — *or* just Docker, since the Dockerfiles are
  self-contained Maven builds
- Docker + Docker Compose (for local run)
- Maven is **not required**: the project ships the Maven Wrapper

### Local run (Docker Compose)

```bash
docker compose up --build
```

This brings up Postgres, MongoDB, Kafka (KRaft), Kafka UI, Prometheus, Grafana,
and all six services. Wait for healthchecks, then seed demo data:

```bash
BASE_URL=http://localhost:8080 ./scripts/demo.sh      # bash
$env:BASE_URL="http://localhost:8080"; ./scripts/demo.ps1   # PowerShell
```

### Build & test without Docker

```bash
./mvnw -B -ntp verify
```

### Run tests only

```bash
./mvnw -B -ntp test
```

## Endpoints (via gateway)

| Method | Path | Description |
|--------|------|-------------|
| GET | `/api/port/overview` | Aggregated dashboard (circuit-broken) |
| POST | `/api/vessels` | Register a vessel (IMO = 7 chars, e.g. `9712345`) |
| POST | `/api/vessels/{id}/schedule` | Schedule an arrival window |
| POST | `/api/vessels/{id}/arrive` | Mark arrived → auto-allocates a berth |
| POST | `/api/vessels/{id}/depart` | Mark departed |
| POST | `/api/berths` | Create a berth |
| GET | `/api/berths/availability` | Free/total berths |
| GET | `/api/berths/allocations` | Active allocations |
| POST | `/api/cargo` | Book cargo |
| PATCH | `/api/cargo/{ref}/status` | Update status (e.g. `IN_TRANSIT`) |
| GET | `/api/cargo` | List bookings (Mongo read model) |
| GET | `/api/cargo/{ref}` | Single booking |
| GET | `/api/cargo/stats` | Counts by status |
| GET | `/api/notifications` | Latest events feed |
| GET | `/api/notifications/stats` | Event counters |

Try the demo script above for a realistic end-to-end flow: berths →
vessels → schedules → cargo → arrival (Kafka event triggers berth allocation).

## Monitoring

- **Prometheus** `http://localhost:9090`
- **Grafana** `http://localhost:3000` (admin / admin) — dashboard is
  auto-provisioned from `monitoring/grafana/`
- **Kafka UI** `http://localhost:9000`

## Load testing (k6)

```bash
k6 run k6/smoke.js
k6 run k6/load.js
k6 run k6/stress.js
```

`BASE_URL` defaults to `http://localhost:8080`; override with `-e BASE_URL=...`.

## Kubernetes / AWS EKS

Manifests are in `k8s/` (namespace, Postgres/Mongo/Kafka infra, six services,
Prometheus + Grafana). See [`docs/aws-eks-deployment.md`](docs/aws-eks-deployment.md).

## Project structure

```
├── common/                 # shared: events, Kafka config, base entity, error handling
├── service-registry/       # Eureka server
├── api-gateway/            # Spring Cloud Gateway + resilience4j + /api/port/overview
├── vessel-service/         # PostgreSQL + Kafka producer
├── berth-service/          # PostgreSQL + Kafka consumer (auto-allocation)
├── cargo-service/          # CQRS: PostgreSQL write + MongoDB read + projector
├── notification-service/   # Kafka consumer + event feed + metrics
├── k8s/                    # Kubernetes manifests
├── monitoring/             # Prometheus + Grafana provisioning
├── k6/                     # smoke / load / stress tests
├── scripts/                # demo seed scripts (bash + PowerShell)
└── docs/                   # architecture & EKS deployment guides
```

## Roadmap

- Upgrade to Spring Boot 4.x (Boot 3.5 is EOL) once Spring Cloud 2026.x
  stabilizes.
- Outbox pattern / idempotent consumers for exactly-once event handling.
- Kubernetes Operator or MSK for production Kafka.
- OAuth2 + JWT security at the gateway.

## License

MIT — use it as a reference or portfolio project.
