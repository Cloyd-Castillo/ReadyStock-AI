const { HttpError } = require('./util');

const CATEGORIES = ['Disaster Kit', 'Food', 'Medical', 'Tools', 'Others'];
const UNITS = ['Supply', 'Pieces', 'Packs', 'Bottles', 'Cans', 'Boxes', 'Kits', 'Sacks'];
const PRIORITIES = ['Essential', 'Important', 'Others'];
const ICONS = ['rice', 'medical', 'tools', 'water', 'default'];
const LANGUAGES = ['English', 'Filipino'];
const STATUSES = ['available', 'low', 'out'];
const HISTORY_TYPES = ['added', 'used'];
const MAX_NUMBER = 1000000;

function isPlainObject(value) {
  return value !== null && typeof value === 'object' && !Array.isArray(value);
}

function has(obj, key) {
  return Object.prototype.hasOwnProperty.call(obj, key);
}

function parseInteger(value, { min, max = MAX_NUMBER }) {
  let n;
  if (typeof value === 'number') {
    n = value;
  } else if (typeof value === 'string' && /^\d+$/.test(value.trim())) {
    n = Number(value.trim());
  } else {
    return null;
  }
  if (!Number.isSafeInteger(n) || n < min || n > max) {
    return null;
  }
  return n;
}

function parseDate(value) {
  if (typeof value !== 'string') {
    return null;
  }
  const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(value.trim());
  if (!match) {
    return null;
  }
  const year = Number(match[1]);
  const month = Number(match[2]);
  const day = Number(match[3]);
  if (year < 2000 || year > 2100) {
    return null;
  }
  const date = new Date(Date.UTC(year, month - 1, day));
  if (
    date.getUTCFullYear() !== year ||
    date.getUTCMonth() !== month - 1 ||
    date.getUTCDate() !== day
  ) {
    return null;
  }
  return `${match[1]}-${match[2]}-${match[3]}`;
}

function isBlank(value) {
  return value === null || value === undefined || (typeof value === 'string' && value.trim() === '');
}

function requireBody(body) {
  if (!isPlainObject(body)) {
    throw new HttpError(400, 'Request body must be a JSON object');
  }
}

function parseSupplyInput(body, { partial }) {
  requireBody(body);
  const errors = {};
  const out = {};

  if (has(body, 'name') || !partial) {
    const name = typeof body.name === 'string' ? body.name.trim().replace(/\s+/g, ' ') : '';
    if (!name || name.length > 100) {
      errors.name = 'Name is required and must be at most 100 characters';
    } else {
      out.name = name;
    }
  }

  const enums = [
    ['category', CATEGORIES, 'Disaster Kit'],
    ['unit', UNITS, 'Supply'],
    ['priority', PRIORITIES, 'Essential'],
  ];
  for (const [key, list, fallback] of enums) {
    if (has(body, key)) {
      if (list.includes(body[key])) {
        out[key] = body[key];
      } else {
        errors[key] = `Must be one of: ${list.join(', ')}`;
      }
    } else if (!partial) {
      out[key] = fallback;
    }
  }

  if (has(body, 'quantity') || !partial) {
    const min = partial ? 0 : 1;
    const quantity = parseInteger(body.quantity, { min });
    if (quantity === null) {
      errors.quantity = `Must be a whole number from ${min} to ${MAX_NUMBER}`;
    } else {
      out.quantity = quantity;
    }
  }

  if (has(body, 'min_stock')) {
    if (isBlank(body.min_stock)) {
      out.min_stock = null;
    } else {
      const minStock = parseInteger(body.min_stock, { min: 0 });
      if (minStock === null) {
        errors.min_stock = `Must be a whole number from 0 to ${MAX_NUMBER}`;
      } else {
        out.min_stock = minStock;
      }
    }
  } else if (!partial) {
    out.min_stock = null;
  }

  if (has(body, 'expiry_date')) {
    if (isBlank(body.expiry_date)) {
      out.expiry_date = null;
    } else {
      const date = parseDate(body.expiry_date);
      if (date === null) {
        errors.expiry_date = 'Must be a valid date in YYYY-MM-DD format between 2000 and 2100';
      } else {
        out.expiry_date = date;
      }
    }
  } else if (!partial) {
    out.expiry_date = null;
  }

  if (has(body, 'notes')) {
    if (body.notes === null || body.notes === undefined) {
      out.notes = '';
    } else if (typeof body.notes === 'string' && body.notes.trim().length <= 1000) {
      out.notes = body.notes.trim();
    } else {
      errors.notes = 'Must be text of at most 1000 characters';
    }
  } else if (!partial) {
    out.notes = '';
  }

  if (has(body, 'icon')) {
    if (ICONS.includes(body.icon)) {
      out.icon = body.icon;
    } else {
      errors.icon = `Must be one of: ${ICONS.join(', ')}`;
    }
  }

  if (Object.keys(errors).length > 0) {
    throw new HttpError(400, 'Validation failed', errors);
  }
  return out;
}

function parseAmount(body) {
  requireBody(body);
  if (!has(body, 'amount') || body.amount === undefined || body.amount === null) {
    return 1;
  }
  const amount = parseInteger(body.amount, { min: 1 });
  if (amount === null) {
    throw new HttpError(400, 'Validation failed', {
      amount: `Must be a whole number from 1 to ${MAX_NUMBER}`,
    });
  }
  return amount;
}

function parseSettingsInput(body) {
  requireBody(body);
  const errors = {};
  const out = {};
  const known = ['notifications_enabled', 'language'];

  for (const key of Object.keys(body)) {
    if (!known.includes(key)) {
      errors[key] = 'Unknown setting';
    }
  }
  if (has(body, 'notifications_enabled')) {
    if (typeof body.notifications_enabled === 'boolean') {
      out.notifications_enabled = body.notifications_enabled;
    } else {
      errors.notifications_enabled = 'Must be true or false';
    }
  }
  if (has(body, 'language')) {
    if (LANGUAGES.includes(body.language)) {
      out.language = body.language;
    } else {
      errors.language = `Must be one of: ${LANGUAGES.join(', ')}`;
    }
  }
  if (Object.keys(errors).length === 0 && Object.keys(out).length === 0) {
    errors.body = 'Provide at least one setting';
  }
  if (Object.keys(errors).length > 0) {
    throw new HttpError(400, 'Validation failed', errors);
  }
  return out;
}

function parseQueryString(query, key) {
  const value = query[key];
  if (value === undefined) {
    return undefined;
  }
  if (typeof value !== 'string') {
    throw new HttpError(400, `Invalid ${key}`);
  }
  return value.trim();
}

function parseQueryInteger(query, key, { min, max, fallback }) {
  const raw = parseQueryString(query, key);
  if (raw === undefined || raw === '') {
    return fallback;
  }
  const value = parseInteger(raw, { min, max });
  if (value === null) {
    throw new HttpError(400, `Invalid ${key}`);
  }
  return value;
}

module.exports = {
  CATEGORIES,
  UNITS,
  PRIORITIES,
  ICONS,
  LANGUAGES,
  STATUSES,
  HISTORY_TYPES,
  isPlainObject,
  parseSupplyInput,
  parseAmount,
  parseSettingsInput,
  parseQueryString,
  parseQueryInteger,
};
