# ADR-001 — Replace custom OTP/JWT auth with Firebase Authentication

| | |
|---|---|
| Status | Accepted |
| Date | 2026-12-12 |
| Scope | auth-service, api-gateway, user/job/bid/payment-service, frontend |
| Branches | `feature/firebase-auth` (backend + gateway), `feature/firebase-auth-frontend` (from `frontend`) |

## 1. Why

The custom auth in `auth-service` had problems that would all need fixing before production:

| Problem in the old code | Impact |
|---|---|
| `POST /register` took `phone` from the request body | Anyone could create an account on someone else's number **without an OTP** |
| OTP was 6 digits from `Math.random()`, no rate limit, no attempt limit | OTP brute force and SMS pumping |
| One `JWT_SECRET` (HS256) shared by 5 services | Any compromised service can mint tokens for any user |
| Access token lived 7 days; refresh used the same secret and lifetime | No real revocation; a stolen cookie is valid for a week |
| `user-service` stored `password: phone` | Credential-shaped data in a second database |
| `PATCH /api/jobs/:id/status` had no auth and was routed by the gateway | Anyone on the internet could change a job's status |

Firebase Authentication removes the whole credential problem (OTP delivery, rate limiting, reCAPTCHA, password hashing, Google OAuth, email verification, token signing and key rotation) and leaves BidAuc with only domain concerns: *which BidAuc user is this, and what role do they have.*

## 2. Decisions

| Decision | Choice | Main alternative rejected |
|---|---|---|
| Sign-in methods | Phone OTP, Google, Email + password | Keep Twilio OTP + Firebase custom tokens (more code, keeps the OTP attack surface) |
| Where tokens are verified | **Once, at the gateway** (Nginx `auth_request` → `auth-service /internal/verify`) | Firebase Admin SDK in all 6 services (duplicated logic, 6 places with credentials) |
| What services trust | Gateway-injected `X-User-Id`, `X-User-Role`, `X-Firebase-Uid` | Re-verifying JWT in every service |
| Domain user ID | Keep the **Mongo `_id`** as `userId` everywhere (`seekerId`, `providerId`) | Use Firebase UID as the primary key (touches every collection) |
| Roles | **MongoDB is the source of truth; Firebase custom claims `{userId, role}` are a synced cache** | Claims only (no audit trail / queries) or DB only (DB lookup on every request) |
| Existing users | Fresh start (test data only) | Bulk `importUsers` |
| Revocation | `verifyIdToken(token, checkRevoked=true)` + 60 s in-process cache | No revocation check (up to 1 h of a revoked session still working) |
| Local dev / CI | Firebase Auth **Emulator** (`demo-bidauc` project) | Shared real dev project (SMS cost, flaky tests, shared state) |

## 3. How it works

```
 Browser (React)                          Firebase Auth (Google)
 ──────────────                           ─────────────────────
 1. signInWithPhoneNumber / Google popup / email+password  ──────▶  verifies OTP / OAuth / password
 2. ◀──────────────────────────── ID token (JWT, RS256, 1 h)  +  refresh token
 3. axios interceptor: Authorization: Bearer <ID token>
        │
        ▼
 ┌──────────────────────── api-gateway (Nginx) ─────────────────────────┐
 │ /api/auth/*  ─────────────────────────────────▶ auth-service          │  (verifies token itself)
 │ /api/{users,jobs,categories,bids,payments}/*                          │
 │   auth_request /_auth_verify ──▶ auth-service GET /internal/verify    │
 │        200 + X-User-Id/X-User-Role/X-Firebase-Uid  → continue         │
 │        200, no headers (no token)                  → anonymous        │
 │        401 / 403                                   → JSON error       │
 │        5xx / timeout                               → 503 (fail closed)│
 │   proxy_set_header X-User-* <verified values>   (client copies dropped)│
 └──────────────────────────────┬───────────────────────────────────────┘
                                ▼
              user / job / bid / payment-service
              middleware/auth.js: req.user = {_id, role} from headers
              route handlers: authorization (seeker vs provider, ownership)
```

