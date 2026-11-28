# ReadyStock Backend

REST API for the ReadyStock Flutter app. Node.js 22.13+, Express, SQLite (built-in node:sqlite, nothing to compile).

## Run

    npm install
    npm start

Environment variables: `PORT` (3000), `HOST` (0.0.0.0), `DB_PATH` (./data/readystock.db), `API_KEY` (optional; when set every `/api` route except `/api/health` needs an `x-api-key` header).

Android emulator reaches the host at `http://10.0.2.2:3000`; a physical phone uses the computer's LAN IP.

## Test

    npm test

## Endpoints

| Method | Path | Purpose |
| --- | --- | --- |
| GET | /api/health | Liveness check |
| GET | /api/dashboard | Counts, essential readiness, low-stock list, recent activity |
| GET | /api/supplies?search=&category=&status= | List and filter (category All = no filter) |
| POST | /api/supplies | Create (name, quantity required) |
| GET | /api/supplies/:id | One supply |
| PATCH | /api/supplies/:id | Partial update |
| DELETE | /api/supplies/:id | Delete (history is kept) |
| POST | /api/supplies/:id/add-stock | Body `{"amount": n}`, default 1 |
| POST | /api/supplies/:id/deduct-stock | Body `{"amount": n}`, default 1 |
| GET | /api/history?limit=&offset=&type=&supply_id= | Usage history, newest first |
| GET | /api/notifications | Active notifications |
| DELETE | /api/notifications | Clear all |
| DELETE | /api/notifications/:id | Dismiss one |
| GET / PATCH | /api/settings | `notifications_enabled`, `language` |
| GET | /api/backup | Full JSON export |
| POST | /api/data/clear | Body `{"confirm": true}`; wipes supplies, history, notifications |

## Rules

- Status: quantity 0 is `out`; quantity at or below a positive `min_stock` is `low`; otherwise `available`.
- Dashboard "Available" counts every item that is not out of stock; "Low Stock" is a subset of it.
- An essential item is "ready" when it is `available`, not low, out or expired.
- Notifications fire on stock status changes and for items expiring within 30 days or already expired, once each.
- Deducting more than the remaining quantity returns 409 and changes nothing.
- Errors are JSON: `{"error": "...", "details": {...}}`.
