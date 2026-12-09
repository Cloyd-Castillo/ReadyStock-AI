// Plain Dart data classes that mirror what the on-device store (lib/data/store.dart) returns.
// No Flutter imports here so they stay easy to unit test.

class Supply {
  final int id;
  final String name;
  final String category;
  final int quantity;
  final String unit;
  final String quantityLabel;
  final String priority;
  final int? minStock;
  final String? expiryDate; // yyyy-MM-dd or null
  final String expiryLabel;
  final bool isExpired;
  final String notes;
  final String icon;
  final String status; // available | low | out
  final double? perPersonDaily; // units one person needs per day, or null
  final bool sample; // created by the tutorial

  const Supply({
    required this.id,
    required this.name,
    required this.category,
    required this.quantity,
    required this.unit,
    required this.quantityLabel,
    required this.priority,
    required this.minStock,
    required this.expiryDate,
    required this.expiryLabel,
    required this.isExpired,
    required this.notes,
    required this.icon,
    required this.status,
    this.perPersonDaily,
    this.sample = false,
  });

  factory Supply.fromJson(Map<String, dynamic> json) {
    return Supply(
      id: json['id'] as int,
      name: json['name'] as String,
      category: json['category'] as String,
      quantity: json['quantity'] as int,
      unit: json['unit'] as String,
      quantityLabel: json['quantity_label'] as String,
      priority: json['priority'] as String,
      minStock: json['min_stock'] as int?,
      expiryDate: json['expiry_date'] as String?,
      expiryLabel: json['expiry_label'] as String,
      isExpired: json['is_expired'] as bool? ?? false,
      notes: json['notes'] as String? ?? '',
      icon: json['icon'] as String? ?? 'default',
      status: json['status'] as String,
      perPersonDaily: (json['per_person_daily'] as num?)?.toDouble(),
      sample: json['sample'] as bool? ?? false,
    );
  }
}

class HistoryEntry {
  final int id;
  final String supplyName;
  final String type; // added | used
  final int amount;
  final String unit;
  final String title;
  final DateTime createdAt;

  const HistoryEntry({
    required this.id,
    required this.supplyName,
    required this.type,
    required this.amount,
    required this.unit,
    required this.title,
    required this.createdAt,
  });

  bool get isAdded => type == 'added';

  factory HistoryEntry.fromJson(Map<String, dynamic> json) {
    return HistoryEntry(
      id: json['id'] as int,
      supplyName: json['supply_name'] as String,
      type: json['type'] as String,
      amount: json['amount'] as int,
      unit: json['unit'] as String,
      title: json['title'] as String,
      createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
    );
  }
}

class AppNotification {
  final int id;
  // low | out | available | expiry | forecast | waste | disaster_alert |
  // sync_conflict
  final String type;
  final String title;
  final String message;
  final DateTime createdAt;

  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.message,
    required this.createdAt,
  });

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    return AppNotification(
      id: json['id'] as int,
      type: json['type'] as String,
      title: json['title'] as String,
      message: json['message'] as String,
      createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
    );
  }
}

class AttentionItem {
  final int id;
  final String name;
  final String status; // low | out
  final String message;

  const AttentionItem({
    required this.id,
    required this.name,
    required this.status,
    required this.message,
  });

  factory AttentionItem.fromJson(Map<String, dynamic> json) {
    return AttentionItem(
      id: json['id'] as int,
      name: json['name'] as String,
      status: json['status'] as String,
      message: json['message'] as String,
    );
  }
}

class Dashboard {
  final int totalItems;
  final int available;
  final int lowStock;
  final int outOfStock;
  final int essentialReady;
  final int essentialTotal;
  final List<AttentionItem> attention;
  final List<HistoryEntry> recentActivity;

  const Dashboard({
    required this.totalItems,
    required this.available,
    required this.lowStock,
    required this.outOfStock,
    required this.essentialReady,
    required this.essentialTotal,
    required this.attention,
    required this.recentActivity,
  });

