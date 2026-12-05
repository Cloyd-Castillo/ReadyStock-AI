const { test, beforeEach, afterEach } = require('node:test');
const assert = require('node:assert/strict');
const { openDatabase } = require('../src/db');
const { createApp } = require('../src/app');

let db;
let server;
let base;
let clock;

const START = '2026-12-05T12:00:00.000Z';
const DAY = 24 * 60 * 60 * 1000;

beforeEach(async () => {
  clock = new Date(START);
  db = openDatabase(':memory:');
  const { app } = createApp({ db, now: () => clock, apiKey: 'legacy-key' });
  server = await new Promise((resolve) => {
    const s = app.listen(0, '127.0.0.1', () => resolve(s));
  });
  base = `http://127.0.0.1:${server.address().port}`;
});

afterEach(() => {
  server.close();
  db.close();
});

async function call(method, path, body, token) {
  const headers = {};
  if (token) headers.authorization = `Bearer ${token}`;
  const init = { method, headers };
  if (body !== undefined) {
    headers['content-type'] = 'application/json';
    init.body = typeof body === 'string' ? body : JSON.stringify(body);
  }
  const res = await fetch(`${base}${path}`, init);
  const text = await res.text();
  return { status: res.status, body: text ? JSON.parse(text) : null, headers: res.headers };
}

async function register(email = 'ana@example.com', name = 'Ana', password = 'correct horse') {
  const res = await call('POST', '/api/auth/register', { email, name, password });
  assert.equal(res.status, 201, JSON.stringify(res.body));
  return res.body.token;
}

/** Two signed-in members of one household. */
async function family() {
  const ana = await register('ana@example.com', 'Ana');
  const ben = await register('ben@example.com', 'Ben');
  const created = await call('POST', '/api/households', { name: 'Dela Cruz' }, ana);
  const joined = await call('POST', '/api/households/join', { invite_code: created.body.household.invite_code }, ben);
  assert.equal(joined.status, 200);
  return { ana, ben, code: created.body.household.invite_code };
}

const uid = (n) => n.toString(16).padStart(32, '0');

function supply(n, name, { updated = START, deleted = null, ...data } = {}) {
  return {
    uid: uid(n),
    updated_at: updated,
    deleted_at: deleted,
    data: {
      name,
      category: 'Food',
      unit: 'Bottles',
      priority: 'Essential',
      icon: 'water',
      min_stock: null,
      per_person_daily: 1,
      expiry_date: null,
      notes: '',
      ...data,
    },
  };
}

function event(n, supplyN, { type = 'added', amount = 1, source = 'adjust', at = START } = {}) {
  return {
    uid: uid(n),
    supply_uid: uid(supplyN),
    supply_name: 'Water',
    type,
    amount,
    unit: 'Bottles',
    source,
    created_at: at,
  };
}

const sync = (token, body) => call('POST', '/api/sync', { cursor: 0, ...body }, token);

// ---- accounts ----------------------------------------------------------------

test('register signs in and never stores the password', async () => {
  const res = await call('POST', '/api/auth/register', {
    email: '  Ana@Example.COM ',
    name: ' Ana  Reyes ',
    password: 'correct horse',
  });
  assert.equal(res.status, 201);
  assert.match(res.body.token, /^[A-Za-z0-9_-]{43}$/);
  assert.deepEqual(res.body.user, { id: 1, email: 'ana@example.com', name: 'Ana Reyes' });
  assert.equal(res.body.household, null);
  assert.equal(res.body.expires_at, new Date(Date.parse(START) + 30 * DAY).toISOString());

  const row = db.prepare('SELECT password_hash FROM users').get();
  assert.match(row.password_hash, /^scrypt\$16384\$8\$1\$[0-9a-f]{32}\$[0-9a-f]{128}$/);
  assert.ok(!row.password_hash.includes('correct horse'));
  const session = db.prepare('SELECT token_hash FROM sessions').get();
  assert.notEqual(session.token_hash, res.body.token);
});

test('register rejects bad input and duplicate emails', async () => {
  const bad = await call('POST', '/api/auth/register', { email: 'nope', name: '', password: 'short' });
  assert.equal(bad.status, 400);
  assert.deepEqual(Object.keys(bad.body.details).sort(), ['email', 'name', 'password']);

  await register('ana@example.com');
  const dup = await call('POST', '/api/auth/register', {
    email: 'ANA@example.com',
    name: 'Other',
    password: 'another pass',
  });
  assert.equal(dup.status, 409);
  assert.equal(dup.body.error, 'An account with this email already exists');
});

