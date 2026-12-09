const { HttpError } = require('../util');

/**
 * Small fixed-window rate limiter kept in memory (no extra npm package; the
 * plan allows none on the server). Enough for a single LAN server; it resets
 * when the server restarts.
 */
function createRateLimiter({ limit, windowMs, now = () => new Date() }) {
  const hits = new Map();

  function prune(time) {
    for (const [key, entry] of hits) {
      if (entry.resetAt <= time) {
        hits.delete(key);
      }
    }
  }

  /** Counts one attempt for [key]; throws 429 once the limit is passed. */
  function hit(key) {
    const time = now().getTime();
    if (hits.size > 10000) {
      prune(time);
    }
    let entry = hits.get(key);
    if (!entry || entry.resetAt <= time) {
      entry = { count: 0, resetAt: time + windowMs };
      hits.set(key, entry);
    }
    entry.count += 1;
    if (entry.count > limit) {
      const err = new HttpError(429, 'Too many attempts. Try again later.');
      err.retryAfterSeconds = Math.ceil((entry.resetAt - time) / 1000);
      throw err;
    }
  }

  /** Forgets [key], e.g. after a successful login. */
  function reset(key) {
    hits.delete(key);
  }

  return { hit, reset };
}

module.exports = { createRateLimiter };
