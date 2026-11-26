# 🏠 Rental Booking API

> A production-style REST API for rental-property bookings, built with Spring Boot. Its main feature is **concurrency-safe booking**: two guests can't book the same dates, even when their requests hit the server at the same moment.

[![CI](https://github.com/romulojr-dev/rental-booking-api/actions/workflows/ci.yml/badge.svg)](https://github.com/romulojr-dev/rental-booking-api/actions/workflows/ci.yml)
![Java](https://img.shields.io/badge/Java-21-orange) ![Spring Boot](https://img.shields.io/badge/Spring%20Boot-4.2-brightgreen) ![PostgreSQL](https://img.shields.io/badge/PostgreSQL-16-blue)

**Live API docs:** [link to Swagger UI] · **Demo credentials:** see [Try It](#-try-it)

---

## 📌 Table of Contents
1. [Scorecard](#-scorecard)
2. [Overview](#-overview)
3. [Key Features](#-key-features)
4. [Tech Stack](#-tech-stack)
5. [Architecture](#-architecture)
6. [Data Model](#-data-model)
7. [Preventing Double Bookings](#-preventing-double-bookings)
8. [API Reference](#-api-reference)
9. [Security](#-security)
10. [Testing](#-testing)
11. [Getting Started](#-getting-started)
12. [Try It](#-try-it)
13. [Design Decisions & Trade-offs](#-design-decisions--trade-offs)
14. [Roadmap](#-roadmap)
15. [What I Learned](#-what-i-learned)

---

## 🎯 Scorecard

Every claim below is enforced in CI: the build fails if any of them stops being true.

| | Claim | Proof |
|---|---|---|
| S1 | **0 double bookings**: 50 parallel requests on the same dates give 1 success and 49 × `409`, over 100 runs | `BookingConcurrencyTest` <!-- link once written --> |
| S2 | The database rejects an overlap **even when the service layer is bypassed** | `OverlapConstraintTest` |
| S3 | **≥ 80% line coverage** on the service layer | JaCoCo `check` in `pom.xml` |
| S4 | **100% of protected endpoints** return `401` without a token | `ProtectedRoutesTest` |
| S5 | **100% of error responses** match the error format | `ErrorContractTest` |
| S6 | The live deployment is up | `deploy-health` CI job on `/actuator/health` |

Documented endpoints: [n] (from `/v3/api-docs`).

## 🧭 Overview
<!-- 3–4 sentences. What problem, who uses it, what makes it non-trivial. -->
- Problem: small rental businesses lose money to double bookings and manual scheduling
- Users: **Hosts** list properties and manage availability; **Guests** search and book
- Hard part: bookings must be safe under concurrent requests
- Integration: serves as the backend for my n8n booking-automation workflow (link)

## ✨ Key Features
- JWT authentication with role-based access (`HOST`, `GUEST`, `ADMIN`)
- Property listings with search, filtering, and pagination
- Availability calendar and blocked dates per property
- Booking lifecycle: `PENDING → CONFIRMED → CANCELLED / COMPLETED`
- **Concurrency-safe booking creation** (see below)
- Consistent error responses through a global exception handler
- OpenAPI/Swagger documentation
- *(Stretch)* AI natural-language search via Spring AI, e.g. "2BR near Makati, Dec 20–23"

## 🛠 Tech Stack
| Layer | Technology |
|---|---|
| Language | Java 21 |
| Framework | Spring Boot 4.2 (Web MVC, Data JPA, Security, Validation, Actuator) |
| Database | PostgreSQL 16 + Flyway migrations |
| Auth | Spring Security + JWT (jjwt) |
| Testing | JUnit 5, Mockito, Testcontainers, JaCoCo |
| Docs | springdoc-openapi (Swagger UI) |
| DevOps | Docker, Docker Compose, GitHub Actions, Render |
| *(Stretch)* AI | Spring AI + [LLM provider] |

## 🏗 Architecture
<!-- Add a diagram (Excalidraw/Mermaid). Example: -->
```mermaid
flowchart LR
    Client[Client / n8n] --> Filter[JWT Filter]
    Filter --> Controller
    Controller --> Service
    Service --> Repository
    Repository --> DB[(PostgreSQL)]
```
- **Layered structure:** Controller (HTTP + DTOs) → Service (business rules, transactions) → Repository (JPA)
- DTOs and validation at the edges; entities never leave the service layer
- Package layout:
```
src/main/java/dev/romulojr/booking
├── auth/          # login, register, JWT utils, security config
├── property/      # entity, repo, service, controller, dto
├── availability/
├── booking/
├── pricing/
├── common/        # exceptions, global handler, base entity, pagination
└── config/
```

## 🗃 Data Model
<!-- Replace with an ERD image once finalized. -->
```mermaid
erDiagram
    USER ||--o{ PROPERTY : hosts
    USER ||--o{ BOOKING : makes
    PROPERTY ||--o{ BOOKING : has
    PROPERTY ||--o{ BLOCKED_DATE : has

    USER {
        uuid id PK
        string email UK
        string password_hash
        string full_name
        enum role "HOST | GUEST | ADMIN"
        timestamp created_at
    }
    PROPERTY {
        uuid id PK
        uuid host_id FK
        string title
        text description
        string city
        int bedrooms
        int max_guests
        decimal price_per_night
        bigint version "optimistic lock"
        timestamp created_at
    }
    BOOKING {
        uuid id PK
        uuid property_id FK
        uuid guest_id FK
        date check_in
        date check_out
        int guest_count
        decimal total_price
        enum status "PENDING | CONFIRMED | CANCELLED | COMPLETED"
        timestamp created_at
    }
    BLOCKED_DATE {
        uuid id PK
        uuid property_id FK
        date date
        string reason
    }
```
**Key rules**
- `check_out > check_in`; `guest_count <= max_guests`
- No two active (`PENDING`/`CONFIRMED`) bookings may overlap for the same property
- Overlap condition: `existing.check_in < new.check_out AND existing.check_out > new.check_in`

**Pricing:** each night costs `price_per_night`; Friday and Saturday nights cost 20% more; stays of 7+ nights get 10% off the whole total; rounded half-up to 2 decimals once.

## 🔒 Preventing Double Bookings
<!-- This is the section that sets the project apart. Write it in your own words. -->
**The problem:** two requests check availability at the same time, both see the dates as free, and both insert a booking.

**My approach:** <!-- explain why -->
- **Pessimistic locking:** `SELECT ... FOR UPDATE` on the property row inside `@Transactional`, so a second request waits for the first
- **Database constraint (defense in depth):** PostgreSQL exclusion constraint with `daterange` + `btree_gist`, so the DB itself rejects overlaps

```java
// Snippet of the core booking service method goes here
```

**Proof:** `BookingConcurrencyTest` fires 50 concurrent booking requests for the same dates, 100 times, and asserts exactly one succeeds each time (S1).

## 📡 API Reference
Full interactive docs: `/swagger-ui.html`

| Method | Endpoint | Role | Description |
|---|---|---|---|
| POST | `/api/auth/register` | Public | Register as host or guest |
| POST | `/api/auth/login` | Public | Get JWT |
| GET | `/api/properties` | Public | Search (city, dates, guests, price), paginated |
| GET | `/api/properties/{id}` | Public | Property details |
| POST | `/api/properties` | HOST | Create listing |
| PUT | `/api/properties/{id}` | HOST (owner) | Update listing |
| GET | `/api/properties/{id}/availability?from=&to=` | Public | Available dates |
| POST | `/api/properties/{id}/blocked-dates` | HOST (owner) | Block dates |
| POST | `/api/bookings` | GUEST | Create booking |
| GET | `/api/bookings/me` | GUEST | My bookings |
| GET | `/api/host/bookings` | HOST | Bookings on my properties |
| PATCH | `/api/bookings/{id}/cancel` | GUEST / HOST | Cancel booking |
| *(Stretch)* POST | `/api/search/ai` | Public | Natural-language search |

**Error format**
```json
{
  "timestamp": "2026-12-01T10:15:30Z",
  "status": 409,
  "error": "Conflict",
  "message": "Property is already booked for the selected dates",
  "path": "/api/bookings"
}
```

## 🛡 Security
- Stateless JWT auth; BCrypt password hashing
- Method-level authorization (`@PreAuthorize`) plus ownership checks (hosts edit only their own properties)
- Input validation with Jakarta Bean Validation
- Secrets kept in environment variables, never committed

## 🧪 Testing
- **Unit tests:** service logic with Mockito (price calculation, date validation)
- **Integration tests:** Testcontainers PostgreSQL, full request → DB flow
- **Concurrency test:** parallel booking attempts, exactly one wins
- **Coverage:** [x]% on the service layer (JaCoCo; the build fails below 80%)

```bash
./mvnw verify
```

## 🚀 Getting Started
**Prerequisites:** Java 21, Docker

```bash
git clone https://github.com/romulojr-dev/rental-booking-api.git
cd rental-booking-api
cp .env.example .env        # then set JWT_SECRET
docker compose up -d        # PostgreSQL 16 on localhost:5433
./mvnw spring-boot:run      # API at http://localhost:8080
```

**Environment variables**
| Variable | Description |
|---|---|
| `DB_URL` | JDBC URL |
| `DB_USERNAME` / `DB_PASSWORD` | DB credentials |
| `JWT_SECRET` | Signing key (at least 32 bytes) |
| `JWT_EXPIRATION_MS` | Token lifetime |

### Deploy (Render)
1. On Render: **New → Blueprint**, pick this repo. `render.yaml` creates a free Postgres 16 database and the API as a Docker web service; `JWT_SECRET` is generated by Render, never committed.
2. Every push to `main` deploys. Set the repository variable `LIVE_URL` (Settings → Variables) to the service URL, and the `deploy-health` CI job checks `/actuator/health` (S6).

## 🎮 Try It
- Live: [URL]
- Seeded accounts: `host@demo.com` / `guest@demo.com` (password: `[demo]`)
- Postman collection: [link]

## ⚖ Design Decisions & Trade-offs
<!-- Interviewers read this section. 3–5 bullets, each with a "why". -->
- Why PostgreSQL over MySQL (exclusion constraints, `daterange`)
- Why pessimistic locking here, and when optimistic locking (`@Version` on `Property`, `OptimisticLockException` → `409`) would be the better fit
- Why DTOs + manual mapping (or MapStruct)
- Why JWT over sessions
- What I'd change at scale (caching availability, message queue for notifications)

## 🗺 Roadmap
- [ ] Payments (PayMongo/Stripe sandbox)
- [ ] Email notifications on booking status change
- [ ] Reviews and ratings
- [ ] Frontend (Next.js + shadcn/ui)
- [ ] n8n automation integration (link to that repo)

## 📚 What I Learned
<!-- Short, honest. Coming from Laravel, what mapped over and what surprised you. -->
- Laravel → Spring concepts: Eloquent ↔ JPA, service container ↔ DI, middleware ↔ filters
- How transactions and isolation levels actually behave under concurrency
- ...

---

**Author:** Romulo Ramos Jr. · [Portfolio](https://romulojr.dev) · [LinkedIn](https://linkedin.com/in/romulojr-dev) · [GitHub](https://github.com/romulojr-dev)
