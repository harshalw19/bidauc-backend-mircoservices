'use strict';

const mongoose = require('mongoose');

const userSchema = new mongoose.Schema({
  name: {
    type: String,
    required: true,
    trim: true
  },
  // Read model synced from auth-service events. _id === auth-service User._id.
  // Phone/email are optional: Google / email users have no phone and
  // phone users have no email. No credentials live here — Firebase owns them.
  phone: {
    type: String,
    unique: true,
    sparse: true,
    trim: true
  },
  email: {
    type: String,
    lowercase: true,
    unique: true,
    sparse: true
  },
  role: {
    type: String,
    enum: ['seeker', 'provider', 'admin'],
    required: true
  },
  profilePhoto: {
    type: String,
    default: ''
  },
  address: {
    type: String,
    default: ''
  },
  bio: {
    type: String,
    default: ''
  },
  skills: [{
    type: String
  }],
  createdAt: {
    type: Date,
    default: Date.now
  }
});

module.exports = mongoose.model('User', userSchema);
