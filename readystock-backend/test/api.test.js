const { test, before, after, beforeEach } = require('node:test');
const assert = require('node:assert/strict');
const { openDatabase } = require('../src/db');
const { createApp } = require('../src/app');

let db;
let server;
let base;
let clock;

async function call(method, path, body, headers = {}) {
  const init = { method, headers: { ...headers } };
  if (body !== undefined) {
    init.headers['content-type'] = 'application/json';
    init.body = typeof body === 'string' ? body : JSON.stringify(body);
  }
  const res = await fetch(`${base}${path}`, init);
  const text = await res.text();
  return { status: res.status, body: text ? JSON.parse(text) : null, headers: res.headers };
}

async function startServer(options = {}) {
  const database = openDatabase(':memory:');
  const { app } = createApp({ db: database, now: () => clock, ...options });
  const srv = await new Promise((resolve) => {
    const s = app.listen(0, '127.0.0.1', () => resolve(s));
  });
  return { database, srv, url: `http://127.0.0.1:${srv.address().port}` };
}

before(async () => {
  clock = new Date('2026-11-28T12:00:00.000Z');
  const started = await startServer();
  db = started.database;
  server = started.srv;
  base = started.url;
});

after(() => {
  server.close();
  db.close();
});

beforeEach(async () => {
  clock = new Date('2026-11-28T12:00:00.000Z');
  await call('POST', '/api/data/clear', { confirm: true });
  await call('PATCH', '/api/settings', { notifications_enabled: true, language: 'English' });
});

const rice = { name: 'Sack of rice', category: 'Food', quantity: 3, unit: 'Sacks', priority: 'Essential', min_stock: 1 };

test('health check', async () => {
  const res = await call('GET', '/api/health');
  assert.equal(res.status, 200);
  assert.equal(res.body.status, 'ok');
});

test('create supply returns derived fields and logs history', async () => {
  const res = await call('POST', '/api/supplies', rice);
  assert.equal(res.status, 201);
  assert.equal(res.body.id, 1);
  assert.equal(res.body.quantity_label, '3 Sacks');
  assert.equal(res.body.expiry_label, 'Exp: --');
  assert.equal(res.body.icon, 'rice');
  assert.equal(res.body.status, 'available');

  const history = await call('GET', '/api/history');
  assert.equal(history.body.total, 1);
  assert.equal(history.body.items[0].type, 'added');
  assert.equal(history.body.items[0].title, 'Added 3 Sacks of Sack of rice');
});

test('create accepts form-style string numbers and applies frontend defaults', async () => {
  const res = await call('POST', '/api/supplies', { name: '  Drinking   Water ', quantity: '5', min_stock: '', expiry_date: '2027-01-15' });
  assert.equal(res.status, 201);
  assert.equal(res.body.name, 'Drinking Water');
  assert.equal(res.body.category, 'Disaster Kit');
  assert.equal(res.body.unit, 'Supply');
  assert.equal(res.body.priority, 'Essential');
  assert.equal(res.body.min_stock, null);
  assert.equal(res.body.icon, 'water');
  assert.equal(res.body.expiry_label, 'Exp: Jan 2027');
  assert.equal(res.body.is_expired, false);
});

test('create validation errors', async () => {
  const cases = [
    [{}, 'name'],
    [{ name: 'X', quantity: 0 }, 'quantity'],
    [{ name: 'X', quantity: -2 }, 'quantity'],
    [{ name: 'X', quantity: 1.5 }, 'quantity'],
    [{ name: 'X', quantity: 'abc' }, 'quantity'],
    [{ name: 'X', quantity: 1000001 }, 'quantity'],
    [{ name: '   ', quantity: 1 }, 'name'],
    [{ name: 'a'.repeat(101), quantity: 1 }, 'name'],
    [{ name: 'X', quantity: 1, category: 'Weapons' }, 'category'],
    [{ name: 'X', quantity: 1, unit: 'Tons' }, 'unit'],
    [{ name: 'X', quantity: 1, priority: 'High' }, 'priority'],
    [{ name: 'X', quantity: 1, min_stock: -1 }, 'min_stock'],
    [{ name: 'X', quantity: 1, expiry_date: '2026-02-30' }, 'expiry_date'],
    [{ name: 'X', quantity: 1, expiry_date: '15/01/2027' }, 'expiry_date'],
    [{ name: 'X', quantity: 1, notes: 'n'.repeat(1001) }, 'notes'],
    [{ name: 'X', quantity: 1, icon: 'rocket' }, 'icon'],
  ];
  for (const [payload, field] of cases) {
    const res = await call('POST', '/api/supplies', payload);
    assert.equal(res.status, 400, JSON.stringify(payload));
    assert.ok(res.body.details[field], `${field} for ${JSON.stringify(payload)}`);
  }
  const list = await call('GET', '/api/supplies');
  assert.equal(list.body.count, 0);
});