### Sign-up / sign-in sequence

```
Login page ──Firebase sign-in──▶ onAuthStateChanged(user)
   │
   ├─ POST /api/auth/session ──▶ found by firebaseUid? ── yes ─▶ {user, claimsUpdated}
   │                                         │                     (claims drift → re-set, client force-refreshes)
   │                                         no
   │                                         ▼
   │                              {isNewUser: true, identity}
   ▼
RoleSelection ── POST /api/auth/register {name, role}
                    • phone/email taken from the VERIFIED token, never the body
                    • role ∈ {seeker, provider} (admin is never self-assigned)
                    • Mongo user created → setCustomUserClaims({userId, role})
                    • publishes user.registered → user-service upsert
                 ── client: getIdToken(true) → new token now carries userId/role
```

### Why a 60-second verify cache

The gateway calls `/internal/verify` on every API request. Signature verification is local (the Admin SDK caches Google's public keys), but `checkRevoked=true` adds one call to Firebase. Caching the result per token (SHA-256 key, ≤ 60 s, never past the token's `exp`) keeps latency flat and limits a revoked session to at most 60 s more use. Each auth-service replica has its own cache, so the worst case is still 60 s.

## 4. Security notes

1. **Header trust only holds when the network does too.** Services trust `X-User-*` only because (a) their ports are not published in docker-compose, (b) on EKS they must have **no Ingress of their own**: only the api-gateway is exposed through the ALB, and (c) a NetworkPolicy admits traffic only from the gateway and from peer services. See the runbook §5.
2. The gateway always **overwrites** `X-User-*`. An anonymous request has them removed; an authenticated one gets the verified values. This is tested in `e2e` (forged `X-User-Id: victim` is replaced).
3. **Emulator mode skips signature checks.** auth-service refuses to start if `FIREBASE_AUTH_EMULATOR_HOST` is set with `NODE_ENV=production` or with a project that is not `demo-*`.
4. Only `phone`, `google.com`, `password` sign-in providers are accepted. Anonymous or custom-token sign-ins are rejected even if someone enables them in the console.
5. Email/password accounts must verify their email before any API call (`AUTH_REQUIRE_VERIFIED_EMAIL=true`).
6. Tokens live in the browser (IndexedDB) instead of httpOnly cookies. That means **XSS = token theft**, so add a strict Content-Security-Policy on CloudFront in Phase 4. In return, CSRF goes away (no cookies, no `credentials: true`).
7. The Firebase web config (`apiKey`, etc.) is **public by design**. Lock it down with API-key restrictions, authorized domains and the SMS region policy instead (runbook §1).
8. The auth-service service account has `roles/firebaseauth.admin` only, not the default `firebase-adminsdk` account that has project-wide rights.

## 5. Tradeoffs we accept

* **Vendor lock-in** for identity (Google). Mitigation: services only see `X-User-Id` (a Mongo id), so swapping the IdP later (Cognito, Keycloak) changes auth-service + frontend only.
* **SMS cost.** Phone auth needs the Blaze plan and is billed per SMS. The SMS region policy is set to allow India only.
* **Claims lag.** New claims reach the client only after a token refresh. Handled explicitly (`getIdToken(true)` after register; `/session` reports `claimsUpdated`; axios retries once on `403 registration_incomplete`).
* **Gateway is now on the auth path.** If auth-service is down, every authenticated call fails closed with 503. Run ≥ 2 replicas with a PDB in Phase 5.

## 6. Rollback

Fresh start + feature branches means rollback = redeploy the previous image tags (`main-<sha>`) for auth-service, the 4 services, api-gateway and the frontend bundle. Both auth systems can't run side by side because the token formats differ, so release backend + gateway + frontend together.
