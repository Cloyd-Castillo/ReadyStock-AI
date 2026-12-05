# ReadyStock Backend

REST API for the ReadyStock Flutter app. Node.js 22.13+, Express, SQLite (built-in node:sqlite, nothing to compile).

## Run

    npm install
    npm start

Environment variables: `PORT` (3000), `HOST` (0.0.0.0), `DB_PATH` (./data/readystock.db), `API_KEY` (optional; when set every `/api` route except `/api/health` needs an `x-api-key` header).

Android emulator reaches the host at `http://10.0.2.2:3000`; a physical phone uses the computer's LAN IP. For the Family Sync LAN demo (finding the IP, the Windows firewall rule, checking from the phone) see "Family Sync over Wi-Fi" in the app's `README.md`. The demo uses plain HTTP: put the server behind HTTPS for any real use.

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

## Accounts and family sync (Phase 3)

Optional: the app works fully without an account. These routes use their own sign-in (`Authorization: Bearer <token>`), so they do not need `API_KEY`. Responses are never cached.

| Method | Path | Purpose |
| --- | --- | --- |
| POST | /api/auth/register | Body `{email, name, password}` (password 8–128 characters). Returns `{token, expires_at, user, household}` |
| POST | /api/auth/login | Body `{email, password}`. Same response. Wrong email or password: 401 with the same message |
| POST | /api/auth/logout | Ends this session |
| GET | /api/auth/me | `{user, household}` (household with invite code and member names, or null) |
| POST | /api/households | Body `{name}`. Creates a household with a 6-character invite code; you become owner |
| POST | /api/households/join | Body `{invite_code}` (case and spaces ignored) |
| POST | /api/households/leave | When the owner leaves, the longest-standing member becomes owner; the last member leaving deletes the household and its shared data |
| POST | /api/sync | See below |

- Passwords: `crypto.scrypt` with a random salt. Sessions: random 32-byte token, only its SHA-256 hash is stored, valid 30 days.
- Rate limits (in memory, reset on restart): login 10 per email and 20 per IP per 15 min; register 10 per IP per hour; join 10 per user per 15 min. Over the limit: 429 with `Retry-After`.
- One household per account.

### Sync

`POST /api/sync` with `{cursor, supplies, history, shopping}` (at most 100 supplies, 200 history events and 100 shopping items per request). The server saves them and returns `{cursor, has_more, supplies, history, shopping, aliases}` changed since `cursor`. Keep calling with the new cursor while `has_more` is true.

- Every row has a random 32-hex-character `uid`.
- History events are append-only: an event sent twice is stored once. Quantities are not stored; add up `added` minus `used`.
- Supplies and shopping items: `{uid, updated_at, deleted_at, data}`. The newest `updated_at` wins; a delete is final. When the server keeps its own version, it sends it back.
- Two supplies with the same name (any case) in one household are merged: the later one is listed in `aliases` (`{uid, target_uid}`), marked deleted, and its events move to the first.
- Times more than 5 minutes ahead of the server clock are saved as the server time.

## Rules

- Status: quantity 0 is `out`; quantity at or below a positive `min_stock` is `low`; otherwise `available`.
- Dashboard "Available" counts every item that is not out of stock; "Low Stock" is a subset of it.
- An essential item is "ready" when it is `available`, not low, out or expired.
- Notifications fire on stock status changes and for items expiring within 30 days or already expired, once each.
- Deducting more than the remaining quantity returns 409 and changes nothing.
- Errors are JSON: `{"error": "...", "details": {...}}`.