test('malformed and non-object bodies are rejected', async () => {
  assert.equal((await call('POST', '/api/supplies', '{bad json')).status, 400);
  assert.equal((await call('POST', '/api/supplies', '[1,2]')).status, 400);
  assert.equal((await call('POST', '/api/supplies', '"text"')).status, 400);
});

test('duplicate names are rejected case-insensitively', async () => {
  await call('POST', '/api/supplies', rice);
  const dup = await call('POST', '/api/supplies', { ...rice, name: 'SACK OF RICE' });
  assert.equal(dup.status, 409);
  const other = await call('POST', '/api/supplies', { ...rice, name: 'Flour' });
  const rename = await call('PATCH', `/api/supplies/${other.body.id}`, { name: 'sack of rice' });
  assert.equal(rename.status, 409);
  const still = await call('GET', `/api/supplies/${other.body.id}`);
  assert.equal(still.body.name, 'Flour');
});

test('list supports search, category filter, status filter and escapes wildcards', async () => {
  await call('POST', '/api/supplies', rice);
  await call('POST', '/api/supplies', { name: 'First Aid Kit', category: 'Medical', quantity: 2, unit: 'Kits', priority: 'Important' });
  await call('POST', '/api/supplies', { name: '100% Cotton', category: 'Others', quantity: 1, unit: 'Pieces', priority: 'Others' });

  assert.equal((await call('GET', '/api/supplies')).body.count, 3);
  assert.equal((await call('GET', '/api/supplies?category=All')).body.count, 3);
  assert.deepEqual((await call('GET', '/api/supplies?category=Medical')).body.items.map((i) => i.name), ['First Aid Kit']);
  assert.deepEqual((await call('GET', '/api/supplies?search=RICE')).body.items.map((i) => i.name), ['Sack of rice']);
  assert.equal((await call('GET', '/api/supplies?search=%25')).body.count, 1);
  assert.equal((await call('GET', '/api/supplies?search=_')).body.count, 0);
  assert.equal((await call('GET', '/api/supplies?search=aid&category=Food')).body.count, 0);
  assert.equal((await call('GET', '/api/supplies?category=Nope')).status, 400);
  assert.equal((await call('GET', '/api/supplies?status=weird')).status, 400);
  assert.equal((await call('GET', '/api/supplies?search=a&search=b')).status, 400);
});

test('get, patch and delete supply', async () => {
  const created = await call('POST', '/api/supplies', rice);
  const id = created.body.id;

  assert.equal((await call('GET', `/api/supplies/${id}`)).status, 200);
  assert.equal((await call('GET', '/api/supplies/999')).status, 404);
  assert.equal((await call('GET', '/api/supplies/abc')).status, 400);
  assert.equal((await call('GET', '/api/supplies/0')).status, 400);
  assert.equal((await call('GET', '/api/supplies/1.5')).status, 400);

  assert.equal((await call('PATCH', `/api/supplies/${id}`, {})).status, 400);
  assert.equal((await call('PATCH', '/api/supplies/999', { notes: 'x' })).status, 404);

  const patched = await call('PATCH', `/api/supplies/${id}`, { notes: ' keep dry ', expiry_date: '2027-03-01', min_stock: '' });
  assert.equal(patched.status, 200);
  assert.equal(patched.body.notes, 'keep dry');
  assert.equal(patched.body.expiry_date, '2027-03-01');
  assert.equal(patched.body.min_stock, null);
  assert.equal(patched.body.quantity, 3);

  const cleared = await call('PATCH', `/api/supplies/${id}`, { expiry_date: null });
  assert.equal(cleared.body.expiry_date, null);

  assert.equal((await call('DELETE', `/api/supplies/${id}`)).status, 204);
  assert.equal((await call('DELETE', `/api/supplies/${id}`)).status, 404);
  assert.equal((await call('GET', `/api/supplies/${id}`)).status, 404);
});

