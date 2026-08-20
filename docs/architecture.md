# Architecture

This document explains the design decisions behind the Port Management System.

## 1. Modules

| Module | Responsibility | Data store |
|--------|----------------|------------|
| `common` | Shared domain events, Kafka topic config, publisher helper, JPA base entity, exception model + handler | - |
| `service-registry` | Eureka server; services discover each other and the gateway | - |
| `api-gateway` | Single entry point, `lb://` routing, circuit breaker aggregation | - |
| `vessel-service` | Vessel register / schedule / arrive / depart; emits `VESSEL_*` events | PostgreSQL |
| `berth-service` | Berth lifecycle; consumes `VESSEL_ARRIVED` for **auto-allocation** | PostgreSQL |
| `cargo-service` | **CQRS**: commands on a write model, queries on a Mongo read model | PostgreSQL + MongoDB |
| `notification-service` | Consumes all topics; rolling feed + counters + metrics | in-memory |

Services use `@SpringBootApplication(scanBasePackages = "com.portsystem")` so
`common` beans (Kafka topic definitions, exception handler, event publisher)
are picked up automatically. `api-gateway` intentionally **does not** depend on
`common` — it is a pure infrastructure edge service.

## 2. Event-driven flow

Events are JSON strings on a Kafka topic, produced with a `KafkaTemplate<String, String>`.

```
POST /api/vessels/{id}/arrive
        │  vessel-service publishes VESSEL_ARRIVED
        ▼
   kafka topic vessel.events
        │
        ├─▶ berth-service        → allocates first free berth
        │                          → publishes BERTH_ALLOCATED (berth.events)
        └─▶ notification-service → feed + counter
```

Kafka topics are created at startup via `NewTopic` beans in `common`
(`vessel.events`, `berth.events`, `cargo.events`, 3 partitions each).

Events use a common envelope `PortEvent(eventId, type, source, occurredAt, payload)`
where `type` comes from the `EventType` enum.

## 3. CQRS in the cargo domain

- **Command side**: `CargoBooking` entity (PostgreSQL) is the source of truth.
  Booking + status changes publish `CARGO_*` events **after** commit.
- **Query side**: `CargoView` document (MongoDB, indexed on `status` and
  `bookingReference`) is rebuilt by `CargoEventConsumer` (group `cargo-projector`).
- Reads (`GET /api/cargo`) never touch the write DB — this allows the read model
  to be scaled and tuned independently, at the cost of eventual consistency.

## 4. Resilience in the gateway

`/api/port/overview` fans out to vessel / berth / cargo services:

- each call is wrapped in the `portOverview` **circuit breaker** (resilience4j)
  with a 5 s time limiter;
- a `Retry.backoff(2, 300 ms)` adds one retry on transient failures;
- on failure the call returns a **fallback** (e.g. `unavailable`) instead of
  erroring the whole request, keeping the dashboard responsive.

Circuit state is observable via Micrometer (`resilience4j.*` metrics).

## 5. Observability

- Every service exposes `/actuator/prometheus` (Micrometer) tagged by
  `application`.
- Prometheus scrapes all services (Docker Compose: static targets; K8s:
  pod annotations via `kubernetes_sd_config`).
- Grafana ships a pre-provisioned dashboard (`monitoring/grafana/dashboards/`)
  with HTTP throughput, error rate, p95 latency, JVM heap, and the custom
  `port_notifications_delivered` counter.

## 6. Configuration & secrets

`application.yml` uses environment variable defaults so the same artifact runs
locally, in Docker Compose, and in Kubernetes:

| Variable | Default |
|----------|---------|
| `DB_HOST`, `DB_PORT`, `DB_USERNAME`, `DB_PASSWORD` | `localhost:5432`, `portuser`, `portpass` |
| `KAFKA_BOOTSTRAP_SERVERS` | `localhost:9092` |
| `EUREKA_DEFAULT_ZONE` | `http://localhost:8761/eureka/` |
| `MONGODB_URI` | `mongodb://localhost:27017/cargo_db` |
| `APP_SERVICES_VESSEL/BERTH/CARGO` | `http://localhost:8081/2/3` |

## 7. Known trade-offs & roadmap

- Boot 3.5 is EOL; upgrade to Boot 4.x + Spring Cloud 2026.x is planned.
- Events are published without an outbox; add the **outbox pattern** for
  exactly-once semantics in production.
- Kafka runs single-node KRaft; use MSK or a multi-broker cluster in production.
- Notifications are in-memory; swap for a persistent store if a durable audit
  trail is required.
- No auth yet; add OAuth2/JWT at the gateway before exposing publicly.
