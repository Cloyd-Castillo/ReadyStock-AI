# ReadyStock

Flutter app for tracking emergency supplies. Everything is stored **on the phone**
(no server, no Node/npm needed). Works offline.

## Run

    flutter pub get
    flutter run                 # pick your emulator or a USB-connected phone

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

Settings > Load Demo Data fills the app with 90 days of sample supplies and usage, moved so they end today. The step-by-step walkthrough is in `docs/demo-script.md`. The data comes from `analysis/make_sample_data.py`, which also feeds the notebook in `analysis/`.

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

    flutter test
