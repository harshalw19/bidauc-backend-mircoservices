'use strict';

const express = require('express');
const mongoose = require('mongoose');
const User = require('../models/User');
const { auth } = require('../config/firebase');
const { requireFirebaseToken } = require('../auth/tokenVerifier');
const { claimsMatch, syncClaims } = require('../auth/claims');
const { publishEvent } = require('../config/rabbitmq');

const router = express.Router();

// Sign-in (OTP, Google popup, email/password) now happens entirely between
// the browser and Firebase. This service only:
//   1. maps a Firebase UID → BidAuc domain user (Mongo _id + role)
//   2. keeps Firebase custom claims in sync with MongoDB
//   3. answers the gateway's /internal/verify calls (see routes/internal.js)
//
// Every route here verifies the Firebase ID token itself (cached), so
// auth-service never depends on gateway-injected headers.

const SELF_ASSIGNABLE_ROLES = ['seeker', 'provider'];

const toPublicUser = (user) => {
  const obj = user.toObject();
  delete obj.__v;
  return obj;
};

const userEventPayload = (user) => ({
  _id: user._id,
  name: user.name,
  phone: user.phone,
  email: user.email,
  role: user.role,
  profilePhoto: user.profilePhoto || '',
  address: user.address || '',
  bio: user.bio || '',
  skills: user.skills || [],
  createdAt: user.createdAt
});

// ─── POST /api/auth/session ──────────────────────────────
// Called by the frontend right after any Firebase sign-in (and on page load).
// Returns the BidAuc profile, or isNewUser=true → frontend shows RoleSelection.
// Also self-heals claims drift (DB is source of truth).
router.post('/session', requireFirebaseToken, async (req, res, next) => {
  try {
    const { uid, phone_number: phone, email, name } = req.identity;
    const user = await User.findOne({ firebaseUid: uid });

    if (!user) {
      return res.json({
        isNewUser: true,
        // Pre-fill hints for the registration form (from the verified token)
        identity: { phone: phone || null, email: email || null, name: name || '' }
      });
    }

    let claimsUpdated = false;
    if (!claimsMatch(req.identity, user)) {
      await syncClaims(user);
      claimsUpdated = true;
    }

    return res.json({ isNewUser: false, claimsUpdated, user: toPublicUser(user) });
  } catch (error) {
    return next(error);
  }
});

// ─── POST /api/auth/register ─────────────────────────────
// Body: { name, role }. Phone/email come ONLY from the verified token.
// (The old endpoint accepted `phone` from the body → anyone could register
//  an account against someone else's number without an OTP.)
router.post('/register', requireFirebaseToken, async (req, res, next) => {
  try {
    const { uid, phone_number: phone, email, email_verified: emailVerified } = req.identity;
    const provider = req.identity.firebase.sign_in_provider;
    const name = typeof req.body.name === 'string' ? req.body.name.trim() : '';
    const { role } = req.body;

    if (!name || name.length > 100) {
      return res.status(400).json({ message: 'Name is required (max 100 characters)' });
    }
    if (!SELF_ASSIGNABLE_ROLES.includes(role)) {
      return res.status(400).json({ message: 'Role must be seeker or provider' });
    }
    if (await User.exists({ firebaseUid: uid })) {
      return res.status(409).json({ message: 'User already registered' });
    }

    let user;
    try {
      user = await User.create({
        firebaseUid: uid,
        name,
        role,
        phone: phone || undefined,
        // Store only verified emails — an unverified email is just a claim
        email: email && emailVerified ? email : undefined,
        signInProvider: provider
      });
    } catch (error) {
      if (error.code === 11000) {
        // Same phone/email already bound to a different Firebase account.
        // Fix at the source: enable "one account per email" in Firebase and
        // link providers client-side (linkWithCredential).
        return res.status(409).json({ message: 'Phone or email already linked to another account' });
      }
      throw error;
    }

    // If this fails the user still exists in Mongo; /session will self-heal
    // the claims on the next call, so we don't roll back.
    let claimsUpdated = false;
    try {
      await syncClaims(user);
      claimsUpdated = true;
    } catch (error) {
      console.error(`❌ setCustomUserClaims failed for ${user._id}:`, error.message);
    }

    publishEvent('user.registered', userEventPayload(user));

    return res.status(201).json({ user: toPublicUser(user), claimsUpdated });
  } catch (error) {
    return next(error);
  }
});

// ─── GET /api/auth/me ────────────────────────────────────
router.get('/me', requireFirebaseToken, async (req, res, next) => {
  try {
    const user = await User.findOne({ firebaseUid: req.identity.uid });
    if (!user) return res.status(404).json({ code: 'not_registered', message: 'Registration incomplete' });
    return res.json({ user: toPublicUser(user) });
  } catch (error) {
    return next(error);
  }
});

// ─── POST /api/auth/sessions/revoke ──────────────────────
// "Sign out of all devices". Refresh tokens die immediately; already-issued
// ID tokens are rejected once the gateway's verify cache entry expires
// (≤ AUTH_VERIFY_CACHE_TTL_MS) because checkRevoked=true.
// Plain logout is client-side only: firebase.auth().signOut().
router.post('/sessions/revoke', requireFirebaseToken, async (req, res, next) => {
  try {
    await auth.revokeRefreshTokens(req.identity.uid);
    return res.json({ message: 'All sessions revoked' });
  } catch (error) {
    return next(error);
  }
});

// ─── PATCH /api/auth/users/:userId/role (admin only) ─────
// Authorization uses the DB role (source of truth), not the token claim.
router.patch('/users/:userId/role', requireFirebaseToken, async (req, res, next) => {
  try {
    const caller = await User.findOne({ firebaseUid: req.identity.uid });
    if (!caller || caller.role !== 'admin') {
      return res.status(403).json({ message: 'Admin only' });
    }

    const { userId } = req.params;
    const { role } = req.body;
    if (!mongoose.isValidObjectId(userId)) {
      return res.status(400).json({ message: 'Invalid userId' });
    }
    if (!['seeker', 'provider', 'admin'].includes(role)) {
      return res.status(400).json({ message: 'Invalid role' });
    }

    const user = await User.findByIdAndUpdate(userId, { role }, { new: true });
    if (!user) return res.status(404).json({ message: 'User not found' });

    // DB first, then cache. Revoke so the old role can't be used for up to
    // an hour on an existing ID token.
    await syncClaims(user);
    await auth.revokeRefreshTokens(user.firebaseUid);

    publishEvent('user.updated', userEventPayload(user));
    console.log(`🔐 AUDIT role_change target=${user._id} role=${role} by=${caller._id}`);

    return res.json({ user: toPublicUser(user) });
  } catch (error) {
    return next(error);
  }
});

module.exports = router;
