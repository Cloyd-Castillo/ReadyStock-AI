const crypto = require('node:crypto');
const { promisify } = require('node:util');

const scrypt = promisify(crypto.scrypt);

// scrypt cost: N = 2^14, r = 8, p = 1 (16 MB, a few tens of ms per hash).
const COST = { N: 16384, r: 8, p: 1 };
const KEY_LENGTH = 64;
const SALT_BYTES = 16;
const TOKEN_BYTES = 32;

/** Stored as `scrypt$N$r$p$<salt hex>$<hash hex>`. Runs off the main thread. */
async function hashPassword(password) {
  const salt = crypto.randomBytes(SALT_BYTES);
  const key = await scrypt(password, salt, KEY_LENGTH, COST);
  return ['scrypt', COST.N, COST.r, COST.p, salt.toString('hex'), key.toString('hex')].join('$');
}

/** False for a wrong password or a stored value it cannot read. */
async function verifyPassword(password, stored) {
  const parts = typeof stored === 'string' ? stored.split('$') : [];
  if (parts.length !== 6 || parts[0] !== 'scrypt') {
    return false;
  }
  const [N, r, p] = parts.slice(1, 4).map(Number);
  const salt = Buffer.from(parts[4], 'hex');
  const expected = Buffer.from(parts[5], 'hex');
  if (![N, r, p].every(Number.isSafeInteger) || expected.length !== KEY_LENGTH) {
    return false;
  }
  const key = await scrypt(password, salt, KEY_LENGTH, { N, r, p });
  return crypto.timingSafeEqual(key, expected);
}

/** A hash to check against when the email is unknown, so a login takes the same time either way. */
let dummyHash = null;
async function dummyPasswordHash() {
  dummyHash ??= await hashPassword(crypto.randomBytes(16).toString('hex'));
  return dummyHash;
}

/** Random session token for the client; only its hash is stored. */
function newSessionToken() {
  return crypto.randomBytes(TOKEN_BYTES).toString('base64url');
}

function hashToken(token) {
  return crypto.createHash('sha256').update(token).digest('hex');
}

module.exports = { hashPassword, verifyPassword, dummyPasswordHash, newSessionToken, hashToken };