test('login: right password works, wrong password and unknown email look the same', async () => {
  await register('ana@example.com', 'Ana', 'correct horse');
  const ok = await call('POST', '/api/auth/login', { email: 'ANA@example.com', password: 'correct horse' });
  assert.equal(ok.status, 200);
  assert.equal(ok.body.user.email, 'ana@example.com');

  const wrong = await call('POST', '/api/auth/login', { email: 'ana@example.com', password: 'wrong horse' });
  const unknown = await call('POST', '/api/auth/login', { email: 'zed@example.com', password: 'wrong horse' });
  assert.equal(wrong.status, 401);
  assert.deepEqual(unknown, { ...unknown, status: 401, body: wrong.body });

  const empty = await call('POST', '/api/auth/login', { email: 'ana@example.com' });
  assert.equal(empty.status, 400);
});

test('me needs a valid token; logout ends the session', async () => {
  const token = await register();
  const me = await call('GET', '/api/auth/me', undefined, token);
  assert.equal(me.status, 200);
  assert.deepEqual(me.body, { user: { id: 1, email: 'ana@example.com', name: 'Ana' }, household: null });

  assert.equal((await call('GET', '/api/auth/me')).status, 401);
  assert.equal((await call('GET', '/api/auth/me', undefined, 'x'.repeat(43))).status, 401);
  assert.equal((await call('GET', '/api/auth/me', undefined, 'not a token!')).status, 401);

  assert.equal((await call('POST', '/api/auth/logout', undefined, token)).status, 204);
  assert.equal((await call('GET', '/api/auth/me', undefined, token)).status, 401);
});

test('sessions expire after 30 days', async () => {
  const token = await register();
  clock = new Date(Date.parse(START) + 30 * DAY - 1000);
  assert.equal((await call('GET', '/api/auth/me', undefined, token)).status, 200);
  clock = new Date(Date.parse(START) + 30 * DAY);
  assert.equal((await call('GET', '/api/auth/me', undefined, token)).status, 401);
});

test('too many failed logins for one email are blocked for a while', async () => {
  await register('ana@example.com', 'Ana', 'correct horse');
  for (let i = 0; i < 10; i += 1) {
    const res = await call('POST', '/api/auth/login', { email: 'ana@example.com', password: `wrong ${i}` });
    assert.equal(res.status, 401);
  }
  const blocked = await call('POST', '/api/auth/login', { email: 'ana@example.com', password: 'correct horse' });
  assert.equal(blocked.status, 429);
  assert.equal(blocked.headers.get('retry-after'), '900');

  clock = new Date(Date.parse(START) + 15 * 60 * 1000);
  const later = await call('POST', '/api/auth/login', { email: 'ana@example.com', password: 'correct horse' });
  assert.equal(later.status, 200);
});

test('account responses are not cached and do not need the legacy API key', async () => {
  const res = await call('POST', '/api/auth/register', {
    email: 'ana@example.com',
    name: 'Ana',
    password: 'correct horse',
  });
  assert.equal(res.status, 201);
  assert.equal(res.headers.get('cache-control'), 'no-store');
  assert.equal(res.headers.get('x-content-type-options'), 'nosniff');
  // The old single-user API still needs its key.
  assert.equal((await call('GET', '/api/supplies')).status, 401);
});

// ---- households ---------------------------------------------------------------

