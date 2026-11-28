const { HttpError } = require('./util');
const V = require('./validators');

const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const EXPIRY_WARNING_DAYS = 30;

function stockStatus(quantity, minStock) {
  if (quantity <= 0) {
    return 'out';
  }
  if (minStock !== null && minStock !== undefined && minStock > 0 && quantity <= minStock) {
    return 'low';
  }
  return 'available';
}

function formatDate(isoDate) {
  const [year, month, day] = isoDate.split('-').map(Number);
  return `${MONTHS[month - 1]} ${day}, ${year}`;
}

function formatMonthYear(isoDate) {
  const [year, month] = isoDate.split('-').map(Number);
  return `${MONTHS[month - 1]} ${year}`;
}

function addDays(isoDate, days) {
  const [year, month, day] = isoDate.split('-').map(Number);
  return new Date(Date.UTC(year, month - 1, day + days)).toISOString().slice(0, 10);
}

function inferIcon(name, category) {
  const lowered = name.toLowerCase();
  if (lowered.includes('water')) {
    return 'water';
  }
  if (lowered.includes('rice')) {
    return 'rice';
  }
  if (category === 'Medical') {
    return 'medical';
  }
  if (category === 'Tools') {
    return 'tools';
  }
  return 'default';
}

function historyTitle(type, amount, unit, name) {
  const verb = type === 'added' ? 'Added' : 'Used';
  return unit === 'Supply' ? `${verb} ${amount} ${name}` : `${verb} ${amount} ${unit} of ${name}`;
}

function escapeLike(text) {
  return text.replace(/[\\%_]/g, '\\$&');
}

