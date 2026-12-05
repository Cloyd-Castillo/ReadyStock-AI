const crypto = require('node:crypto');
const { HttpError } = require('../util');
const { INVITE_ALPHABET } = require('./validators');

const INVITE_LENGTH = 6;

/** F9 households: one per user; others join with an invite code. */
function createHouseholdService(db, { now }) {
  const stmts = {
    membership: db.prepare(`
      SELECT m.household_id, m.role, h.name, h.invite_code
      FROM members m JOIN households h ON h.id = m.household_id
      WHERE m.user_id = ?
    `),
    members: db.prepare(`
      SELECT u.id, u.name, m.role FROM members m JOIN users u ON u.id = m.user_id
      WHERE m.household_id = ? ORDER BY m.joined_at ASC, u.id ASC
    `),
    byCode: db.prepare('SELECT id FROM households WHERE invite_code = ?'),
    insertHousehold: db.prepare(
      'INSERT INTO households (name, invite_code, created_at) VALUES (?, ?, ?)'
    ),
    insertMember: db.prepare(
      'INSERT INTO members (user_id, household_id, role, joined_at) VALUES (?, ?, ?, ?)'
    ),
    deleteMember: db.prepare('DELETE FROM members WHERE user_id = ?'),
    deleteHousehold: db.prepare('DELETE FROM households WHERE id = ?'),
    firstMember: db.prepare(
      'SELECT user_id FROM members WHERE household_id = ? ORDER BY joined_at ASC, user_id ASC LIMIT 1'
    ),
    makeOwner: db.prepare("UPDATE members SET role = 'owner' WHERE user_id = ?"),
  };

  function newInviteCode() {
    for (;;) {
      let code = '';
      for (let i = 0; i < INVITE_LENGTH; i += 1) {
        code += INVITE_ALPHABET[crypto.randomInt(INVITE_ALPHABET.length)];
      }
      if (!stmts.byCode.get(code)) return code;
    }
  }

  /** The user's household with its members, or null. */
  function getForUser(userId) {
    const row = stmts.membership.get(userId);
    if (!row) return null;
    return {
      id: row.household_id,
      name: row.name,
      invite_code: row.invite_code,
      role: row.role,
      members: stmts.members.all(row.household_id).map((m) => ({ name: m.name, role: m.role })),
    };
  }

  /** The household id for syncing; 409 when the user has none. */
  function requireHouseholdId(userId) {
    const row = stmts.membership.get(userId);
    if (!row) throw new HttpError(409, 'Join or create a household first');
    return row.household_id;
  }

  function ensureNoHousehold(userId) {
    if (stmts.membership.get(userId)) {
      throw new HttpError(409, 'Leave your current household first');
    }
  }

  const create = db.transaction((userId, name) => {
    ensureNoHousehold(userId);
    const time = now().toISOString();
    const result = stmts.insertHousehold.run(name, newInviteCode(), time);
    stmts.insertMember.run(userId, Number(result.lastInsertRowid), 'owner', time);
    return getForUser(userId);
  });

  const join = db.transaction((userId, inviteCode) => {
    ensureNoHousehold(userId);
    const household = stmts.byCode.get(inviteCode);
    if (!household) throw new HttpError(404, 'No household has this invite code');
    stmts.insertMember.run(userId, household.id, 'member', now().toISOString());
    return getForUser(userId);
  });

  /**
   * The last member leaving deletes the household and its shared data. When
   * the owner leaves, the longest-standing member becomes owner.
   */
  const leave = db.transaction((userId) => {
    const row = stmts.membership.get(userId);
    if (!row) throw new HttpError(409, 'You are not in a household');
    stmts.deleteMember.run(userId);
    const next = stmts.firstMember.get(row.household_id);
    if (!next) {
      stmts.deleteHousehold.run(row.household_id);
    } else if (row.role === 'owner') {
      stmts.makeOwner.run(next.user_id);
    }
  });

  return { getForUser, requireHouseholdId, create, join, leave };
}

module.exports = { createHouseholdService };
