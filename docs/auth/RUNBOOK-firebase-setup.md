# Runbook — Firebase Auth setup, local dev, secrets, deploy

Companion to [ADR-001](./ADR-001-firebase-auth.md). Do the steps in order.

---

## 0. Local development (no Firebase account needed)

```bash
# one-time: create your local, git-ignored env file from the template
cp docker/env/auth-service.env.example docker/env/auth-service.env
# (and remove JWT_SECRET from your local user/job/bid/payment-service.env)

# backend + gateway + Auth emulator
docker compose up -d --build
# Emulator UI: http://localhost:4000   Gateway: http://localhost

# frontend (on the frontend branch)
cd frontend
cp .env.example .env.local      # then uncomment the emulator block:
#   REACT_APP_FIREBASE_PROJECT_ID=demo-bidauc
#   REACT_APP_FIREBASE_API_KEY=demo-key
#   REACT_APP_FIREBASE_AUTH_EMULATOR_URL=http://localhost:9099
#   REACT_APP_BACKEND_URL=http://localhost
npm start
```

* Phone OTP: no SMS is sent. The code appears in the emulator UI and at
  `GET http://localhost:9099/emulator/v1/projects/demo-bidauc/verificationCodes`.
* Google sign-in: the emulator shows a fake account picker.
* Email verification links: the emulator UI lists them.

**Playwright:** replace the hard-coded `123456` with a fetch from the
`verificationCodes` endpoint above. Wipe state between runs with
`DELETE http://localhost:9099/emulator/v1/projects/demo-bidauc/accounts`.

Make yourself admin locally:

```bash
docker compose exec auth-service node src/scripts/set-role.js <mongoUserId> admin
```

---

## 1. Firebase projects (one per environment)

Create **`bidauc-staging`** and **`bidauc-prod`**. Never share one project across environments: users, quotas and keys would mix.

For each project:

1. **Upgrade to Blaze** (needed for phone auth since Sep 2024). Set a **budget alert** in Google Cloud Billing right away.
2. **Authentication → Sign-in method**: enable **Phone**, **Google**, **Email/Password**. Leave Anonymous **off**.
3. **Authentication → Settings**
   * **User account linking:** "Link accounts that use the same email" (one account per email).
   * **Authorized domains:** `localhost` (staging only) and your CloudFront domain once Phase 4 creates it. Remove `*.firebaseapp.com` entries you don't use.
   * **SMS region policy:** *Allow* → **India (IN)** only. This is the main defence against SMS toll fraud.
   * **Email enumeration protection:** on.
   * **Phone numbers for testing** (staging): e.g. `+91 9999900001 → 123456` for manual QA without SMS cost.
4. **Project settings → Your apps → Add web app** → copy `apiKey`, `authDomain`, `projectId`, `appId` into the frontend build config (§4).
5. **Google Cloud console → APIs & Services → Credentials → the Browser API key:**
   * Application restriction: HTTP referrers → your CloudFront domain (+ `localhost:3000` for staging).
   * API restriction: Identity Toolkit API, Token Service API only.

## 2. Least-privilege service account for auth-service

```bash
PROJECT=bidauc-staging
gcloud iam service-accounts create bidauc-auth-service \
  --project "$PROJECT" --display-name "BidAuc auth-service (verify tokens, set claims)"

gcloud projects add-iam-policy-binding "$PROJECT" \
  --member "serviceAccount:bidauc-auth-service@$PROJECT.iam.gserviceaccount.com" \
  --role roles/firebaseauth.admin

# Key only until Workload Identity Federation is set up (see §6)
gcloud iam service-accounts keys create /tmp/sa.json \
  --iam-account "bidauc-auth-service@$PROJECT.iam.gserviceaccount.com"
```

Don't use the auto-created `firebase-adminsdk-*` account: it has far broader rights than auth-service needs.

## 3. Secrets → AWS Secrets Manager → External Secrets → pod

Terraform creates the secret **container**. The value is set out-of-band so the key never lands in Terraform state.

```hcl
# infra/environments/staging/secrets.tf
resource "aws_secretsmanager_secret" "auth_service" {
  name                    = "bidauc/staging/auth-service"
  recovery_window_in_days = 7
}
```

