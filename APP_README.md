<p align="center"><img src="assets/logo/readystock_logo.png" alt="ReadyStock logo" width="360"></p>

# ReadyStock: app documentation

ReadyStock is a Flutter app for tracking a household's emergency supplies. Everything
is stored **on the phone** and works offline. No server or account is needed. The only
exception is the optional Family Sync, which uses a small server on a laptop (see below).

| | |
|---|---|
| Original app | **Team Druzhna** (3rd year, CS 3104): Aguilar, Azelle Ann; Cobales, Jade Ann; Vinluan, Joshua Philip; Fabellar, Frances Iroll. Repository: [heeyzelnut/ReadyStock](https://github.com/heeyzelnut/ReadyStock) |
| AI and Data Science additions | **Team SSNA** (4th year, CS 4102): Jaycee Andal, Cloyd Castillo, Paul Andrew Macatangay, Josh Medina |
| AI Final Project | [Cloyd-Castillo/ReadyStock-AI](https://github.com/Cloyd-Castillo/ReadyStock-AI) |
| Data Science Final Project | [fettiwaa/ReadyStock-DS](https://github.com/fettiwaa/ReadyStock-DS) |

Both repositories contain the **same app** (same code, same APK). Only their main README
and the files in `analysis/` differ. This file is the same in both.

## Features

The original app tracks supplies, stock changes, low/out-of-stock alerts and usage
history. The 4th-year team added the following.

### AI and data science features

- **Days-left forecast.** It estimates how many days each item will last from its usage
  history. The estimate shows on the item's details and drives the "likely to run out
  soon" and "likely to expire before you use it" alerts. Use "Deduct Stock" whenever you
  use an item, and the estimate appears.
- **Unusual amount check.** If you add or deduct far more than usual, the app asks you
  to confirm first.
- **Readiness score.** Tap the Readiness card on the dashboard to open it. It shows
  whether your supplies cover your household for the number of days you're preparing
  for. Set the household size and the number of days in Settings, and set a "daily need
  per person" on your important items.
- **Shopping list.** It's on the Readiness screen. Items you're short of are added
  automatically with how many to buy, and you can add your own. Tick items off as you
  shop, and tap "Copy to Share" to paste the list into a message.
- **Disaster Mode and ration plan.** Turn on Disaster Mode in Settings and enter how
  many days until help arrives. The app then plans daily water and food rations that
  last until then with the smallest cuts, using uniform-cost search. If no plan lasts,
  it lists what to restock.
- **Typhoon alerts.** Choose your region in Settings. The app checks the GDACS feed at
  most once an hour (it needs internet) and notifies you about storms near you. Always
  follow PAGASA advisories as well.
- **Load Demo Data.** In Settings. It fills the app with 90 days of sample data for a
  demo.

How the AI features work is documented in the AI repository's README, and the typhoon
data analysis in the Data Science repository's README (links above).

### Extra features (not part of the AI or DS final projects)

- **English and Filipino.** Go to Settings > Language. The whole app switches right
  away.
- **Tutorial and Help & Guide.** A first-run tutorial walks through the app. Settings >
  Help & Guide has searchable guides, common problems, and a way to replay the tutorial.
- **Family Sync (optional).** Members of a household share one inventory through a
  server on the same Wi-Fi. Setup is below.

## Screenshots

First-run tutorial, on an Android phone:

| Dashboard | Days left | Readiness | Family Sync |
|---|---|---|---|
| <img src="screenshots/tutorial_dashboard.png" width="200"> | <img src="screenshots/tutorial_days_left.png" width="200"> | <img src="screenshots/tutorial_readiness.png" width="200"> | <img src="screenshots/tutorial_family_sync.png" width="200"> |

With the demo data loaded:

| Item details | Readiness | Ration plan | Notifications |
|---|---|---|---|
| <img src="screenshots/03_item_rice.png" width="200"> | <img src="screenshots/06_readiness.png" width="200"> | <img src="screenshots/07_relief_plan.png" width="200"> | <img src="screenshots/08_notifications.png" width="200"> |

## Run

    flutter pub get
    flutter run                 # pick your emulator or a USB-connected phone

## Download

Get the ready-made APK (`ReadyStock-v1.0.0.apk`) from either v1.0.0 release. Both hold
the same file:
[ReadyStock-DS](https://github.com/fettiwaa/ReadyStock-DS/releases/tag/v1.0.0) or
[ReadyStock-AI](https://github.com/Cloyd-Castillo/ReadyStock-AI/releases/tag/v1.0.0).
Open it on the phone and allow "install from unknown sources" when asked. It is a demo
build signed with a debug key.

## Build an APK to install on any Android phone

    flutter build apk --release

The file is at `build/app/outputs/flutter-apk/app-release.apk`. Copy it to the
phone and open it (allow "install from unknown sources" when asked).

## Notes

- Data is saved per device. Uninstalling the app deletes it, and phones do not
  share data with each other. Settings > Back Up copies a JSON export to the clipboard.
- All logic (stock status, low/out/expiry notifications, history, dashboard numbers)
  is in `lib/data/store.dart`. The screens call it through `ApiService.instance`.

## Class demo

Settings > Load Demo Data fills the app with 90 days of sample supplies and usage, moved so they end today. The data comes from `analysis/make_sample_data.py`, which also feeds the notebook in `analysis/`.

## Family Sync over Wi-Fi (demo)

Family Sync is optional. One laptop runs `readystock-backend`, and phones on the same
Wi-Fi connect to it. Run these steps in PowerShell on Windows.

1. Install Node.js 22.13 or newer from nodejs.org, then start the server:

       cd readystock-backend
       npm ci
       npm start

   It prints `ReadyStock API listening on http://0.0.0.0:3000`. Keep the window open.

2. Find the laptop's Wi-Fi address (for example `192.168.1.10`):

       Get-NetIPAddress -AddressFamily IPv4 -InterfaceAlias Wi-Fi | Select-Object IPAddress

   `ipconfig` shows it too, as "IPv4 Address" under the Wi-Fi adapter. The address
   can change when you join another network.

3. Let phones reach port 3000. Run this in PowerShell **as Administrator**:

       Get-NetConnectionProfile          # NetworkCategory should be Private
       New-NetFirewallRule -DisplayName "ReadyStock demo (TCP 3000)" -Direction Inbound `
         -Protocol TCP -LocalPort 3000 -Action Allow -Profile Private

   If the Wi-Fi is listed as Public, change it to Private in Windows Settings (Network &
   internet > Wi-Fi > your network) only on a network you trust, such as your home.
   To remove the rule later:

       Remove-NetFirewallRule -DisplayName "ReadyStock demo (TCP 3000)"

4. Check from the phone: open `http://192.168.1.10:3000/api/health` in its browser. It
   should show `{"status":"ok"}`.

5. In the app, open Settings > Family Sync and enter the address with the port,
   e.g. `192.168.1.10:3000`. Create an account, then:
   - one person creates a household and shares the 6-character invite code;
   - everyone else joins with that code.

   The Android emulator reaches the laptop at `10.0.2.2:3000`.

**Demo only.** The app talks to the server over plain HTTP, so traffic on the Wi-Fi is
not encrypted. To allow it, `android/app/src/main/res/xml/network_security_config.xml`
permits cleartext in every build, because Android cannot limit it to LAN addresses.
The GDACS typhoon feed stays HTTPS-only. A real deployment needs the API served over
HTTPS, and that exception removed. Server details and endpoints are in
`readystock-backend/README.md`.

## Tests

    flutter test                      # app
    cd readystock-backend; npm test   # Family Sync server
