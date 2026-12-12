'use strict';

// Unit tests for the token verifier. Firebase is stubbed through the require
// cache, so these run in the Jenkins "Unit Test" stage with no network.

process.env.FIREBASE_PROJECT_ID = 'demo-bidauc';
process.env.AUTH_VERIFY_CACHE_TTL_MS = '60000';

const test = require('node:test');
const assert = require('node:assert/strict');
const path = require('path');

const calls = [];
let nextResult;
const firebasePath = path.join(__dirname, '../src/config/firebase.js');
require.cache[firebasePath] = {
  id: firebasePath,
  filename: firebasePath,
  loaded: true,
  exports: {
    auth: {
      verifyIdToken: async (token, checkRevoked) => {
        calls.push({ token, checkRevoked });
        if (nextResult instanceof Error) throw nextResult;
        return nextResult;
      }
    }
  }
};

const { verifyToken, AuthError } = require('../src/auth/tokenVerifier');

const decoded = (overrides = {}) => ({
  uid: 'uid-1',
  exp: Math.floor(Date.now() / 1000) + 3600,
  firebase: { sign_in_provider: 'phone' },
  ...overrides
});

const firebaseError = (code) => Object.assign(new Error(code), { code });

test('valid token is verified with checkRevoked and then served from cache', async () => {
  calls.length = 0;
  nextResult = decoded();
  const first = await verifyToken('token-a');
  const second = await verifyToken('token-a');
  assert.equal(first.uid, 'uid-1');
  assert.equal(second.uid, 'uid-1');
  assert.equal(calls.length, 1, 'second call must hit the cache');
  assert.equal(calls[0].checkRevoked, true);
});

test('expired token → 401 token_expired', async () => {
  nextResult = firebaseError('auth/id-token-expired');
  await assert.rejects(verifyToken('token-expired'), (e) =>
    e instanceof AuthError && e.status === 401 && e.code === 'token_expired');
});

test('revoked token → 401 token_revoked', async () => {
  nextResult = firebaseError('auth/id-token-revoked');
  await assert.rejects(verifyToken('token-revoked'), (e) => e.status === 401 && e.code === 'token_revoked');
});

test('Firebase unreachable → fails closed with 503', async () => {
  nextResult = firebaseError('app/network-error');
  await assert.rejects(verifyToken('token-net'), (e) => e.status === 503);
});

test('anonymous / custom-token sign-in providers are rejected', async () => {
  nextResult = decoded({ firebase: { sign_in_provider: 'anonymous' } });
  await assert.rejects(verifyToken('token-anon'), (e) => e.status === 403 && e.code === 'provider_not_allowed');
});

test('email/password user with unverified email is rejected', async () => {
  nextResult = decoded({ firebase: { sign_in_provider: 'password' }, email_verified: false });
  await assert.rejects(verifyToken('token-unverified'), (e) => e.code === 'email_not_verified');
});

test('cache entry never outlives the token itself', async () => {
  calls.length = 0;
  nextResult = decoded({ exp: Math.floor(Date.now() / 1000) - 1 });
  await verifyToken('token-just-expired');
  await verifyToken('token-just-expired');
  assert.equal(calls.length, 2, 'already-expired exp must not be cached');
});