```bash
aws secretsmanager put-secret-value --region ap-south-1 \
  --secret-id bidauc/staging/auth-service \
  --secret-string "$(jq -n --arg sa "$(base64 -w0 /tmp/sa.json)" \
      '{FIREBASE_PROJECT_ID:"bidauc-staging", FIREBASE_SERVICE_ACCOUNT:$sa}')"
shred -u /tmp/sa.json
```

The Helm values already reference `auth-service-secrets` (`secretRefs`). The ExternalSecret maps both keys into it. Remove `JWT_SECRET`, `TWILIO_*` and `RAZORPAY_*` from the auth-service secret, and `JWT_SECRET` from the other four services' secrets.

Non-secret env for auth-service (Helm `env:`):

```yaml
env:
  NODE_ENV: production
  AUTH_CHECK_REVOKED: "true"
  AUTH_VERIFY_CACHE_TTL_MS: "60000"
  AUTH_REQUIRE_VERIFIED_EMAIL: "true"
  # never set FIREBASE_AUTH_EMULATOR_HOST here — auth-service will refuse to start
```

## 4. Frontend build config (Jenkins)

CRA bakes `REACT_APP_*` into the bundle at build time, so staging and prod need separate builds. These values are public; keep them in the repo as `frontend/.env.staging` / `frontend/.env.production`, and in the Jenkinsfile `Build` stage:

```groovy
def envFile = (env.GIT_BRANCH ==~ /.*main$/) ? '.env.production' : '.env.staging'
sh "cp ${envFile} .env.production.local && GENERATE_SOURCEMAP=false npm run build"
```

## 5. Kubernetes (Phase 5) — what keeps header trust safe

1. **Only `api-gateway` gets an Ingress.** Set `ingress.enabled: false` in the auth/user/job/bid/payment values files and route the ALB to api-gateway. If the ALB routes straight to a service, anyone can send `X-User-Id: <victim>`.
2. NetworkPolicy per service (render it from the chart's `networkpolicy.yaml`):

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata: { name: job-service-ingress }
spec:
  podSelector: { matchLabels: { app.kubernetes.io/name: job-service } }
  policyTypes: [Ingress]
  ingress:
    - from:
        - podSelector: { matchLabels: { app.kubernetes.io/name: api-gateway } }
        - podSelector: { matchLabels: { app.kubernetes.io/name: bid-service } }      # internal status calls
        - podSelector: { matchLabels: { app.kubernetes.io/name: payment-service } }
      ports: [{ port: 3003 }]
```

   For auth-service, allow **only** api-gateway (it serves `/internal/verify`).
3. auth-service: `replicaCount: 2`, a PodDisruptionBudget `minAvailable: 1`, and readiness on `/health`. It is now on the critical path of every request.
4. Upgrade the gateway's upstream blocks to K8s Service DNS names (`auth-service.bidauc.svc.cluster.local`).

## 6. Hardening backlog

| Item | Why |
|---|---|
| GCP **Workload Identity Federation** with AWS (IRSA role → Google STS) | Removes the long-lived service-account key; `applicationDefault()` already supports it |
| Strict **CSP** on CloudFront | Tokens are in browser storage, so XSS = account takeover |
| **App Check** (reCAPTCHA Enterprise) | Blocks scripted abuse of the sign-in endpoints |
| Firebase user-deleted → Mongo cleanup (Cloud Function / blocking function, or nightly reconciler) | Avoids orphaned profiles |
| Prometheus metrics on `/internal/verify` (latency, cache hit ratio, 401/403/503 counts) | Phase 6 SLOs. Auth is now a tier-0 dependency |
| mTLS between services (service mesh) | Defence in depth beyond NetworkPolicy |

## 7. Verify a deployment

```bash
GW=https://<gateway>
curl -s -o /dev/null -w '%{http_code}\n' -H 'Authorization: Bearer garbage' $GW/api/jobs/   # 401
curl -s -H 'X-User-Id: someone' $GW/api/jobs/my                                       # 401 (header ignored)
curl -s -o /dev/null -w '%{http_code}\n' -X PATCH $GW/api/jobs/abc/status              # 404 (internal route blocked)
```
