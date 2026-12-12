'use strict';

const config = {
  port: process.env.PORT || 3001,
  nodeEnv: process.env.NODE_ENV || 'development',

  database: {
    url: process.env.MONGO_URL || 'mongodb://localhost:27017',
    name: process.env.DB_NAME || 'auth_service_db'
  },

  firebase: {
    // Project ID is always required: verifyIdToken() checks the token's
    // `aud` and `iss` claims against it.
    projectId: process.env.FIREBASE_PROJECT_ID,
    // Service-account JSON (raw or base64). Injected from AWS Secrets Manager
    // via External Secrets in EKS, from docker/env locally. Optional when
    // running against the emulator or with GOOGLE_APPLICATION_CREDENTIALS /
    // Workload Identity Federation (applicationDefault()).
    serviceAccount: process.env.FIREBASE_SERVICE_ACCOUNT,
    emulatorHost: process.env.FIREBASE_AUTH_EMULATOR_HOST,
    // true  = every cache miss also checks Firebase for revoked sessions /
    //         disabled accounts (one network call per token per cache TTL)
    // false = trust signature + expiry only (revocation lag up to 1h)
    checkRevoked: (process.env.AUTH_CHECK_REVOKED || 'true') === 'true',
    // Verified-token cache TTL. Bounds how long a revoked token keeps working.
    verifyCacheTtlMs: parseInt(process.env.AUTH_VERIFY_CACHE_TTL_MS || '60000', 10),
    verifyCacheMax: parseInt(process.env.AUTH_VERIFY_CACHE_MAX || '10000', 10),
    // Email/password sign-ins must verify their email before using the API.
    requireVerifiedEmail: (process.env.AUTH_REQUIRE_VERIFIED_EMAIL || 'true') === 'true'
  },

  cors: {
    allowedOrigins: (process.env.ALLOWED_ORIGINS || 'http://localhost:3000').split(',')
  }
};

// Fail fast: a misconfigured auth-service must never start and accept traffic.
const required = ['FIREBASE_PROJECT_ID'];
const missing = required.filter((name) => !process.env[name]);
if (missing.length) {
  console.error(`FATAL: missing required env vars: ${missing.join(', ')}`);
  process.exit(1);
}

// In emulator mode the Admin SDK does NOT check token signatures — anyone could
// mint a token for any uid. That must be impossible outside local dev / CI.
if (config.firebase.emulatorHost && config.nodeEnv === 'production') {
  console.error('FATAL: FIREBASE_AUTH_EMULATOR_HOST is set while NODE_ENV=production');
  process.exit(1);
}
if (config.firebase.emulatorHost && !config.firebase.projectId.startsWith('demo-')) {
  console.error('FATAL: the emulator may only be used with a demo-* project ID');
  process.exit(1);
}

module.exports = config;