function createServices(db, options = {}) {
  const now = options.now || (() => new Date());
  const nowIso = () => now().toISOString();
  const today = () => {
    const d = now();
    const month = String(d.getMonth() + 1).padStart(2, '0');
    const day = String(d.getDate()).padStart(2, '0');
    return `${d.getFullYear()}-${month}-${day}`;
  };

  const stmts = {
    supplyById: db.prepare('SELECT * FROM supplies WHERE id = ?'),
    allSupplies: db.prepare('SELECT * FROM supplies ORDER BY name COLLATE NOCASE ASC, id ASC'),
    insertSupply: db.prepare(`
      INSERT INTO supplies (name, category, quantity, unit, priority, min_stock, expiry_date, notes, icon, created_at, updated_at)
      VALUES (@name, @category, @quantity, @unit, @priority, @min_stock, @expiry_date, @notes, @icon, @created_at, @updated_at)
    `),
    updateSupply: db.prepare(`
      UPDATE supplies SET name = @name, category = @category, quantity = @quantity, unit = @unit,
        priority = @priority, min_stock = @min_stock, expiry_date = @expiry_date, notes = @notes,
        icon = @icon, updated_at = @updated_at
      WHERE id = @id
    `),
    deleteSupply: db.prepare('DELETE FROM supplies WHERE id = ?'),
    insertHistory: db.prepare(`
      INSERT INTO usage_history (supply_id, supply_name, type, amount, unit, title, created_at)
      VALUES (@supply_id, @supply_name, @type, @amount, @unit, @title, @created_at)
    `),
    insertNotification: db.prepare(`
      INSERT OR IGNORE INTO notifications (supply_id, type, title, message, dedupe_key, created_at)
      VALUES (@supply_id, @type, @title, @message, @dedupe_key, @created_at)
    `),
    expiringSupplies: db.prepare(
      'SELECT * FROM supplies WHERE expiry_date IS NOT NULL AND quantity > 0 AND expiry_date <= ?'
    ),
    activeNotifications: db.prepare(
      'SELECT id, supply_id, type, title, message, created_at FROM notifications WHERE dismissed = 0 ORDER BY created_at DESC, id DESC'
    ),
    dismissAllNotifications: db.prepare('UPDATE notifications SET dismissed = 1 WHERE dismissed = 0'),
    dismissNotification: db.prepare('UPDATE notifications SET dismissed = 1 WHERE id = ? AND dismissed = 0'),
    notificationById: db.prepare('SELECT id FROM notifications WHERE id = ?'),
    settingsAll: db.prepare('SELECT key, value FROM settings'),
    upsertSetting: db.prepare(
      'INSERT INTO settings (key, value) VALUES (?, ?) ON CONFLICT (key) DO UPDATE SET value = excluded.value'
    ),
    recentHistory: db.prepare(
      'SELECT id, supply_id, supply_name, type, amount, unit, title, created_at FROM usage_history ORDER BY created_at DESC, id DESC LIMIT ?'
    ),
  };

  function serializeSupply(row) {
    const status = stockStatus(row.quantity, row.min_stock);
    return {
      id: row.id,
      name: row.name,
      category: row.category,
      quantity: row.quantity,
      unit: row.unit,
      quantity_label: `${row.quantity} ${row.unit}`,
      priority: row.priority,
      min_stock: row.min_stock,
      expiry_date: row.expiry_date,
      expiry_label: row.expiry_date ? `Exp: ${formatMonthYear(row.expiry_date)}` : 'Exp: --',
      is_expired: row.expiry_date !== null && row.expiry_date < today(),
      notes: row.notes,
      icon: row.icon,
      status,
      created_at: row.created_at,
      updated_at: row.updated_at,
    };
  }

  function supplyParams(row, id) {
    return {
      id,
      name: row.name,
      category: row.category,
      quantity: row.quantity,
      unit: row.unit,
      priority: row.priority,
      min_stock: row.min_stock,
      expiry_date: row.expiry_date,
      notes: row.notes,
      icon: row.icon,
      updated_at: nowIso(),
    };
  }

  function getSupplyRow(id) {
    const row = stmts.supplyById.get(id);
    if (!row) {
      throw new HttpError(404, 'Supply not found');
    }
    return row;
  }

  function getSettings() {
    const map = {};
    for (const row of stmts.settingsAll.all()) {
      map[row.key] = row.value;
    }
    return {
      notifications_enabled: map.notifications_enabled !== 'false',
      language: V.LANGUAGES.includes(map.language) ? map.language : 'English',
    };
  }

  function updateSettings(body) {
    const patch = V.parseSettingsInput(body);
    const apply = db.transaction(() => {
      if ('notifications_enabled' in patch) {
        stmts.upsertSetting.run('notifications_enabled', String(patch.notifications_enabled));
      }
      if ('language' in patch) {
        stmts.upsertSetting.run('language', patch.language);
      }
    });
    apply();
    return getSettings();
  }

  function notify(supplyId, type, title, message, dedupeKey = null) {
    if (!getSettings().notifications_enabled) {
      return;
    }
    stmts.insertNotification.run({
      supply_id: supplyId,
      type,
      title,
      message,
      dedupe_key: dedupeKey,
      created_at: nowIso(),
    });
  }

  function notifyStockChange(before, after) {
    const previous = before ? stockStatus(before.quantity, before.min_stock) : 'available';
    const current = stockStatus(after.quantity, after.min_stock);
    if (previous === current) {
      return;
    }
    if (current === 'out') {
      notify(after.id, 'out', `${after.name} is out of stock`, 'Please restock soon.');
    } else if (previous === 'out') {
      notify(after.id, 'available', `${after.name} is now available`, `${after.quantity} ${after.unit} in stock`);
    } else if (current === 'low') {
      notify(after.id, 'low', `${after.name} is low`, `Only ${after.quantity} ${after.unit} left`);
    }
  }

  function recordHistory(supply, type, amount) {
    const entry = {
      supply_id: supply.id,
      supply_name: supply.name,
      type,
      amount,
      unit: supply.unit,
      title: historyTitle(type, amount, supply.unit, supply.name),
      created_at: nowIso(),
    };
    const info = stmts.insertHistory.run(entry);
    return { id: Number(info.lastInsertRowid), ...entry };
  }

  const checkExpiry = db.transaction(() => {
    if (!getSettings().notifications_enabled) {
      return 0;
    }
    const todayDate = today();
    const rows = stmts.expiringSupplies.all(addDays(todayDate, EXPIRY_WARNING_DAYS));
    let created = 0;
    for (const row of rows) {
      const expired = row.expiry_date < todayDate;
      const state = expired ? 'expired' : 'soon';
      const info = stmts.insertNotification.run({
        supply_id: row.id,
        type: 'expiry',
        title: expired ? `${row.name} has expired` : `${row.name} is near expiration`,
        message: expired ? `Expired on ${formatDate(row.expiry_date)}` : `Expires on ${formatDate(row.expiry_date)}`,
        dedupe_key: `expiry:${row.id}:${row.expiry_date}:${state}`,
        created_at: nowIso(),
      });
      created += info.changes;
    }
    return created;
  });

  function listSupplies(query) {
    const search = V.parseQueryString(query, 'search');
    const category = V.parseQueryString(query, 'category');
    const status = V.parseQueryString(query, 'status');

    if (category && category !== 'All' && !V.CATEGORIES.includes(category)) {
      throw new HttpError(400, 'Invalid category');
    }
    if (status && !V.STATUSES.includes(status)) {
      throw new HttpError(400, 'Invalid status');
    }

    const conditions = [];
    const params = [];
    if (search) {
      conditions.push("name LIKE ? ESCAPE '\\'");
      params.push(`%${escapeLike(search)}%`);
    }
    if (category && category !== 'All') {
      conditions.push('category = ?');
      params.push(category);
    }
    const where = conditions.length > 0 ? `WHERE ${conditions.join(' AND ')}` : '';
    const rows = db
      .prepare(`SELECT * FROM supplies ${where} ORDER BY name COLLATE NOCASE ASC, id ASC`)
      .all(...params);

    let items = rows.map(serializeSupply);
    if (status) {
      items = items.filter((item) => item.status === status);
    }
    return { items, count: items.length };
  }

  function getSupply(id) {
    return serializeSupply(getSupplyRow(id));
  }

  const createSupplyTx = db.transaction((data) => {
    const ts = nowIso();
    const info = stmts.insertSupply.run({
      ...data,
      icon: data.icon || inferIcon(data.name, data.category),
      created_at: ts,
      updated_at: ts,
    });
    const row = getSupplyRow(Number(info.lastInsertRowid));
    recordHistory(row, 'added', row.quantity);
    notifyStockChange(null, row);
    return row;
  });

  function createSupply(body) {
    const data = V.parseSupplyInput(body, { partial: false });
    return serializeSupply(createSupplyTx(data));
  }

  const updateSupplyTx = db.transaction((id, patch) => {
    const before = getSupplyRow(id);
    stmts.updateSupply.run(supplyParams({ ...before, ...patch }, id));
    const after = getSupplyRow(id);
    if (after.quantity !== before.quantity) {
      const delta = after.quantity - before.quantity;
      recordHistory(after, delta > 0 ? 'added' : 'used', Math.abs(delta));
    }
    notifyStockChange(before, after);
    return after;
  });

  function updateSupply(id, body) {
    const patch = V.parseSupplyInput(body, { partial: true });
    if (Object.keys(patch).length === 0) {
      throw new HttpError(400, 'No updatable fields provided');
    }
    return serializeSupply(updateSupplyTx(id, patch));
  }

  function deleteSupply(id) {
    const info = stmts.deleteSupply.run(id);
    if (info.changes === 0) {
      throw new HttpError(404, 'Supply not found');
    }
  }

  const adjustStockTx = db.transaction((id, type, amount) => {
    const before = getSupplyRow(id);
    if (type === 'used' && before.quantity < amount) {
      throw new HttpError(409, 'Insufficient stock', { available: before.quantity, requested: amount });
    }
    const quantity = type === 'added' ? before.quantity + amount : before.quantity - amount;
    if (quantity > 1000000) {
      throw new HttpError(409, 'Quantity limit exceeded', { maximum: 1000000 });
    }
    stmts.updateSupply.run(supplyParams({ ...before, quantity }, id));
    const after = getSupplyRow(id);
    const entry = recordHistory(after, type, amount);
    notifyStockChange(before, after);
    return { after, entry };
  });

  function adjustStock(id, type, body) {
    const amount = V.parseAmount(body);
    const { after, entry } = adjustStockTx(id, type, amount);
    return { supply: serializeSupply(after), history: entry };
  }

  function listHistory(query) {
    const limit = V.parseQueryInteger(query, 'limit', { min: 1, max: 500, fallback: 100 });
    const offset = V.parseQueryInteger(query, 'offset', { min: 0, max: 100000000, fallback: 0 });
    const type = V.parseQueryString(query, 'type');
    const supplyIdRaw = V.parseQueryString(query, 'supply_id');

    if (type && !V.HISTORY_TYPES.includes(type)) {
      throw new HttpError(400, 'Invalid type');
    }
    const conditions = [];
    const params = [];
    if (type) {
      conditions.push('type = ?');
      params.push(type);
    }
    if (supplyIdRaw) {
      const supplyId = V.parseQueryInteger(query, 'supply_id', { min: 1, max: Number.MAX_SAFE_INTEGER, fallback: null });
      conditions.push('supply_id = ?');
      params.push(supplyId);
    }
    const where = conditions.length > 0 ? `WHERE ${conditions.join(' AND ')}` : '';
    const total = db.prepare(`SELECT COUNT(*) AS n FROM usage_history ${where}`).get(...params).n;
    const items = db
      .prepare(
        `SELECT id, supply_id, supply_name, type, amount, unit, title, created_at
         FROM usage_history ${where} ORDER BY created_at DESC, id DESC LIMIT ? OFFSET ?`
      )
      .all(...params, limit, offset);
    return { items, total, limit, offset };
  }

  function listNotifications() {
    checkExpiry();
    const items = stmts.activeNotifications.all();
    return { items, count: items.length };
  }

  function clearNotifications() {
    return { cleared: stmts.dismissAllNotifications.run().changes };
  }

  function dismissNotification(id) {
    const info = stmts.dismissNotification.run(id);
    if (info.changes === 0) {
      if (!stmts.notificationById.get(id)) {
        throw new HttpError(404, 'Notification not found');
      }
    }
  }

  function getDashboard() {
    const supplies = stmts.allSupplies.all().map(serializeSupply);
    const essential = supplies.filter((s) => s.priority === 'Essential');
    const attention = supplies
      .filter((s) => s.status !== 'available')
      .sort((a, b) => (a.status === b.status ? 0 : a.status === 'out' ? -1 : 1))
      .map((s) => ({
        id: s.id,
        name: s.name,
        quantity: s.quantity,
        unit: s.unit,
        status: s.status,
        message: s.status === 'out' ? `${s.name} is out of stock!` : `${s.name} is running low!`,
      }));
    return {
      total_items: supplies.length,
      available: supplies.filter((s) => s.status !== 'out').length,
      low_stock: supplies.filter((s) => s.status === 'low').length,
      out_of_stock: supplies.filter((s) => s.status === 'out').length,
      essential: {
        ready: essential.filter((s) => s.status === 'available' && !s.is_expired).length,
        total: essential.length,
      },
      low_stock_items: attention,
      recent_activity: stmts.recentHistory.all(5),
    };
  }

  function createBackup() {
    return {
      version: 1,
      exported_at: nowIso(),
      settings: getSettings(),
      supplies: stmts.allSupplies.all(),
      usage_history: db.prepare('SELECT * FROM usage_history ORDER BY id ASC').all(),
      notifications: db.prepare('SELECT * FROM notifications ORDER BY id ASC').all(),
    };
  }

  const clearDataTx = db.transaction(() => {
    const notifications = db.prepare('DELETE FROM notifications').run().changes;
    const history = db.prepare('DELETE FROM usage_history').run().changes;
    const supplies = db.prepare('DELETE FROM supplies').run().changes;
    db.prepare("DELETE FROM sqlite_sequence WHERE name IN ('supplies', 'usage_history', 'notifications')").run();
    return { supplies, usage_history: history, notifications };
  });

  function clearData(body) {
    if (!V.isPlainObject(body) || body.confirm !== true) {
      throw new HttpError(400, 'Send {"confirm": true} to clear all data');
    }
    return clearDataTx();
  }

  return {
    listSupplies,
    getSupply,
    createSupply,
    updateSupply,
    deleteSupply,
    adjustStock,
    listHistory,
    listNotifications,
    clearNotifications,
    dismissNotification,
    getSettings,
    updateSettings,
    getDashboard,
    createBackup,
    clearData,
    checkExpiry,
  };
}

module.exports = { createServices, stockStatus };
