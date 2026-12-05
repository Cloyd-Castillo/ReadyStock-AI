const { HttpError } = require('../util');
const V = require('../validators');

const UID = /^[0-9a-f]{32}$/;
const EMAIL = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const ISO_TIME = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{1,6})?(Z|[+-]\d{2}:\d{2})$/;
const INVITE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const INVITE = new RegExp(`^[${INVITE_ALPHABET}]{6}$`);

/** Most rows one sync request may carry; keeps it under the 100 kb body limit. */
const SYNC_LIMITS = { supplies: 100, history: 200, shopping: 100 };
const HISTORY_SOURCES = ['create', 'edit', 'adjust'];
const MAX_PER_PERSON_DAILY = 1000;
const MAX_NUMBER = 1000000;

function fail(errors) {
  throw new HttpError(400, 'Validation failed', errors);
}

function requireObject(body) {
  if (!V.isPlainObject(body)) {
    throw new HttpError(400, 'Request body must be a JSON object');
  }
}

function text(value, { max, min = 1 }) {
  if (typeof value !== 'string') {
    return null;
  }
  const trimmed = value.trim().replace(/\s+/g, ' ');
  return trimmed.length >= min && trimmed.length <= max ? trimmed : null;
}

function parseEmail(value) {
  const email = typeof value === 'string' ? value.trim().toLowerCase() : '';
  return email.length <= 254 && EMAIL.test(email) ? email : null;
}

function parseRegister(body) {
  requireObject(body);
  const errors = {};
  const email = parseEmail(body.email);
  const name = text(body.name, { max: 60 });
  const password = body.password;
  if (!email) errors.email = 'Enter a valid email address';
  if (!name) errors.name = 'Name is required and must be at most 60 characters';
  if (typeof password !== 'string' || password.length < 8 || password.length > 128) {
    errors.password = 'Password must be 8 to 128 characters';
  }
  if (Object.keys(errors).length > 0) fail(errors);
  return { email, name, password };
}

/** Login only checks the shape; a wrong email or password is a 401 later. */
function parseLogin(body) {
  requireObject(body);
  const email = parseEmail(body.email);
  const password = body.password;
  if (!email || typeof password !== 'string' || password.length === 0 || password.length > 128) {
    fail({ body: 'Enter your email and password' });
  }
  return { email, password };
}

function parseHouseholdName(body) {
  requireObject(body);
  const name = text(body.name, { max: 60 });
  if (!name) fail({ name: 'Name is required and must be at most 60 characters' });
  return name;
}

/** Invite codes are typed by people: spaces and lower case are fine. */
function parseInviteCode(body) {
  requireObject(body);
  const code = typeof body.invite_code === 'string' ? body.invite_code.replace(/\s+/g, '').toUpperCase() : '';
  if (!INVITE.test(code)) fail({ invite_code: 'Enter the 6-character invite code' });
  return code;
}

function parseTime(value) {
  if (typeof value !== 'string' || !ISO_TIME.test(value)) return null;
  const ms = Date.parse(value);
  return Number.isNaN(ms) ? null : new Date(ms);
}

function checkList(body, key, errors) {
  const list = body[key] === undefined ? [] : body[key];
  if (!Array.isArray(list)) {
    errors[key] = 'Must be a list';
    return [];
  }
  if (list.length > SYNC_LIMITS[key]) {
    errors[key] = `At most ${SYNC_LIMITS[key]} per request`;
    return [];
  }
  return list;
}

