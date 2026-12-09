const crypto = require('crypto');
const express = require('express');
const cors = require('cors');
const { HttpError, parseId } = require('./util');
const { createServices } = require('./services');
const { createFamilyRouter } = require('./family/routes');

function safeEqual(a, b) {
  const left = Buffer.from(String(a));
  const right = Buffer.from(String(b));
  return left.length === right.length && crypto.timingSafeEqual(left, right);
}

function createApp({ db, apiKey = '', now } = {}) {
  const services = createServices(db, { now });
  const app = express();

  app.disable('x-powered-by');
  app.use(cors());
  app.use(express.json({ limit: '100kb' }));

  app.get('/api/health', (req, res) => {
    db.prepare('SELECT 1').get();
    res.json({ status: 'ok' });
  });

  // Phase 3 accounts and family sync: own bearer-token login, so before the API key.
  app.use('/api', createFamilyRouter(db, { now }));

  if (apiKey) {
    app.use('/api', (req, res, next) => {
      const provided = req.get('x-api-key');
      if (typeof provided !== 'string' || !safeEqual(provided, apiKey)) {
        return next(new HttpError(401, 'Invalid or missing API key'));
      }
      next();
    });
  }

  app.get('/api/dashboard', (req, res) => {
    res.json(services.getDashboard());
  });

  app.get('/api/supplies', (req, res) => {
    res.json(services.listSupplies(req.query));
  });

  app.post('/api/supplies', (req, res) => {
    res.status(201).json(services.createSupply(req.body));
  });

  app.get('/api/supplies/:id', (req, res) => {
    res.json(services.getSupply(parseId(req.params.id)));
  });

  app.patch('/api/supplies/:id', (req, res) => {
    res.json(services.updateSupply(parseId(req.params.id), req.body));
  });

  app.delete('/api/supplies/:id', (req, res) => {
    services.deleteSupply(parseId(req.params.id));
    res.status(204).end();
  });

  app.post('/api/supplies/:id/add-stock', (req, res) => {
    res.json(services.adjustStock(parseId(req.params.id), 'added', req.body));
  });

  app.post('/api/supplies/:id/deduct-stock', (req, res) => {
    res.json(services.adjustStock(parseId(req.params.id), 'used', req.body));
  });

  app.get('/api/history', (req, res) => {
    res.json(services.listHistory(req.query));
  });

  app.get('/api/notifications', (req, res) => {
    res.json(services.listNotifications());
  });

  app.delete('/api/notifications', (req, res) => {
    res.json(services.clearNotifications());
  });

  app.delete('/api/notifications/:id', (req, res) => {
    services.dismissNotification(parseId(req.params.id));
    res.status(204).end();
  });

  app.get('/api/settings', (req, res) => {
    res.json(services.getSettings());
  });

  app.patch('/api/settings', (req, res) => {
    res.json(services.updateSettings(req.body));
  });

  app.get('/api/backup', (req, res) => {
    res.set('Content-Disposition', 'attachment; filename="readystock-backup.json"');
    res.json(services.createBackup());
  });

  app.post('/api/data/clear', (req, res) => {
    res.json(services.clearData(req.body));
  });

  app.use((req, res, next) => {
    next(new HttpError(404, 'Route not found'));
  });

  app.use((err, req, res, next) => {
    if (res.headersSent) {
      return next(err);
    }
    if (err instanceof HttpError) {
      const body = { error: err.message };
      if (err.details) {
        body.details = err.details;
      }
      return res.status(err.status).json(body);
    }
    if (err.type === 'entity.parse.failed') {
      return res.status(400).json({ error: 'Malformed JSON body' });
    }
    if (err.type === 'entity.too.large') {
      return res.status(413).json({ error: 'Request body too large' });
    }
    if (err.errcode === 2067 || (typeof err.message === 'string' && err.message.includes('UNIQUE constraint failed'))) {
      return res.status(409).json({ error: 'A supply with this name already exists' });
    }
    if (Number.isInteger(err.status) && err.status >= 400 && err.status < 500 && err.expose) {
      return res.status(err.status).json({ error: err.message });
    }
    console.error(err);
    return res.status(500).json({ error: 'Internal server error' });
  });

  return { app, services };
}

module.exports = { createApp };
