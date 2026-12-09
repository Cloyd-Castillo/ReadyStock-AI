/**
 * F9 household sync.
 *
 * - History is an append-only event log keyed by uid: sending an event twice
 *   stores it once, so there are no conflicts. Quantities are not stored;
 *   each phone adds up the events.
 * - Supply details and shopping items: the newest `updated_at` wins. A delete
 *   is final (a later edit does not bring the row back).
 * - Two supplies with the same name in one household are the same thing: the
 *   later one becomes an alias of the first, and its events move over.
 * - Every change gets the next global sequence number; a phone asks for
 *   everything after the last number it has seen (its cursor).
 */

/** Most rows one response carries; the phone asks again while `has_more`. */
const PAGE_SIZE = 500;

/** Times further ahead than this (a phone clock set wrong) count as "now". */
const MAX_CLOCK_AHEAD_MS = 5 * 60 * 1000;

function createSyncService(db, { now }) {
  const stmts = {
    nextSeq: db.prepare('UPDATE sync_seq SET value = value + 1 WHERE id = 1 RETURNING value'),
    currentSeq: db.prepare('SELECT value FROM sync_seq WHERE id = 1'),

    supply: db.prepare('SELECT * FROM sync_supplies WHERE household_id = ? AND uid = ?'),
    upsertSupply: db.prepare(`
      INSERT INTO sync_supplies (household_id, uid, name_key, data, updated_at, deleted_at, seq)
      VALUES (@household_id, @uid, @name_key, @data, @updated_at, @deleted_at, @seq)
      ON CONFLICT (household_id, uid) DO UPDATE SET
        name_key = excluded.name_key, data = excluded.data, updated_at = excluded.updated_at,
        deleted_at = excluded.deleted_at, seq = excluded.seq
    `),
    sameName: db.prepare(`
      SELECT uid FROM sync_supplies
      WHERE household_id = ? AND name_key = ? AND deleted_at IS NULL AND uid <> ?
      ORDER BY seq ASC LIMIT 1
    `),
    markDeleted: db.prepare(
      'UPDATE sync_supplies SET deleted_at = ?, seq = ? WHERE household_id = ? AND uid = ?'
    ),

    alias: db.prepare('SELECT * FROM sync_aliases WHERE household_id = ? AND uid = ?'),
    insertAlias: db.prepare(`
      INSERT INTO sync_aliases (household_id, uid, target_uid, seq) VALUES (?, ?, ?, ?)
      ON CONFLICT (household_id, uid) DO UPDATE SET target_uid = excluded.target_uid, seq = excluded.seq
    `),
    aliasesTo: db.prepare('SELECT uid FROM sync_aliases WHERE household_id = ? AND target_uid = ?'),
    moveHistory: db.prepare(
      'UPDATE sync_history SET supply_uid = ? WHERE household_id = ? AND supply_uid = ?'
    ),

    historyExists: db.prepare('SELECT 1 FROM sync_history WHERE household_id = ? AND uid = ?'),
    insertHistory: db.prepare(`
      INSERT INTO sync_history
        (household_id, uid, supply_uid, supply_name, type, amount, unit, source, created_at, user_id, seq)
      VALUES (@household_id, @uid, @supply_uid, @supply_name, @type, @amount, @unit, @source, @created_at, @user_id, @seq)
    `),

    shopping: db.prepare('SELECT * FROM sync_shopping WHERE household_id = ? AND uid = ?'),
    upsertShopping: db.prepare(`
      INSERT INTO sync_shopping (household_id, uid, data, updated_at, deleted_at, seq)
      VALUES (@household_id, @uid, @data, @updated_at, @deleted_at, @seq)
      ON CONFLICT (household_id, uid) DO UPDATE SET
        data = excluded.data, updated_at = excluded.updated_at, deleted_at = excluded.deleted_at, seq = excluded.seq
    `),

    suppliesAfter: db.prepare(
      'SELECT * FROM sync_supplies WHERE household_id = ? AND seq > ? ORDER BY seq ASC LIMIT ?'
    ),
    historyAfter: db.prepare(
      'SELECT * FROM sync_history WHERE household_id = ? AND seq > ? ORDER BY seq ASC LIMIT ?'
    ),
    shoppingAfter: db.prepare(
      'SELECT * FROM sync_shopping WHERE household_id = ? AND seq > ? ORDER BY seq ASC LIMIT ?'
    ),
    aliasesAfter: db.prepare(
      'SELECT * FROM sync_aliases WHERE household_id = ? AND seq > ? ORDER BY seq ASC LIMIT ?'
    ),
  };

  const nextSeq = () => stmts.nextSeq.get().value;

  /** ISO time, with times too far ahead of the server clock moved to now. */
  function clamp(date) {
    const time = now();
    return date.getTime() > time.getTime() + MAX_CLOCK_AHEAD_MS ? time.toISOString() : date.toISOString();
  }

  const nameKey = (name) => name.toLowerCase();

  function resolve(householdId, uid) {
    const alias = stmts.alias.get(householdId, uid);
    return alias ? alias.target_uid : uid;
  }

  /** Makes [uid] an alias of [target]: its events and aliases move to [target]. */
  function mergeInto(householdId, uid, target) {
    stmts.insertAlias.run(householdId, uid, target, nextSeq());
    for (const row of stmts.aliasesTo.all(householdId, uid)) {
      stmts.insertAlias.run(householdId, row.uid, target, nextSeq());
    }
    stmts.moveHistory.run(target, householdId, uid);
    stmts.markDeleted.run(now().toISOString(), nextSeq(), householdId, uid);
  }

  /** True when the phone's version wins over what the server has. */
  function wins(existing, updatedAt, deletedAt) {
    if (!existing) return true;
    if (existing.deleted_at) return false; // a delete is final
    return updatedAt > existing.updated_at || (deletedAt !== null && updatedAt === existing.updated_at);
  }

  /**
   * Returns false when the server keeps its own version; that version is
   * then sent back so the phone takes it.
   */
  function applySupply(householdId, item) {
    if (stmts.alias.get(householdId, item.uid)) return false;
    const existing = stmts.supply.get(householdId, item.uid);
    const updatedAt = clamp(item.updatedAt);
    const deletedAt = item.deletedAt ? clamp(item.deletedAt) : null;
    if (!wins(existing, updatedAt, deletedAt)) return false;
    stmts.upsertSupply.run({
      household_id: householdId,
      uid: item.uid,
      name_key: nameKey(item.data.name),
      data: JSON.stringify(item.data),
      updated_at: updatedAt,
      deleted_at: deletedAt,
      seq: nextSeq(),
    });
    if (deletedAt === null) {
      const first = stmts.sameName.get(householdId, nameKey(item.data.name), item.uid);
      if (first) mergeInto(householdId, item.uid, first.uid);
    }
    return true;
  }

  function applyHistory(householdId, userId, item) {
    if (stmts.historyExists.get(householdId, item.uid)) return;
    stmts.insertHistory.run({
      household_id: householdId,
      uid: item.uid,
      supply_uid: resolve(householdId, item.supplyUid),
      supply_name: item.supplyName,
      type: item.type,
      amount: item.amount,
      unit: item.unit,
      source: item.source,
      created_at: clamp(item.createdAt),
      user_id: userId,
      seq: nextSeq(),
    });
  }

  function applyShopping(householdId, item) {
    const existing = stmts.shopping.get(householdId, item.uid);
    const updatedAt = clamp(item.updatedAt);
    const deletedAt = item.deletedAt ? clamp(item.deletedAt) : null;
    if (!wins(existing, updatedAt, deletedAt)) return false;
    const data = {
      ...item.data,
      supply_uid: item.data.supply_uid ? resolve(householdId, item.data.supply_uid) : null,
    };
    stmts.upsertShopping.run({
      household_id: householdId,
      uid: item.uid,
      data: JSON.stringify(data),
      updated_at: updatedAt,
      deleted_at: deletedAt,
      seq: nextSeq(),
    });
    return true;
  }

  const serialize = {
    supply: (r) => ({ uid: r.uid, updated_at: r.updated_at, deleted_at: r.deleted_at, data: JSON.parse(r.data) }),
    history: (r) => ({
      uid: r.uid,
      supply_uid: r.supply_uid,
      supply_name: r.supply_name,
      type: r.type,
      amount: r.amount,
      unit: r.unit,
      source: r.source,
      created_at: r.created_at,
    }),
    shopping: (r) => ({ uid: r.uid, updated_at: r.updated_at, deleted_at: r.deleted_at, data: JSON.parse(r.data) }),
    alias: (r) => ({ uid: r.uid, target_uid: r.target_uid }),
  };

  /** Rows changed after [cursor], at most PAGE_SIZE, oldest first. */
  function changesAfter(householdId, cursor) {
    const tagged = [
      ...stmts.suppliesAfter.all(householdId, cursor, PAGE_SIZE).map((row) => ({ kind: 'supply', row })),
      ...stmts.historyAfter.all(householdId, cursor, PAGE_SIZE).map((row) => ({ kind: 'history', row })),
      ...stmts.shoppingAfter.all(householdId, cursor, PAGE_SIZE).map((row) => ({ kind: 'shopping', row })),
      ...stmts.aliasesAfter.all(householdId, cursor, PAGE_SIZE).map((row) => ({ kind: 'alias', row })),
    ].sort((a, b) => a.row.seq - b.row.seq);
    const page = tagged.slice(0, PAGE_SIZE);
    const hasMore = tagged.length >= PAGE_SIZE;
    return {
      page,
      hasMore,
      cursor: hasMore ? page[page.length - 1].row.seq : stmts.currentSeq.get().value,
    };
  }

  /**
   * Saves what the phone sent, then returns what changed since its cursor.
   * Rows where the server kept a different version are sent back too, so
   * the phone ends up with the same data as everyone else.
   */
  const sync = db.transaction((householdId, userId, payload) => {
    const rejected = { supplies: new Set(), shopping: new Set() };
    for (const item of payload.supplies) {
      if (!applySupply(householdId, item)) rejected.supplies.add(item.uid);
    }
    for (const item of payload.history) {
      applyHistory(householdId, userId, item);
    }
    for (const item of payload.shopping) {
      if (!applyShopping(householdId, item)) rejected.shopping.add(item.uid);
    }

    const { page, hasMore, cursor } = changesAfter(householdId, payload.cursor);
    const out = { cursor, has_more: hasMore, supplies: [], history: [], shopping: [], aliases: [] };
    const listFor = { supply: out.supplies, history: out.history, shopping: out.shopping, alias: out.aliases };
    for (const { kind, row } of page) {
      listFor[kind].push(serialize[kind](row));
    }

    const sent = new Set(out.supplies.map((s) => s.uid));
    for (const uid of rejected.supplies) {
      const alias = stmts.alias.get(householdId, uid);
      if (alias) {
        if (!out.aliases.some((a) => a.uid === uid)) out.aliases.push(serialize.alias(alias));
      } else if (!sent.has(uid)) {
        out.supplies.push(serialize.supply(stmts.supply.get(householdId, uid)));
      }
    }
    const sentShopping = new Set(out.shopping.map((s) => s.uid));
    for (const uid of rejected.shopping) {
      if (!sentShopping.has(uid)) out.shopping.push(serialize.shopping(stmts.shopping.get(householdId, uid)));
    }
    return out;
  });

  return { sync, PAGE_SIZE };
}

module.exports = { createSyncService, PAGE_SIZE };