function parseSupplyData(data) {
  if (!V.isPlainObject(data)) return null;
  const name = text(data.name, { max: 100 });
  const minStock = data.min_stock;
  const daily = data.per_person_daily;
  const expiry = data.expiry_date;
  const notes = data.notes ?? '';
  const valid =
    name &&
    V.CATEGORIES.includes(data.category) &&
    V.UNITS.includes(data.unit) &&
    V.PRIORITIES.includes(data.priority) &&
    V.ICONS.includes(data.icon) &&
    (minStock === null || minStock === undefined || (Number.isSafeInteger(minStock) && minStock >= 0 && minStock <= MAX_NUMBER)) &&
    (daily === null || daily === undefined || (typeof daily === 'number' && daily > 0 && daily <= MAX_PER_PERSON_DAILY)) &&
    (expiry === null || expiry === undefined || /^\d{4}-\d{2}-\d{2}$/.test(expiry)) &&
    typeof notes === 'string' &&
    notes.length <= 1000;
  if (!valid) return null;
  return {
    name,
    category: data.category,
    unit: data.unit,
    priority: data.priority,
    icon: data.icon,
    min_stock: minStock ?? null,
    per_person_daily: daily ?? null,
    expiry_date: expiry ?? null,
    notes,
  };
}

function parseShoppingData(data) {
  if (!V.isPlainObject(data)) return null;
  const supplyUid = data.supply_uid ?? null;
  const quantity = data.quantity ?? null;
  const name = data.name === null || data.name === undefined ? null : text(data.name, { max: 100 });
  const valid =
    typeof data.checked === 'boolean' &&
    (supplyUid === null || UID.test(supplyUid)) &&
    (supplyUid !== null || name !== null) &&
    (quantity === null || (Number.isSafeInteger(quantity) && quantity >= 1 && quantity <= MAX_NUMBER));
  if (!valid) return null;
  return { name, quantity, checked: data.checked, supply_uid: supplyUid };
}

/** A versioned row (supply or shopping): uid, updated_at, deleted_at, data. */
function parseVersioned(item, parseData) {
  if (!V.isPlainObject(item) || typeof item.uid !== 'string' || !UID.test(item.uid)) return null;
  const updatedAt = parseTime(item.updated_at);
  const hasDelete = item.deleted_at !== null && item.deleted_at !== undefined;
  const deletedAt = hasDelete ? parseTime(item.deleted_at) : null;
  const data = parseData(item.data);
  if (!updatedAt || (hasDelete && !deletedAt) || !data) return null;
  return { uid: item.uid, updatedAt, deletedAt, data };
}

function parseHistoryItem(item) {
  if (!V.isPlainObject(item)) return null;
  const createdAt = parseTime(item.created_at);
  const name = text(item.supply_name, { max: 100 });
  const valid =
    typeof item.uid === 'string' &&
    UID.test(item.uid) &&
    typeof item.supply_uid === 'string' &&
    UID.test(item.supply_uid) &&
    V.HISTORY_TYPES.includes(item.type) &&
    Number.isSafeInteger(item.amount) &&
    item.amount >= 1 &&
    item.amount <= MAX_NUMBER &&
    V.UNITS.includes(item.unit) &&
    HISTORY_SOURCES.includes(item.source) &&
    name &&
    createdAt;
  if (!valid) return null;
  return {
    uid: item.uid,
    supplyUid: item.supply_uid,
    supplyName: name,
    type: item.type,
    amount: item.amount,
    unit: item.unit,
    source: item.source,
    createdAt,
  };
}

function parseSync(body) {
  requireObject(body);
  const errors = {};
  const cursor = body.cursor ?? 0;
  if (!Number.isSafeInteger(cursor) || cursor < 0) errors.cursor = 'Must be a whole number from 0';

  const parsed = {};
  const parsers = {
    supplies: (item) => parseVersioned(item, parseSupplyData),
    history: parseHistoryItem,
    shopping: (item) => parseVersioned(item, parseShoppingData),
  };
  for (const [key, parse] of Object.entries(parsers)) {
    const list = checkList(body, key, errors);
    parsed[key] = [];
    list.forEach((item, index) => {
      const value = parse(item);
      if (value === null) {
        errors[`${key}[${index}]`] = 'Invalid item';
      } else {
        parsed[key].push(value);
      }
    });
  }
  if (Object.keys(errors).length > 0) fail(errors);
  return { cursor, ...parsed };
}

module.exports = {
  INVITE_ALPHABET,
  SYNC_LIMITS,
  parseRegister,
  parseLogin,
  parseHouseholdName,
  parseInviteCode,
  parseSync,
};
