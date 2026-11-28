const path = require('path');

const port = Number.parseInt(process.env.PORT || '3000', 10);

module.exports = {
  port: Number.isInteger(port) && port > 0 && port < 65536 ? port : 3000,
  host: process.env.HOST || '0.0.0.0',
  dbPath: process.env.DB_PATH || path.join(__dirname, '..', 'data', 'readystock.db'),
  apiKey: process.env.API_KEY || '',
};