  factory Dashboard.fromJson(Map<String, dynamic> json) {
    final essential = json['essential'] as Map<String, dynamic>;
    return Dashboard(
      totalItems: json['total_items'] as int,
      available: json['available'] as int,
      lowStock: json['low_stock'] as int,
      outOfStock: json['out_of_stock'] as int,
      essentialReady: essential['ready'] as int,
      essentialTotal: essential['total'] as int,
      attention: (json['low_stock_items'] as List)
          .map((e) => AttentionItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      recentActivity: (json['recent_activity'] as List)
          .map((e) => HistoryEntry.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class AppSettings {
  final bool notificationsEnabled;
  final String language;
  final int householdSize;
  final int targetDays;
  final bool disasterMode;
  final int tutorialVersionDone;

  /// F7: Philippine region code (see `phRegions`), or null when not set.
  final String? region;

  const AppSettings({
    required this.notificationsEnabled,
    required this.language,
    this.householdSize = 4,
    this.targetDays = 3,
    this.disasterMode = false,
    this.tutorialVersionDone = 0,
    this.region,
  });

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    return AppSettings(
      notificationsEnabled: json['notifications_enabled'] as bool,
      language: json['language'] as String,
      householdSize: json['household_size'] as int? ?? 4,
      targetDays: json['target_days'] as int? ?? 3,
      disasterMode: json['disaster_mode'] as bool? ?? false,
      tutorialVersionDone: json['tutorial_version_done'] as int? ?? 0,
      region: json['region'] as String?,
    );
  }
}

/// F8/F9: the signed-in account on this phone, without the token.
class SyncAccount {
  final String serverUrl;
  final String email;
  final String name;

  /// Null until the user creates or joins a household.
  final HouseholdInfo? household;

  const SyncAccount({
    required this.serverUrl,
    required this.email,
    required this.name,
    this.household,
  });

  factory SyncAccount.fromJson(Map<String, dynamic> json) {
    final household = json['household'];
    return SyncAccount(
      serverUrl: json['server_url'] as String,
      email: json['email'] as String,
      name: json['name'] as String,
      household: household is Map
          ? HouseholdInfo.fromJson(Map<String, dynamic>.from(household))
          : null,
    );
  }
}

class HouseholdInfo {
  final String name;
  final String inviteCode;

  /// `owner` or `member`.
  final String role;
  final List<HouseholdMember> members;

  const HouseholdInfo({
    required this.name,
    required this.inviteCode,
    required this.role,
    this.members = const [],
  });

  factory HouseholdInfo.fromJson(Map<String, dynamic> json) => HouseholdInfo(
    name: json['name'] as String,
    inviteCode: json['invite_code'] as String,
    role: json['role'] as String,
    members: [
      for (final m in (json['members'] as List?) ?? [])
        HouseholdMember(
          name: (m as Map)['name'] as String,
          role: m['role'] as String,
        ),
    ],
  );
}

class HouseholdMember {
  final String name;
  final String role;

  const HouseholdMember({required this.name, required this.role});
}

/// F9: when this phone last synced and how much is waiting to be sent.
class SyncStatus {
  final DateTime? lastSyncedAt;
  final int pending;

  const SyncStatus({this.lastSyncedAt, this.pending = 0});
}

/// F7: when typhoon data was last read from GDACS.
class TyphoonStatus {
  /// Null when it has never been checked (e.g. always offline).
  final DateTime? checkedAt;

  /// Region code, or null when not set.
  final String? region;

  const TyphoonStatus({this.checkedAt, this.region});
}

/// Forecast and readiness numbers for one supply.
class ItemInsight {
  final int supplyId;
  final String name;
  final String priority;
  final int quantity;
  final String unit;
  final String icon;
  final String category;

  /// Average units used per day (0 when there is no usage yet).
  final double dailyUsage;

  /// Estimated days until it runs out, or null when there is no usage yet.
  final double? daysLeft;

  /// True when it is expected to run out in under 3 days.
  final bool forecastLow;

  final double? perPersonDaily;

  /// Units the household needs for the target days, or null without a
  /// daily need per person.
  final double? requiredUnits;

  /// Units missing to reach [requiredUnits] (0 when covered or unknown).
  final double shortfall;

  final int? daysToExpiry;
  final bool isExpired;

  /// Units likely to expire before they are used.
  final double wasteRisk;
  final bool wasteFlag;

  /// How urgently it needs attention (0 = not urgent).
  final double urgency;

  /// Suggested whole units per day in disaster mode, or null outside it.
  final int? rationPerDay;

  const ItemInsight({
    required this.supplyId,
    required this.name,
    required this.priority,
    required this.quantity,
    required this.unit,
    required this.icon,
    required this.category,
    required this.dailyUsage,
    required this.daysLeft,
    required this.forecastLow,
    required this.perPersonDaily,
    required this.requiredUnits,
    required this.shortfall,
    required this.daysToExpiry,
    required this.isExpired,
    required this.wasteRisk,
    required this.wasteFlag,
    required this.urgency,
    required this.rationPerDay,
  });
}

/// Everything the Readiness Assistant shows.
class ReadinessReport {
  /// Readiness score from 0 to 100, or null when no item has a daily need.
  final double? score;

  /// True when [score] is below the warning level.
  final bool warning;
  final int householdSize;
  final int targetDays;
  final bool disasterMode;

  /// All supplies, in name order.
  final List<ItemInsight> items;

  /// Items running out before the target days, most urgent first.
  final List<ItemInsight> urgent;

  /// Items below what the household needs: highest priority first, then
  /// largest shortfall.
  final List<ItemInsight> restock;

  /// Disaster mode only: items that will not last the target days.
  final List<ItemInsight> rations;

  /// Items likely to expire before they are used.
  final List<ItemInsight> wasteRisk;

  const ReadinessReport({
    required this.score,
    required this.warning,
    required this.householdSize,
    required this.targetDays,
    required this.disasterMode,
    required this.items,
    required this.urgent,
    required this.restock,
    required this.rations,
    required this.wasteRisk,
  });
}

/// A Water or Food supply the ration planner (F11) works with.
class RationPlanItem {
  final int supplyId;
  final String name;
  final String unit;

  /// 'water' or 'food'.
  final String group;

  /// Usable units (0 when expired).
  final int quantity;
  final double perPersonDaily;

  const RationPlanItem({
    required this.supplyId,
    required this.name,
    required this.unit,
    required this.group,
    required this.quantity,
    required this.perPersonDaily,
  });
}

/// Ration levels for one day, in percent of the full daily need.
class RationDay {
  final int day;
  final int waterPercent;
  final int foodPercent;

  const RationDay({
    required this.day,
    required this.waterPercent,
    required this.foodPercent,
  });
}

/// Consecutive days with the same ration levels ("Day 1–2: 100%, 100%").
class RationStep {
  final int firstDay;
  final int lastDay;
  final int waterPercent;
  final int foodPercent;

  const RationStep({
    required this.firstDay,
    required this.lastDay,
    required this.waterPercent,
    required this.foodPercent,
  });
}

/// The F11 ration plan: daily water and food levels until relief arrives.
class RationPlan {
  /// Days until relief or resupply (H).
  final int reliefDays;
  final int householdSize;
  final List<RationPlanItem> items;

  /// False when no plan keeps every item in stock until [reliefDays].
  final bool feasible;

  /// One entry per day; empty when not [feasible].
  final List<RationDay> days;

  /// Total hardship of the plan (search step costs added up).
  final double cost;

  /// States the search expanded (for the BFS vs UCS comparison).
  final int expanded;

  /// Items that cannot last [reliefDays] even at the lowest ration.
  final List<RationPlanItem> shortItems;

  const RationPlan({
    required this.reliefDays,
    required this.householdSize,
    required this.items,
    required this.feasible,
    required this.days,
    required this.cost,
    required this.expanded,
    required this.shortItems,
  });

  bool get hasWater => items.any((i) => i.group == 'water');
  bool get hasFood => items.any((i) => i.group == 'food');

  /// [days] with runs of equal levels merged.
  List<RationStep> get steps {
    final out = <RationStep>[];
    for (final d in days) {
      final last = out.isEmpty ? null : out.last;
      if (last != null &&
          last.waterPercent == d.waterPercent &&
          last.foodPercent == d.foodPercent) {
        out[out.length - 1] = RationStep(
          firstDay: last.firstDay,
          lastDay: d.day,
          waterPercent: d.waterPercent,
          foodPercent: d.foodPercent,
        );
      } else {
        out.add(
          RationStep(
            firstDay: d.day,
            lastDay: d.day,
            waterPercent: d.waterPercent,
            foodPercent: d.foodPercent,
          ),
        );
      }
    }
    return out;
  }
}

/// One line on the shopping list: a restock item (from the readiness
/// report) or an item the user added.
class ShoppingItem {
  /// Set for restock items.
  final int? supplyId;

  /// Set for items the user added.
  final int? manualId;
  final String name;

  /// Units to buy, or null when not given.
  final int? amount;
  final String? unit;

  /// Restock items only: units on hand and units needed.
  final int? have;
  final double? need;
  final bool checked;

  const ShoppingItem({
    this.supplyId,
    this.manualId,
    required this.name,
    this.amount,
    this.unit,
    this.have,
    this.need,
    required this.checked,
  });

  bool get isManual => manualId != null;

  /// Stable id for widgets and check-off: `supply-3` or `manual-2`.
  String get key => isManual ? 'manual-$manualId' : 'supply-$supplyId';
}
