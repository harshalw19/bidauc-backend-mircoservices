'use strict';

const mongoose = require('mongoose');

// Identity (who you are, how you sign in) is owned by Firebase.
// This document owns the *domain* identity: the Mongo _id that every other
// service stores as seekerId / providerId, and the role (source of truth;
// Firebase custom claims are a synced cache of it).
const userSchema = new mongoose.Schema({
  firebaseUid: {
    type: String,
    required: true,
    unique: true,
    index: true
  },
  name: {
    type: String,
    required: true,
    trim: true
  },
  // Taken from the verified ID token, never from the request body.
  // sparse: Google / email users may have no phone, phone users no email.
  phone: {
    type: String,
    unique: true,
    sparse: true
  },
  email: {
    type: String,
    lowercase: true,
    unique: true,
    sparse: true
  },
  signInProvider: {
    type: String,
    enum: ['phone', 'google.com', 'password'],
    required: true
  },
  role: {
    type: String,
    enum: ['seeker', 'provider', 'admin'],
    required: true
  },
  profilePhoto: { type: String, default: '' },
  address: { type: String, default: '' },
  bio: { type: String, default: '' },
  skills: [{ type: String }]
}, { timestamps: true });

module.exports = mongoose.model('User', userSchema);
