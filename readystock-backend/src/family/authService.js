const { HttpError } = require('../util');
const {
  hashPassword,
  verifyPassword,
  dummyPasswordHash,
  newSessionToken,
  hashToken,
} = require('./passwords');

const SESSION_DAYS = 30;
const DAY_MS = 24 * 60 * 60 * 1000;

/** F8 optional accounts: users and bearer-token sessions. */
function createAuthService(db, { now }) {
  const stmts = {
    userByEmail: db.prepare('SELECT * FROM users WHERE email = ?'),
    userById: db.prepare('SELECT id, email, name, created_at FROM users WHERE id = ?'),
    insertUser: db.prepare(
      'INSERT INTO users (email, password_hash, name, created_at) VALUES (?, ?, ?, ?)'
    ),
    insertSession: db.prepare(
      'INSERT INTO sessions (token_hash, user_id, created_at, expires_at) VALUES (?, ?, ?, ?)'
    ),
    sessionUser: db.prepare(`
      SELECT u.id, u.email, u.name FROM sessions s JOIN users u ON u.id = s.user_id
      WHERE s.token_hash = ? AND s.expires_at > ?
    `),
    deleteSession: db.prepare('DELETE FROM sessions WHERE token_hash = ?'),
    deleteExpired: db.prepare('DELETE FROM sessions WHERE expires_at <= ?'),
  };

  function publicUser(row) {
    return { id: row.id, email: row.email, name: row.name };
  }

  function startSession(userId) {
    const token = newSessionToken();
    const created = now();
    const expires = new Date(created.getTime() + SESSION_DAYS * DAY_MS);
    stmts.deleteExpired.run(created.toISOString());
    stmts.insertSession.run(hashToken(token), userId, created.toISOString(), expires.toISOString());
    return { token, expires_at: expires.toISOString() };
  }

  async function register({ email, name, password }) {
    if (stmts.userByEmail.get(email)) {
      throw new HttpError(409, 'An account with this email already exists');
    }
    const passwordHash = await hashPassword(password);
    let result;
    try {
      result = stmts.insertUser.run(email, passwordHash, name, now().toISOString());
    } catch (err) {
      // Another request registered the same email while this one was hashing.
      if (String(err.message).includes('UNIQUE constraint failed: users.email')) {
        throw new HttpError(409, 'An account with this email already exists');
      }
      throw err;
    }
    const user = stmts.userById.get(Number(result.lastInsertRowid));
    return { ...startSession(user.id), user: publicUser(user) };
  }

  /** Same error and about the same time for an unknown email and a wrong password. */
  async function login({ email, password }) {
    const user = stmts.userByEmail.get(email);
    const ok = await verifyPassword(password, user ? user.password_hash : await dummyPasswordHash());
    if (!user || !ok) {
      throw new HttpError(401, 'Email or password is incorrect');
    }
    return { ...startSession(user.id), user: publicUser(user) };
  }

  function logout(token) {
    stmts.deleteSession.run(hashToken(token));
  }

  /** The signed-in user for a token, or null when it is unknown or expired. */
  function userForToken(token) {
    const row = stmts.sessionUser.get(hashToken(token), now().toISOString());
    return row ? publicUser(row) : null;
  }

  return { register, login, logout, userForToken };
}

module.exports = { createAuthService, SESSION_DAYS };
