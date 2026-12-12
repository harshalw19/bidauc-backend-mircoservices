'use strict';

const { initializeApp, cert, applicationDefault } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const config = require('./index');

// Credential resolution order:
//   1. Emulator  -> no credentials needed (FIREBASE_AUTH_EMULATOR_HOST is read
//                   by the Admin SDK itself)
//   2. FIREBASE_SERVICE_ACCOUNT (raw JSON or base64 JSON) from Secrets Manager
//   3. applicationDefault() -> GOOGLE_APPLICATION_CREDENTIALS file or
//                   Workload Identity Federation (keyless, preferred long term)
const parseServiceAccount = (value) => {
  const text = value.trim().startsWith('{')
    ? value
    : Buffer.from(value, 'base64').toString('utf8');
  return JSON.parse(text);
};

const buildOptions = () => {
  const { projectId, serviceAccount, emulatorHost } = config.firebase;

  if (emulatorHost) {
    console.log(`🧪 Firebase Auth emulator: ${emulatorHost} (project ${projectId})`);
    return { projectId };
  }
  if (serviceAccount) {
    return { projectId, credential: cert(parseServiceAccount(serviceAccount)) };
  }
  return { projectId, credential: applicationDefault() };
};

const app = initializeApp(buildOptions());
const auth = getAuth(app);

module.exports = { auth };