test('patching quantity records the difference in history', async () => {
  const id = (await call('POST', '/api/supplies', rice)).body.id;
  await call('PATCH', `/api/supplies/${id}`, { quantity: 10 });
  await call('PATCH', `/api/supplies/${id}`, { quantity: 4 });
  await call('PATCH', `/api/supplies/${id}`, { quantity: 4 });
  const history = (await call('GET', '/api/history')).body.items;
  assert.equal(history.length, 3);
  assert.deepEqual(history.map((h) => [h.type, h.amount]), [['used', 6], ['added', 7], ['added', 3]]);
});

test('add and deduct stock', async () => {
  const id = (await call('POST', '/api/supplies', { name: 'Battery', category: 'Tools', quantity: 2, unit: 'Pieces', priority: 'Important' })).body.id;

  const added = await call('POST', `/api/supplies/${id}/add-stock`);
  assert.equal(added.status, 200);
  assert.equal(added.body.supply.quantity, 3);
  assert.equal(added.body.history.title, 'Added 1 Pieces of Battery');

  const used = await call('POST', `/api/supplies/${id}/deduct-stock`, { amount: 2 });
  assert.equal(used.body.supply.quantity, 1);
  assert.equal(used.body.history.type, 'used');

  const tooMuch = await call('POST', `/api/supplies/${id}/deduct-stock`, { amount: 5 });
  assert.equal(tooMuch.status, 409);
  assert.equal(tooMuch.body.details.available, 1);
  assert.equal((await call('GET', `/api/supplies/${id}`)).body.quantity, 1);

  assert.equal((await call('POST', `/api/supplies/${id}/add-stock`, { amount: 0 })).status, 400);
  assert.equal((await call('POST', `/api/supplies/${id}/add-stock`, { amount: -3 })).status, 400);
  assert.equal((await call('POST', `/api/supplies/${id}/add-stock`, { amount: 'x' })).status, 400);
  assert.equal((await call('POST', `/api/supplies/${id}/add-stock`, { amount: 1000000 })).status, 409);
  assert.equal((await call('POST', '/api/supplies/999/add-stock')).status, 404);
  assert.equal((await call('POST', '/api/supplies/999/deduct-stock')).status, 404);

  const history = await call('GET', '/api/history');
  assert.equal(history.body.total, 3);
});

test('stock transitions create notifications once per transition', async () => {
  const id = (await call('POST', '/api/supplies', { name: 'Canned Sardines', category: 'Food', quantity: 4, unit: 'Cans', priority: 'Essential', min_stock: 3 })).body.id;

  await call('POST', `/api/supplies/${id}/deduct-stock`, { amount: 1 });
  let notes = (await call('GET', '/api/notifications')).body.items;
  assert.deepEqual(notes.map((n) => n.type), ['low']);
  assert.equal(notes[0].message, 'Only 3 Cans left');

  await call('POST', `/api/supplies/${id}/deduct-stock`, { amount: 1 });
  notes = (await call('GET', '/api/notifications')).body.items;
  assert.equal(notes.length, 1);

  await call('POST', `/api/supplies/${id}/deduct-stock`, { amount: 2 });
  notes = (await call('GET', '/api/notifications')).body.items;
  assert.deepEqual(notes.map((n) => n.type).sort(), ['low', 'out']);

  await call('POST', `/api/supplies/${id}/add-stock`, { amount: 10 });
  notes = (await call('GET', '/api/notifications')).body.items;
  assert.deepEqual(notes.map((n) => n.type).sort(), ['available', 'low', 'out']);
});

test('creating a supply already at or below minimum stock notifies', async () => {
  await call('POST', '/api/supplies', { name: 'Milk', quantity: 2, min_stock: 2 });
  const notes = (await call('GET', '/api/notifications')).body.items;
  assert.deepEqual(notes.map((n) => n.type), ['low']);
});

test('expiry notifications are generated once and survive clearing', async () => {
  await call('POST', '/api/supplies', { name: 'Milk', quantity: 2, expiry_date: '2026-12-10' });
  await call('POST', '/api/supplies', { name: 'Canned Corn', quantity: 2, expiry_date: '2027-06-10' });
  await call('POST', '/api/supplies', { name: 'Old Bread', quantity: 1, expiry_date: '2026-11-01' });
  await call('POST', '/api/supplies', { name: 'Empty Jar', quantity: 1, expiry_date: '2026-12-01' });
  await call('POST', `/api/supplies/4/deduct-stock`);

  let notes = (await call('GET', '/api/notifications')).body.items;
  const titles = notes.filter((n) => n.type === 'expiry').map((n) => n.title).sort();
  assert.deepEqual(titles, ['Milk is near expiration', 'Old Bread has expired']);
  assert.equal(notes.find((n) => n.title.startsWith('Milk')).message, 'Expires on Dec 10, 2026');

  await call('GET', '/api/notifications');
  notes = (await call('GET', '/api/notifications')).body.items;
  assert.equal(notes.filter((n) => n.type === 'expiry').length, 2);

  const cleared = await call('DELETE', '/api/notifications');
  assert.ok(cleared.body.cleared >= 2);
  notes = (await call('GET', '/api/notifications')).body;
  assert.equal(notes.count, 0);

  clock = new Date('2026-12-12T12:00:00.000Z');
  notes = (await call('GET', '/api/notifications')).body.items;
  assert.deepEqual(notes.map((n) => n.title), ['Milk has expired']);
});

