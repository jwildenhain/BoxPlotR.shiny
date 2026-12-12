'use strict';
// Loaded only by the isolated BoxPlotR Shiny Server copy.
const net = require('net');
const { performance } = require('perf_hooks');

exports.createLimiter = function (now = () => performance.now()) {
  const clients = new Map();
  return function admit(req) {
    const peer = req.socket.remoteAddress;
    // Apache appends its actual client to X-Forwarded-For. Never trust the
    // leftmost value supplied by the requester, or headers from non-loopback.
    const forwarded = String(req.headers['x-forwarded-for'] || '').split(',').pop().trim();
    const key = ['127.0.0.1', '::1', '::ffff:127.0.0.1'].includes(peer) && net.isIP(forwarded)
      ? forwarded : peer;
    const time = now();
    let bucket = clients.get(key);
    if (!bucket) {
      // Bound memory without allowing new identities to evict active limits.
      if (clients.size >= 10000) {
        for (const [ip, b] of clients) if (time - b.time >= 60000) clients.delete(ip);
        if (clients.size >= 10000) return false;
      }
      bucket = { tokens: 6, time };
      clients.set(key, bucket);
    }
    bucket.tokens = Math.min(6, bucket.tokens + (time - bucket.time) / 5000);
    bucket.time = time;
    if (bucket.tokens < 1) return false;
    bucket.tokens -= 1;
    return true;
  };
};
