'use strict';

// ─── Authentication: gateway-asserted identity ────────────
// Firebase ID tokens are verified ONCE, at the API gateway (Nginx
// auth_request → auth-service /internal/verify). The gateway then sets
// X-User-Id / X-User-Role / X-Firebase-Uid on the proxied request and strips
// any client-supplied copies of those headers.
//
// This service may trust the headers ONLY because:
//   1. its port is not published (docker-compose) / it has no Ingress (EKS)
//   2. a NetworkPolicy admits traffic from the gateway and peer services only
// If either stops being true, this middleware becomes an auth bypass.
//
// Authorization (who may do what) stays in the route handlers.

const requireAuth = (req, res, next) => {
  const userId = req.get('x-user-id');
  const role = req.get('x-user-role');
  const firebaseUid = req.get('x-firebase-uid');

  if (!userId || !role) {
    if (firebaseUid) {
      // Signed in with Firebase but /api/auth/register not finished (or the
      // client hasn't refreshed its token since claims were set).
      return res.status(403).json({ code: 'registration_incomplete', message: 'Complete registration first' });
    }
    return res.status(401).json({ code: 'not_authenticated', message: 'Not authenticated' });
  }

  req.user = { _id: userId, role, firebaseUid };
  return next();
};

module.exports = requireAuth;