test('dismiss a single notification', async () => {
  await call('POST', '/api/supplies', { name: 'Milk', quantity: 1, min_stock: 5 });
  const [note] = (await call('GET', '/api/notifications')).body.items;
  assert.equal((await call('DELETE', `/api/notifications/${note.id}`)).status, 204);
  assert.equal((await call('DELETE', `/api/notifications/${note.id}`)).status, 204);
  assert.equal((await call('DELETE', '/api/notifications/9999')).status, 404);
  assert.equal((await call('GET', '/api/notifications')).body.count, 0);
});

test('settings can be read and updated, and disabling stops notifications', async () => {
  assert.deepEqual((await call('GET', '/api/settings')).body, { notifications_enabled: true, language: 'English' });

  const updated = await call('PATCH', '/api/settings', { language: 'Filipino', notifications_enabled: false });
  assert.deepEqual(updated.body, { notifications_enabled: false, language: 'Filipino' });

  await call('POST', '/api/supplies', { name: 'Milk', quantity: 1, min_stock: 5, expiry_date: '2026-12-01' });
  assert.equal((await call('GET', '/api/notifications')).body.count, 0);

  await call('PATCH', '/api/settings', { notifications_enabled: true });
  assert.equal((await call('GET', '/api/notifications')).body.count, 1);

  assert.equal((await call('PATCH', '/api/settings', {})).status, 400);
  assert.equal((await call('PATCH', '/api/settings', { language: 'Klingon' })).status, 400);
  assert.equal((await call('PATCH', '/api/settings', { notifications_enabled: 'yes' })).status, 400);
  assert.equal((await call('PATCH', '/api/settings', { theme: 'dark' })).status, 400);
  assert.equal((await call('GET', '/api/settings')).body.language, 'Filipino');
});

test('dashboard reflects inventory state', async () => {
  const empty = (await call('GET', '/api/dashboard')).body;
  assert.deepEqual(
    [empty.total_items, empty.available, empty.low_stock, empty.out_of_stock, empty.essential.ready, empty.essential.total],
    [0, 0, 0, 0, 0, 0]
  );

  await call('POST', '/api/supplies', { name: 'Water', category: 'Food', quantity: 10, unit: 'Bottles', priority: 'Essential', min_stock: 2 });
  await call('POST', '/api/supplies', { name: 'Canned Goods', category: 'Food', quantity: 2, unit: 'Cans', priority: 'Essential', min_stock: 5 });
  await call('POST', '/api/supplies', { name: 'Battery', category: 'Tools', quantity: 1, unit: 'Pieces', priority: 'Essential' });
  await call('POST', '/api/supplies', { name: 'Radio', category: 'Tools', quantity: 1, unit: 'Pieces', priority: 'Important' });
  await call('POST', '/api/supplies/3/deduct-stock');
  await call('POST', '/api/supplies', { name: 'Old Milk', category: 'Food', quantity: 1, unit: 'Packs', priority: 'Essential', expiry_date: '2026-10-01' });

  const d = (await call('GET', '/api/dashboard')).body;
  assert.equal(d.total_items, 5);
  assert.equal(d.available, 4);
  assert.equal(d.low_stock, 1);
  assert.equal(d.out_of_stock, 1);
  assert.deepEqual(d.essential, { ready: 1, total: 4 });
  assert.deepEqual(d.low_stock_items.map((i) => [i.name, i.status]), [['Battery', 'out'], ['Canned Goods', 'low']]);
  assert.equal(d.low_stock_items[1].message, 'Canned Goods is running low!');
  assert.equal(d.recent_activity.length, 5);
  assert.equal(d.recent_activity[0].supply_name, 'Old Milk');
});

