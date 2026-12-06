# ReadyStock

![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-3.x-0175C2?logo=dart&logoColor=white)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20Web-27B987)
![Storage](https://img.shields.io/badge/Storage-On--device-122F50)

**A household supply and disaster-preparedness tracker that works fully offline.**

---

## Table of Contents

1. [Project Overview](#project-overview)
2. [Objectives](#objectives)
3. [Features](#features)
4. [Screenshots](#screenshots)
5. [Technology Stack](#technology-stack)
6. [Installation Guide](#installation-guide)
7. [Project Structure](#project-structure)
8. [Developers](#developers)
9. [Future Improvements](#future-improvements)

---

## Project Overview

ReadyStock is a mobile inventory app that helps families keep track of the supplies they need at home, especially essentials for emergencies and disasters such as water, food, medicine, and tools.

Users record each supply with its quantity, unit, priority, minimum stock level, and expiration date. The app then works out the stock status automatically (**Available**, **Low Stock**, or **Out of Stock**), warns the user about items that need attention, and keeps a history of every stock change. All data is saved on the device, so the app needs no internet connection or account.

## Objectives

- Give households one place to monitor their emergency and everyday supplies.
- Show at a glance whether a family's **essential supplies** are ready.
- Warn users early about items that are running low, out of stock, or nearing expiration.
- Keep a clear record of when supplies were added or used.
- Provide a simple, fast interface that anyone in the family can use.
- Keep user data private by storing everything on the device.

## Features

**Dashboard**
- Inventory overview: total items, available, low stock, and out of stock counts
- "Essential Supplies" readiness progress (for example, *3/5 Ready!*)
- Alerts for the most urgent low or out-of-stock items
- Recent activity feed

**Inventory Management**
- Add, edit, and delete supplies
- Search by name and filter by category (Disaster Kit, Food, Medical, Tools, Others)
- Priority labels: Essential, Important, Others
- Optional minimum stock level and expiration date
- Notes for each item
- Quick **Add Stock** and **Deduct Stock** actions with validation (cannot deduct more than what is available)
- Duplicate item names are blocked

**Usage History**
- Automatic log of every stock addition and deduction

**Notifications**
- In-app alerts when an item becomes low, runs out, or is available again
- Expiry alerts for items that have expired or will expire within 30 days
- Swipe to dismiss, or clear all

**Settings and Data**
- Turn notifications on or off
- Language preference (English / Filipino)
- Back up all data to the clipboard as JSON
- Clear all data

## Screenshots
 
| Dashboard | Inventory | Add Supply |
|:---:|:---:|:---:|
| <img src="screenshots/dashboard.png" width="250" alt="Dashboard"> | <img src="screenshots/inventory.png" width="250" alt="Inventory"> | <img src="screenshots/add-supply.png" width="250" alt="Add Supply"> |
 
| Usage History | Notifications | Settings |
|:---:|:---:|:---:|
| <img src="screenshots/history.png" width="250" alt="Usage History"> | <img src="screenshots/notifications.png" width="250" alt="Notifications"> | <img src="screenshots/settings.png" width="250" alt="Settings"> |

## Technology Stack

| Area | Technology |
|------|------------|
| Framework | Flutter |
| Language | Dart |
| UI | Material 3 |
| Local storage | `shared_preferences` (the whole database is saved as one JSON string) |
| Architecture | Screens, an on-device data store (`LocalStore`), and plain Dart models |
| Testing | `flutter_test` (unit and widget tests) |
| Linting | `flutter_lints` |
| Platforms | Android, Web |

## Installation Guide

### Prerequisites

- [Flutter SDK](https://docs.flutter.dev/get-started/install) (stable channel)
- Android Studio or VS Code with the Flutter and Dart extensions
- An Android emulator, a physical Android device, or Chrome for web

Check your setup with:

```bash
flutter doctor
```

### Run the app

1. **Clone the repository**

   ```bash
   git clone https://github.com/<your-username>/ReadyStock.git
   cd ReadyStock
   ```

2. **Install dependencies**

   ```bash
   flutter pub get
   ```

3. **Run the app**

   ```bash
   flutter run
   ```

   To run in the browser instead:

   ```bash
   flutter run -d chrome
   ```

### Build an APK

```bash
flutter build apk --release
```

The APK will be at `build/app/outputs/flutter-apk/app-release.apk`.

### Run the tests

```bash
flutter test
```

> **Note:** No server is needed. The app stores its data on the device. The `readystock-backend` folder is a leftover from an earlier version and is not used by the app.

## Project Structure

```
ReadyStock/
├── lib/
│   ├── main.dart                     # App entry point, navigation, dashboard
│   ├── api/
│   │   └── api_service.dart          # Connects the screens to the store (SharedPreferences)
│   ├── data/
│   │   └── store.dart                # LocalStore: all stock rules, history, notifications
│   ├── models/
│   │   └── models.dart               # Supply, HistoryEntry, AppNotification, Dashboard, AppSettings
│   ├── screens/
│   │   ├── inventory_screen.dart     # Search, filter, supply list
│   │   ├── add_supply_screen.dart    # Add / edit form
│   │   ├── item_details_screen.dart  # Item info, add / deduct stock, delete
│   │   ├── usage_history_screen.dart # Stock activity log
│   │   ├── notification_screen.dart  # Alerts
│   │   └── settings_screen.dart      # Preferences, backup, clear data
│   └── utils/
│       ├── format.dart               # Date and time formatting
│       └── ui_helpers.dart           # Colors, icons, shared widgets
├── test/                             # Unit and widget tests
├── android/                          # Android platform code
├── web/                              # Web platform code
├── pubspec.yaml                      # Dependencies
└── README.md
```

## Developers

| Name | Role | GitHub |
|------|------|--------|
| Jade Ann | Lead Developmet | [@imjadead]https://github.com/imjadead |
| Azelle | Database and UI Design | [@zel]https://github.com/heeyzelnut |
| Iroll | Backend | [@NoobIto]https://github.com/Noobit2 |
| Philip | Backend | [@Liph_]https://github.com/Jayughhh |

## Future Improvements

- **User authentication** so each user or family has their own account.
- **Cloud sync** so the whole family can see the current supply levels and know when goods need to be refilled.
- **Shopping list** that shows the user what still needs to be bought, ideally generated from low and out-of-stock items.
- **Push notifications** for low stock and expiry reminders, even when the app is closed.
- **Full Filipino translation** of the app interface.
- **Backup and restore** to a file or cloud storage, not just the clipboard.
- **Barcode scanning** for faster item entry.

---

*ReadyStock: Inventory Management Application*
