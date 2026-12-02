// Adds sample supplies so the app has something to show.
//   npm run seed            (only if the database has no supplies)
//   npm run seed -- --force (add them anyway; duplicates are skipped)
const config = require('../src/config');
const { openDatabase } = require('../src/db');
const { createServices } = require('../src/services');

const db = openDatabase(config.dbPath);
const services = createServices(db);

if (services.listSupplies({}).count > 0 && !process.argv.includes('--force')) {
  console.log('Database already has supplies. Use "npm run seed -- --force" to add the samples anyway.');
  db.close();
  process.exit(0);
}

const samples = [
  { name: 'Sack of rice', category: 'Food', quantity: 3, unit: 'Sacks', priority: 'Essential' },
  { name: 'Drinking Water', category: 'Food', quantity: 5, unit: 'Packs', priority: 'Essential', min_stock: 2, expiry_date: '2027-01-15' },
  { name: 'Canned Goods', category: 'Food', quantity: 2, unit: 'Cans', priority: 'Essential', min_stock: 3 },
  { name: 'First Aid Kit', category: 'Medical', quantity: 2, unit: 'Kits', priority: 'Important', min_stock: 1 },
  { name: 'Flashlight', category: 'Tools', quantity: 4, unit: 'Pieces', priority: 'Important' },
  { name: 'Batteries', category: 'Tools', quantity: 8, unit: 'Pieces', priority: 'Others', min_stock: 4 },
];

let added = 0;
for (const sample of samples) {
  try {
    services.createSupply(sample);
    added += 1;
  } catch (err) {
    console.log(`Skipped "${sample.name}": ${err.message}`);
  }
}
services.checkExpiry();
console.log(`Added ${added} sample supplies.`);
db.close();