test('history pagination and filters', async () => {
  const id = (await call('POST', '/api/supplies', { name: 'Rice', quantity: 50 })).body.id;
  for (let i = 0; i < 4; i += 1) {
    clock = new Date(clock.getTime() + 60000);
    await call('POST', `/api/supplies/${id}/deduct-stock`);
  }
  const page = (await call('GET', '/api/history?limit=2&offset=1')).body;
  assert.equal(page.total, 5);
  assert.equal(page.items.length, 2);
  assert.equal((await call('GET', '/api/history?type=used')).body.total, 4);
  assert.equal((await call('GET', `/api/history?supply_id=${id}`)).body.total, 5);
  assert.equal((await call('GET', '/api/history?supply_id=999')).body.total, 0);
  assert.equal((await call('GET', '/api/history?limit=0')).status, 400);
  assert.equal((await call('GET', '/api/history?limit=501')).status, 400);
  assert.equal((await call('GET', '/api/history?offset=-1')).status, 400);
  assert.equal((await call('GET', '/api/history?type=bad')).status, 400);
  assert.equal((await call('GET', '/api/history?supply_id=abc')).status, 400);
  const newestFirst = (await call('GET', '/api/history')).body.items;
  assert.equal(newestFirst[0].type, 'used');
  assert.equal(newestFirst[newestFirst.length - 1].type, 'added');
});

test('deleting a supply keeps its history and removes its notifications', async () => {
  const id = (await call('POST', '/api/supplies', { name: 'Milk', quantity: 1, min_stock: 5 })).body.id;
  assert.equal((await call('GET', '/api/notifications')).body.count, 1);
  await call('DELETE', `/api/supplies/${id}`);
  assert.equal((await call('GET', '/api/notifications')).body.count, 0);
  const history = (await call('GET', '/api/history')).body.items;
  assert.equal(history.length, 1);
  assert.equal(history[0].supply_id, null);
  assert.equal(history[0].supply_name, 'Milk');
});

test('backup exports everything and clear data requires confirmation', async () => {
  await call('POST', '/api/supplies', rice);
  const backup = await call('GET', '/api/backup');
  assert.equal(backup.status, 200);
  assert.match(backup.headers.get('content-disposition'), /attachment/);
  assert.equal(backup.body.supplies.length, 1);
  assert.equal(backup.body.usage_history.length, 1);
  assert.equal(backup.body.version, 1);

  assert.equal((await call('POST', '/api/data/clear', {})).status, 400);
  assert.equal((await call('POST', '/api/data/clear', { confirm: 'true' })).status, 400);
  assert.equal((await call('GET', '/api/supplies')).body.count, 1);

  const cleared = await call('POST', '/api/data/clear', { confirm: true });
  assert.deepEqual(cleared.body, { supplies: 1, usage_history: 1, notifications: 0 });
  assert.equal((await call('GET', '/api/supplies')).body.count, 0);
  assert.equal((await call('GET', '/api/history')).body.total, 0);
  const fresh = await call('POST', '/api/supplies', rice);
  assert.equal(fresh.body.id, 1);
});

test('unknown routes return json 404', async () => {
  const res = await call('GET', '/api/nope');
  assert.equal(res.status, 404);
  assert.equal(res.body.error, 'Route not found');
  assert.equal((await call('PUT', '/api/supplies/1', { name: 'x' })).status, 404);
});

test('api key protects /api except health', async () => {
  const started = await startServer({ apiKey: 'secret-key' });
  try {
    const open = await fetch(`${started.url}/api/health`);
    assert.equal(open.status, 200);
    assert.equal((await fetch(`${started.url}/api/supplies`)).status, 401);
    assert.equal((await fetch(`${started.url}/api/supplies`, { headers: { 'x-api-key': 'wrong' } })).status, 401);
    assert.equal((await fetch(`${started.url}/api/supplies`, { headers: { 'x-api-key': 'secret-key' } })).status, 200);
  } finally {
    started.srv.close();
    started.database.close();
  }
});

test('data persists on disk across reopen', async () => {
  const os = require('os');
  const path = require('path');
  const fs = require('fs');
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'rs-'));
  const file = path.join(dir, 'nested', 'test.db');
  try {
    const first = openDatabase(file);
    const a = createApp({ db: first, now: () => clock });
    a.services.createSupply(rice);
    first.close();
    const second = openDatabase(file);
    const b = createApp({ db: second, now: () => clock });
    assert.equal(b.services.listSupplies({}).count, 1);
    assert.equal(b.services.getSettings().language, 'English');
    second.close();
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
});
