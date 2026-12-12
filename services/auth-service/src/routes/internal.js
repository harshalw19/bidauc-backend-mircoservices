'use strict';

const express = require('express');
const { verifyToken, extractBearer, AuthError } = require('../auth/tokenVerifier');

const router = express.Router();

// ─── GET /internal/verify ────────────────────────────────
// Called by the Nginx gateway via `auth_request` for every /api/* request.
// NEVER exposed publicly: the gateway only proxies the /api/auth/ prefix to
// this service, and the K8s NetworkPolicy only admits the gateway here.
//
// Contract (Nginx auth_request only looks at the status code):
//   200, no X-User-* headers   → anonymous request (no Authorization header);
//                                 the downstream route decides if that is OK
//   200 + X-User-* headers     → authenticated; gateway injects these headers
//   401 / 403                  → gateway rejects the request
//   503                        → treated by Nginx as 500 → request fails closed
router.get('/verify', async (req, res) => {
  res.set('Cache-Control', 'no-store');
  try {
    const token = extractBearer(req);
    if (!token) return res.status(200).end();

    const decoded = await verifyToken(token);

    res.set('X-Firebase-Uid', decoded.uid);
    res.set('X-Auth-Provider', decoded.firebase.sign_in_provider);
    // userId / role exist only after /api/auth/register has set custom claims
    // AND the client has refreshed its token.
    if (decoded.userId) res.set('X-User-Id', decoded.userId);
    if (decoded.role) res.set('X-User-Role', decoded.role);

    return res.status(200).end();
  } catch (error) {
    if (error instanceof AuthError) {
      res.set('X-Auth-Error', error.code);
      return res.status(error.status).end();
    }
    console.error('❌ /internal/verify unexpected error:', error);
    return res.status(503).end();
  }
});

module.exports = router;
