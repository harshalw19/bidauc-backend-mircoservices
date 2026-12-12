'use strict';

// Break-glass / bootstrap tool: promote the first admin (there is no admin to
// call PATCH /api/auth/users/:id/role yet). Runs inside the auth-service pod
// so it reuses the same secrets and network path:
//
//   kubectl -n bidauc exec deploy/auth-service -- \
//     node src/scripts/set-role.js <mongoUserId> admin
//   docker compose exec auth-service node src/scripts/set-role.js <id> admin

require('dotenv').config();
const mongoose = require('mongoose');
const connectDatabase = require('../config/database');
const User = require('../models/User');
const { syncClaims } = require('../auth/claims');
const { auth } = require('../config/firebase');

const [userId, role] = process.argv.slice(2);

const main = async () => {
  if (!mongoose.isValidObjectId(userId) || !['seeker', 'provider', 'admin'].includes(role)) {
    console.error('Usage: node src/scripts/set-role.js <mongoUserId> <seeker|provider|admin>');
    process.exit(2);
  }
  await connectDatabase();
  const user = await User.findByIdAndUpdate(userId, { role }, { new: true });
  if (!user) throw new Error(`User ${userId} not found`);
  await syncClaims(user);
  await auth.revokeRefreshTokens(user.firebaseUid);
  console.log(`🔐 AUDIT role_change target=${user._id} role=${role} by=cli`);
  await mongoose.disconnect();
};

main().catch((error) => {
  console.error('❌', error.message);
  process.exit(1);
});