test('create a household and join it with the invite code', async () => {
  const ana = await register('ana@example.com', 'Ana');
  const created = await call('POST', '/api/households', { name: 'Dela Cruz' }, ana);
  assert.equal(created.status, 201);
  const { household } = created.body;
  assert.match(household.invite_code, /^[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{6}$/);
  assert.equal(household.role, 'owner');

  const ben = await register('ben@example.com', 'Ben');
  const typed = household.invite_code.toLowerCase().replace(/^(...)/, '$1 ');
  const joined = await call('POST', '/api/households/join', { invite_code: typed }, ben);
  assert.equal(joined.status, 200);
  assert.equal(joined.body.household.id, household.id);
  assert.equal(joined.body.household.role, 'member');
  assert.deepEqual(joined.body.household.members, [
    { name: 'Ana', role: 'owner' },
    { name: 'Ben', role: 'member' },
  ]);

  const me = await call('GET', '/api/auth/me', undefined, ana);
  assert.equal(me.body.household.members.length, 2);
  // Members see names only, never each other's emails.
  assert.ok(!JSON.stringify(me.body.household).includes('@'));
});

test('household rules: one at a time, valid codes only, sign-in required', async () => {
  const ana = await register();
  assert.equal((await call('POST', '/api/households', { name: 'Home' })).status, 401);
  assert.equal((await call('POST', '/api/households', { name: '' }, ana)).status, 400);
  await call('POST', '/api/households', { name: 'Home' }, ana);
  assert.equal((await call('POST', '/api/households', { name: 'Second' }, ana)).status, 409);

  const ben = await register('ben@example.com', 'Ben');
  assert.equal((await call('POST', '/api/households/join', { invite_code: 'AB' }, ben)).status, 400);
  const missing = await call('POST', '/api/households/join', { invite_code: 'ZZZZZZ' }, ben);
  assert.equal(missing.status, 404);
  assert.equal((await call('POST', '/api/households/leave', undefined, ben)).status, 409);
});

test('guessing invite codes is rate limited', async () => {
  const ben = await register('ben@example.com', 'Ben');
  for (let i = 0; i < 10; i += 1) {
    await call('POST', '/api/households/join', { invite_code: 'ZZZZZZ' }, ben);
  }
  const blocked = await call('POST', '/api/households/join', { invite_code: 'ZZZZZZ' }, ben);
  assert.equal(blocked.status, 429);
});

test('leaving: the owner role passes on; the last member deletes the shared data', async () => {
  const { ana, ben } = await family();
  await sync(ana, { supplies: [supply(1, 'Water')], history: [event(2, 1)] });

  assert.equal((await call('POST', '/api/households/leave', undefined, ana)).status, 204);
  const benMe = await call('GET', '/api/auth/me', undefined, ben);
  assert.deepEqual(benMe.body.household.members, [{ name: 'Ben', role: 'owner' }]);
  assert.equal((await call('GET', '/api/auth/me', undefined, ana)).body.household, null);

  await call('POST', '/api/households/leave', undefined, ben);
  assert.equal(db.prepare('SELECT COUNT(*) AS n FROM households').get().n, 0);
  assert.equal(db.prepare('SELECT COUNT(*) AS n FROM sync_supplies').get().n, 0);
  assert.equal(db.prepare('SELECT COUNT(*) AS n FROM sync_history').get().n, 0);
});

// ---- sync ---------------------------------------------------------------------

test('sync needs a sign-in and a household', async () => {
  assert.equal((await call('POST', '/api/sync', { cursor: 0 })).status, 401);
  const ana = await register();
  const res = await sync(ana, {});
  assert.equal(res.status, 409);
  assert.equal(res.body.error, 'Join or create a household first');
});

test("one member's changes reach the other", async () => {
  const { ana, ben } = await family();
  const pushed = await sync(ana, {
    supplies: [supply(1, 'Water')],
    history: [event(2, 1, { amount: 6, source: 'create' }), event(3, 1, { type: 'used', amount: 2 })],
  });
  assert.equal(pushed.status, 200);
  assert.equal(pushed.body.has_more, false);

  const pulled = await sync(ben, {});
  assert.equal(pulled.body.supplies.length, 1);
  assert.deepEqual(pulled.body.supplies[0], supply(1, 'Water'));
  assert.deepEqual(
    pulled.body.history.map((h) => [h.type, h.amount, h.source]),
    [['added', 6, 'create'], ['used', 2, 'adjust']]
  );

  // Nothing new after the cursor.
  const again = await sync(ben, { cursor: pulled.body.cursor });
  assert.deepEqual([again.body.supplies, again.body.history], [[], []]);
});

test('events are stored once even when sent twice', async () => {
  const { ana, ben } = await family();
  await sync(ana, { supplies: [supply(1, 'Water')], history: [event(2, 1)] });
  await sync(ben, { history: [event(2, 1)] });
  assert.equal(db.prepare('SELECT COUNT(*) AS n FROM sync_history').get().n, 1);
});

test('supply details: the newest edit wins and older ones get the newer back', async () => {
  const { ana, ben } = await family();
  await sync(ana, { supplies: [supply(1, 'Water', { notes: 'v1', updated: '2026-12-05T10:00:00.000Z' })] });
  const newer = await sync(ben, {
    supplies: [supply(1, 'Water', { notes: 'v2', updated: '2026-12-05T11:00:00.000Z' })],
  });
  assert.equal(newer.status, 200);

  // Ana edits offline with an older time: the server keeps v2 and tells her.
  const older = await sync(ana, {
    cursor: 9999,
    supplies: [supply(1, 'Water', { notes: 'old', updated: '2026-12-05T10:30:00.000Z' })],
  });
  assert.equal(older.body.supplies.length, 1);
  assert.equal(older.body.supplies[0].data.notes, 'v2');
});

test('a delete is final', async () => {
  const { ana, ben } = await family();
  await sync(ana, { supplies: [supply(1, 'Water', { updated: '2026-12-05T10:00:00.000Z' })] });
  await sync(ben, {
    supplies: [supply(1, 'Water', { updated: '2026-12-05T10:05:00.000Z', deleted: '2026-12-05T10:05:00.000Z' })],
  });
  const late = await sync(ana, {
    cursor: 9999,
    supplies: [supply(1, 'Water', { notes: 'edited', updated: '2026-12-05T11:00:00.000Z' })],
  });
  assert.equal(late.body.supplies[0].deleted_at, '2026-12-05T10:05:00.000Z');
});

test('the same supply name from two members becomes one supply', async () => {
  const { ana, ben } = await family();
  await sync(ana, { supplies: [supply(1, 'Water')], history: [event(10, 1, { amount: 4 })] });
  const res = await sync(ben, {
    supplies: [supply(2, 'water')],
    history: [event(11, 2, { amount: 3 })],
  });

  assert.deepEqual(res.body.aliases, [{ uid: uid(2), target_uid: uid(1) }]);
  const water2 = res.body.supplies.find((s) => s.uid === uid(2));
  assert.ok(water2.deleted_at, 'the duplicate is marked deleted');
  const benEvent = res.body.history.find((h) => h.uid === uid(11));
  assert.equal(benEvent.supply_uid, uid(1), 'its events move to the first supply');

  // Later events for the old uid go to the first supply too.
  await sync(ben, { history: [event(12, 2, { type: 'used' })] });
  const row = db.prepare('SELECT supply_uid FROM sync_history WHERE uid = ?').get(uid(12));
  assert.equal(row.supply_uid, uid(1));

  // A late edit of the merged supply just repeats the alias.
  const late = await sync(ben, { cursor: 9999, supplies: [supply(2, 'water', { updated: '2026-12-06T00:00:00.000Z' })] });
  assert.deepEqual(late.body.aliases, [{ uid: uid(2), target_uid: uid(1) }]);
});

test('households never see each other', async () => {
  const { ana } = await family();
  const cat = await register('cat@example.com', 'Cat');
  await call('POST', '/api/households', { name: 'Santos' }, cat);

  await sync(ana, { supplies: [supply(1, 'Water')], history: [event(2, 1)] });
  // Same uids in another household are separate rows.
  await sync(cat, { supplies: [supply(1, 'Rice', { notes: 'cat' })] });

  const catView = await sync(cat, {});
  assert.deepEqual(catView.body.supplies.map((s) => s.data.name), ['Rice']);
  assert.deepEqual(catView.body.history, []);
  const anaView = await sync(ana, {});
  assert.deepEqual(anaView.body.supplies.map((s) => s.data.name), ['Water']);
});

test('shopping items sync with the newest change winning', async () => {
  const { ana, ben } = await family();
  const item = (checked, updated, deleted = null) => ({
    uid: uid(50),
    updated_at: updated,
    deleted_at: deleted,
    data: { name: 'Batteries', quantity: 4, checked, supply_uid: null },
  });
  await sync(ana, { shopping: [item(false, '2026-12-05T10:00:00.000Z')] });
  await sync(ben, { shopping: [item(true, '2026-12-05T10:01:00.000Z')] });
  const view = await sync(ana, {});
  assert.equal(view.body.shopping.length, 1);
  assert.equal(view.body.shopping[0].data.checked, true);

  const bad = await sync(ana, { shopping: [{ ...item(true, START), data: { checked: true } }] });
  assert.equal(bad.status, 400, 'a manual item needs a name');
});

test('times too far in the future count as now', async () => {
  const { ana } = await family();
  await sync(ana, { supplies: [supply(1, 'Water', { updated: '2099-01-01T00:00:00.000Z' })] });
  const row = db.prepare('SELECT updated_at FROM sync_supplies').get();
  assert.equal(row.updated_at, START);
});

test('large changes come in pages', async () => {
  const { ana, ben } = await family();
  await sync(ana, { supplies: [supply(1, 'Water')] });
  for (let batch = 0; batch < 3; batch += 1) {
    const history = Array.from({ length: 200 }, (_, i) => event(1000 + batch * 200 + i, 1));
    assert.equal((await sync(ana, { history })).status, 200);
  }

  const first = await sync(ben, {});
  assert.equal(first.body.has_more, true);
  assert.equal(first.body.supplies.length + first.body.history.length, 500);
  const second = await sync(ben, { cursor: first.body.cursor });
  assert.equal(second.body.has_more, false);
  assert.equal(second.body.history.length, 101);
  const uids = new Set([...first.body.history, ...second.body.history].map((h) => h.uid));
  assert.equal(uids.size, 600);
});

test('sync rejects bad items and too many at once', async () => {
  const { ana } = await family();
  const bad = await sync(ana, {
    cursor: -1,
    supplies: [{ ...supply(1, 'Water'), uid: 'XYZ' }],
    history: [{ ...event(2, 1), type: 'stolen' }],
  });
  assert.equal(bad.status, 400);
  assert.deepEqual(Object.keys(bad.body.details).sort(), ['cursor', 'history[0]', 'supplies[0]']);

  const tooMany = await sync(ana, { supplies: Array.from({ length: 101 }, (_, i) => supply(i + 1, `S${i}`)) });
  assert.equal(tooMany.status, 400);
  assert.match(tooMany.body.details.supplies, /At most 100/);

  assert.equal((await call('POST', '/api/sync', '[1]', ana)).status, 400);
});
