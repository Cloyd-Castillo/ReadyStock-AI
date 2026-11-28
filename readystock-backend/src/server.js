const config = require('./config');
const { openDatabase } = require('./db');
const { createApp } = require('./app');

const db = openDatabase(config.dbPath);
const { app, services } = createApp({ db, apiKey: config.apiKey });

services.checkExpiry();
const expiryTimer = setInterval(() => {
  try {
    services.checkExpiry();
  } catch (err) {
    console.error(err);
  }
}, 60 * 60 * 1000);
expiryTimer.unref();

const server = app.listen(config.port, config.host, () => {
  console.log(`ReadyStock API listening on http://${config.host}:${config.port}`);
});

function shutdown() {
  clearInterval(expiryTimer);
  server.close(() => {
    db.close();
    process.exit(0);
  });
  setTimeout(() => process.exit(1), 5000).unref();
}

process.on('SIGINT', shutdown);
process.on('SIGTERM', shutdown);
