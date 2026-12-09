// Plain-text shopping list for sharing (pure Dart).

import '../models/models.dart';
import 'strings.dart';

/// "Water: 3 Bottles", "Batteries: 4", or just "Batteries".
String shoppingLineText(ShoppingItem item) {
  if (item.amount == null) return item.name;
  final unit = item.unit == null ? '' : ' ${trLabel(item.unit!)}';
  return '${item.name}: ${item.amount}$unit';
}

/// The items still to buy, one per line, ready to paste into a chat or SMS.
/// Null when everything is ticked off.
String? shoppingListText(List<ShoppingItem> items) {
  final open = items.where((i) => !i.checked).toList();
  if (open.isEmpty) return null;
  return [
    tr('shopping.shareTitle'),
    for (final i in open) '- ${shoppingLineText(i)}',
  ].join('\n');
}
