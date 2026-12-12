'use strict';

const { auth } = require('../config/firebase');

// Custom claims are a CACHE of what MongoDB says. MongoDB is the source of
// truth; these helpers keep the cache in step.
//
// Claims budget: Firebase caps custom claims at 1000 bytes, and they ride in
// every ID token → keep them to the two fields the gateway needs.
const claimsFor = (user) => ({
  userId: user._id.toString(),
  role: user.role
});

const claimsMatch = (decodedToken, user) =>
  decodedToken.userId === user._id.toString() && decodedToken.role === user.role;

/**
 * Writes claims to Firebase. Note: an already-issued ID token keeps its old
 * claims until it is refreshed — callers tell the client to call
 * getIdToken(true) (claimsUpdated: true in the response).
 */
const syncClaims = async (user) => {
  await auth.setCustomUserClaims(user.firebaseUid, claimsFor(user));
};

module.exports = { claimsFor, claimsMatch, syncClaims };
