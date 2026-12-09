const express = require('express');
const { HttpError } = require('../util');
const V = require('./validators');
const { createRateLimiter } = require('./rateLimit');
const { createAuthService } = require('./authService');
const { createHouseholdService } = require('./householdService');
const { createSyncService } = require('./syncService');

const MINUTE = 60 * 1000;
const BEARER = /^Bearer ([A-Za-z0-9_-]{20,100})$/;

/** Express 4 does not pass rejected promises to the error handler by itself. */
const wrap = (handler) => (req, res, next) => {
  Promise.resolve(handler(req, res, next)).catch(next);
};

/** Headers for every account and sync response (no helmet: no new packages). */
function securityHeaders(req, res, next) {
  res.set({
    'Cache-Control': 'no-store',
    'X-Content-Type-Options': 'nosniff',
    'X-Frame-Options': 'DENY',
    'Referrer-Policy': 'no-referrer',
  });
  next();
}

/**
 * Phase 3 routes: /api/auth, /api/households, /api/sync. They use their own
 * bearer-token login, so they are mounted before the optional API key check.
 */
function createFamilyRouter(db, { now = () => new Date() } = {}) {
  const auth = createAuthService(db, { now });
  const households = createHouseholdService(db, { now });
  const syncService = createSyncService(db, { now });

  const limits = {
    loginByIp: createRateLimiter({ limit: 20, windowMs: 15 * MINUTE, now }),
    loginByEmail: createRateLimiter({ limit: 10, windowMs: 15 * MINUTE, now }),
    register: createRateLimiter({ limit: 10, windowMs: 60 * MINUTE, now }),
    join: createRateLimiter({ limit: 10, windowMs: 15 * MINUTE, now }),
  };

  function requireAuth(req, res, next) {
    const match = BEARER.exec(req.get('authorization') || '');
    const user = match ? auth.userForToken(match[1]) : null;
    if (!user) return next(new HttpError(401, 'Please sign in again'));
    req.user = user;
    req.token = match[1];
    next();
  }

  const account = (user) => ({ user, household: households.getForUser(user.id) });

  // ---- /api/auth -------------------------------------------------------------
  const authRouter = express.Router();
  authRouter.post('/register', wrap(async (req, res) => {
    limits.register.hit(req.ip);
    const input = V.parseRegister(req.body);
    const session = await auth.register(input);
    res.status(201).json({ ...session, household: null });
  }));
  authRouter.post('/login', wrap(async (req, res) => {
    const input = V.parseLogin(req.body);
    limits.loginByIp.hit(req.ip);
    limits.loginByEmail.hit(input.email);
    const session = await auth.login(input);
    limits.loginByEmail.reset(input.email);
    res.json({ ...session, household: households.getForUser(session.user.id) });
  }));
  authRouter.post('/logout', requireAuth, (req, res) => {
    auth.logout(req.token);
    res.status(204).end();
  });
  authRouter.get('/me', requireAuth, (req, res) => {
    res.json(account(req.user));
  });

  // ---- /api/households -------------------------------------------------------
  const householdRouter = express.Router();
  householdRouter.use(requireAuth);
  householdRouter.post('/', (req, res) => {
    const name = V.parseHouseholdName(req.body);
    res.status(201).json({ household: households.create(req.user.id, name) });
  });
  householdRouter.post('/join', (req, res) => {
    limits.join.hit(`user:${req.user.id}`);
    const code = V.parseInviteCode(req.body);
    res.json({ household: households.join(req.user.id, code) });
  });
  householdRouter.post('/leave', (req, res) => {
    households.leave(req.user.id);
    res.status(204).end();
  });

  // ---- /api/sync -------------------------------------------------------------
  const syncRouter = express.Router();
  syncRouter.post('/', requireAuth, (req, res) => {
    const householdId = households.requireHouseholdId(req.user.id);
    const payload = V.parseSync(req.body);
    res.json(syncService.sync(householdId, req.user.id, payload));
  });

  const router = express.Router();
  router.use(['/auth', '/households', '/sync'], securityHeaders);
  router.use('/auth', authRouter);
  router.use('/households', householdRouter);
  router.use('/sync', syncRouter);
  // Tell the phone when it may try again; the app's error handler does the rest.
  router.use((err, req, res, next) => {
    if (err && err.retryAfterSeconds) res.set('Retry-After', String(err.retryAfterSeconds));
    next(err);
  });
  return router;
}

module.exports = { createFamilyRouter };
