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
  final String type; // low | out | available | expiry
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

  const AppSettings({
    required this.notificationsEnabled,
    required this.language,
  });

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    return AppSettings(
      notificationsEnabled: json['notifications_enabled'] as bool,
      language: json['language'] as String,
    );
  }
}
