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

## Tests

    flutter test
