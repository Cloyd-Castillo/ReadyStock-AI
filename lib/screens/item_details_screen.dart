import 'package:flutter/material.dart';

import '../api/api_service.dart';
import '../models/models.dart';
import '../utils/ui_helpers.dart';
import 'add_supply_screen.dart';

class ItemDetailsScreen extends StatefulWidget {
  final Supply supply;

  const ItemDetailsScreen({super.key, required this.supply});

  @override
  State<ItemDetailsScreen> createState() => _ItemDetailsScreenState();
}

class _ItemDetailsScreenState extends State<ItemDetailsScreen> {
  late Supply supply;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    supply = widget.supply;
  }

  Future<int?> _askAmount(String title) {
    final controller = TextEditingController(text: '1');
    return showDialog<int>(
      context: context,
      builder: (dialogContext) {
        String? errorText;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            void submit() {
              final value = int.tryParse(controller.text.trim());
              if (value == null || value < 1 || value > 1000000) {
                setDialogState(
                  () => errorText = 'Enter a whole number of 1 or more.',
                );
                return;
              }
              Navigator.pop(dialogContext, value);
            }

            return AlertDialog(
              title: Text(title),
              content: TextField(
                controller: controller,
                autofocus: true,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Amount (${supply.unit})',
                  errorText: errorText,
                ),
                onSubmitted: (_) => submit(),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                TextButton(onPressed: submit, child: const Text('OK')),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _adjust({required bool add}) async {
    if (busy) return;
    final amount = await _askAmount(add ? 'Add Stock' : 'Deduct Stock');
    if (amount == null || !mounted) return;

    setState(() => busy = true);
    try {
      final updated = add
          ? await ApiService.instance.addStock(supply.id, amount)
          : await ApiService.instance.deductStock(supply.id, amount);
      if (!mounted) return;
      setState(() {
        supply = updated;
        busy = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => busy = false);
      showMessage(context, e.message);
    }
  }

  Future<void> _edit() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (context) => AddSupplyScreen(supply: supply)),
    );
    if (saved != true || !mounted) return;
    try {
      final fresh = await ApiService.instance.getSupply(supply.id);
      if (mounted) setState(() => supply = fresh);
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete supply?'),
        content: Text(
          '"${supply.name}" will be removed. Its usage history is kept.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete', style: TextStyle(color: kRed)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => busy = true);
    try {
      await ApiService.instance.deleteSupply(supply.id);
      if (!mounted) return;
      showMessage(context, 'Supply deleted.');
      Navigator.pop(context);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => busy = false);
      showMessage(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final expiryText = supply.expiryDate == null
        ? 'No Exp. Date'
        : supply.expiryLabel.replaceFirst('Exp: ', '') +
              (supply.isExpired ? ' (Expired)' : '');

    return Scaffold(
      backgroundColor: const Color(0xFFF5FAFC),
      appBar: AppBar(
        backgroundColor: kNavy,
        foregroundColor: Colors.white,
        title: const Text('Item Details'),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'Edit',
            onPressed: busy ? null : _edit,
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            tooltip: 'Delete',
            onPressed: busy ? null : _delete,
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ITEM INFORMATION
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: kCardBlue,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                children: [
                  Icon(supplyIcon(supply.icon), size: 55, color: kNavy),
                  const SizedBox(height: 12),
                  Text(
                    supply.name,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.bold,
                      color: kNavy,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _statusLabel(
                        supply.priority,
                        priorityColor(supply.priority),
                      ),
                      _statusLabel(
                        statusLabel(supply.status),
                        statusColor(supply.status),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '${supply.category} | ${supply.unit}',
                    style: const TextStyle(color: Colors.black54),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 25),

            // QUANTITY DETAILS
            const Text(
              'Stock Information',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.bold,
                color: kNavy,
              ),
            ),
            const SizedBox(height: 12),

            _infoCard('Remaining Quantity', supply.quantityLabel),
            _infoCard(
              'Minimum Stock',
              supply.minStock == null
                  ? 'Not set'
                  : '${supply.minStock} ${supply.unit}',
            ),
            _infoCard('Expiration Date', expiryText),

            const SizedBox(height: 25),

            // QUICK ACTIONS
            const Text(
              'Quick Actions',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.bold,
                color: kNavy,
              ),
            ),
            const SizedBox(height: 12),

            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: busy ? null : () => _adjust(add: true),
                    icon: const Icon(Icons.add),
                    label: const Text('Add Stock'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: kGreen,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: (busy || supply.quantity <= 0)
                        ? null
                        : () => _adjust(add: false),
                    icon: const Icon(Icons.remove),
                    label: const Text('Deduct Stock'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: kRed,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 25),

            // NOTES
            const Text(
              'Notes',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.bold,
                color: kNavy,
              ),
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: kCardBlue),
              ),
              child: Text(
                supply.notes.isEmpty ? 'No notes.' : supply.notes,
                style: const TextStyle(color: Colors.black54),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statusLabel(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _infoCard(String title, String value) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: kCardBlue),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: const TextStyle(color: kNavy, fontWeight: FontWeight.w500),
          ),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.bold, color: kNavy),
            ),
          ),
        ],
      ),
    );
  }
}
