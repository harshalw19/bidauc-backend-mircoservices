'use strict';

const crypto = require('crypto');
const { auth } = require('../config/firebase');
const config = require('../config');

// ─── Why a cache? ─────────────────────────────────────────
// The gateway calls /internal/verify on EVERY API request. Signature checks
// are local (Google's public keys are cached by the Admin SDK), but
// checkRevoked=true adds a network round-trip to Firebase. Caching the
// verified result for a short TTL keeps p99 latency flat while bounding the
// revocation window to AUTH_VERIFY_CACHE_TTL_MS.
//
// Keyed by SHA-256 of the token: raw bearer tokens never sit in memory as
// map keys / heap-dump strings longer than the request.
const cache = new Map();

const ALLOWED_PROVIDERS = new Set(['phone', 'google.com', 'password']);

class AuthError extends Error {
  constructor(status, code, message) {
    super(message);
    this.status = status;
    this.code = code;
  }
}

const hashToken = (token) => crypto.createHash('sha256').update(token).digest('hex');

const cacheGet = (key) => {
  const entry = cache.get(key);
  if (!entry) return null;
  if (entry.expiresAt <= Date.now()) {
    cache.delete(key);
    return null;
  }
  return entry.decoded;
};

const cacheSet = (key, decoded) => {
  const tokenExpiryMs = decoded.exp * 1000;
  const expiresAt = Math.min(Date.now() + config.firebase.verifyCacheTtlMs, tokenExpiryMs);
  if (cache.size >= config.firebase.verifyCacheMax) {
    // Map keeps insertion order → delete the oldest entry (FIFO eviction)
    cache.delete(cache.keys().next().value);
  }
  cache.set(key, { decoded, expiresAt });
};

const extractBearer = (req) => {
  const header = req.get('authorization');
  if (!header) return null;
  const [scheme, token] = header.split(' ');
  if (scheme !== 'Bearer' || !token) {
    throw new AuthError(401, 'malformed_authorization', 'Malformed Authorization header');
  }
  return token;
};

// Maps Firebase Admin error codes to HTTP semantics.
// Anything unexpected (e.g. Firebase unreachable during the revocation check)
// fails CLOSED with 503 — never fall back to "allow".
const toAuthError = (error) => {
  switch (error.code) {
    case 'auth/id-token-expired':
      return new AuthError(401, 'token_expired', 'Token expired');
    case 'auth/id-token-revoked':
      return new AuthError(401, 'token_revoked', 'Session revoked');
    case 'auth/user-disabled':
      return new AuthError(403, 'user_disabled', 'Account disabled');
    case 'auth/argument-error':
    case 'auth/invalid-id-token':
      return new AuthError(401, 'invalid_token', 'Invalid token');
    default:
      console.error('❌ Token verification dependency failure:', error.code, error.message);
      return new AuthError(503, 'auth_unavailable', 'Authentication temporarily unavailable');
  }
};

/**
 * Verifies a Firebase ID token and returns the decoded claims.
 * Throws AuthError on any failure.
 */
const verifyToken = async (token) => {
  const key = hashToken(token);
  const cached = cacheGet(key);
  if (cached) return cached;

  let decoded;
  try {
    decoded = await auth.verifyIdToken(token, config.firebase.checkRevoked);
  } catch (error) {
    throw toAuthError(error);
  }

  const provider = decoded.firebase?.sign_in_provider;
  if (!ALLOWED_PROVIDERS.has(provider)) {
    // Blocks anonymous / custom-token sign-ins even if someone enables them
    // in the console by mistake.
    throw new AuthError(403, 'provider_not_allowed', 'Sign-in method not allowed');
  }
  if (provider === 'password' && config.firebase.requireVerifiedEmail && !decoded.email_verified) {
    throw new AuthError(403, 'email_not_verified', 'Email address not verified');
  }

  cacheSet(key, decoded);
  return decoded;
};

/**
 * Express middleware: requires a valid Firebase ID token.
 * Sets req.identity = decoded token claims.
 */
const requireFirebaseToken = async (req, res, next) => {
  try {
    const token = extractBearer(req);
    if (!token) {
      return res.status(401).json({ code: 'not_authenticated', message: 'Not authenticated' });
    }
    req.identity = await verifyToken(token);
    return next();
  } catch (error) {
    if (error instanceof AuthError) {
      return res.status(error.status).json({ code: error.code, message: error.message });
    }
    return next(error);
  }
};

module.exports = { verifyToken, extractBearer, requireFirebaseToken, AuthError };
