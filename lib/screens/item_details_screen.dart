import 'package:flutter/material.dart';

import '../api/api_service.dart';
import '../models/models.dart';
import '../utils/format.dart';
import '../utils/insight_text.dart';
import '../utils/strings.dart';
import '../utils/ui_helpers.dart';
import 'add_supply_screen.dart';
import 'tutorial/tutorial_controller.dart';
import 'tutorial/tutorial_target.dart';

class ItemDetailsScreen extends StatefulWidget {
  final Supply supply;

  const ItemDetailsScreen({super.key, required this.supply});

  @override
  State<ItemDetailsScreen> createState() => _ItemDetailsScreenState();
}

class _ItemDetailsScreenState extends State<ItemDetailsScreen> {
  late Supply supply;
  ItemInsight? insight;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    supply = widget.supply;
    _loadInsight();
    tutorial.report(TutorialEvent.itemOpened, widget.supply.id);
  }

  /// Forecast numbers are extra information: if they fail to load, the rest
  /// of the screen still works.
  Future<void> _loadInsight() async {
    try {
      final result = await ApiService.instance.getItemInsight(supply.id);
      if (mounted) setState(() => insight = result);
    } on ApiException {
      if (mounted) setState(() => insight = null);
    }
  }

  /// Asks before a deduction much larger or smaller than usual (it may be a
  /// typo). Returns true to go ahead.
  Future<bool> _confirmUnusual(int amount) async {
    bool unusual;
    try {
      unusual = await ApiService.instance.isUnusualDeduction(supply.id, amount);
    } on ApiException {
      return true; // Never block a deduction because the check failed.
    }
    if (!unusual || !mounted) return true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr('details.unusualTitle')),
        content: Text(
          tr('details.unusualBody', {
            'amount': amount,
            'unit': trLabel(supply.unit),
            'name': supply.name,
          }),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(tr('common.cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(tr('common.continue')),
          ),
        ],
      ),
    );
    return confirmed == true;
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
                setDialogState(() => errorText = tr('details.amountError'));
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
                  labelText: tr('details.amountLabel', {
                    'unit': trLabel(supply.unit),
                  }),
                  errorText: errorText,
                ),
                onSubmitted: (_) => submit(),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: Text(tr('common.cancel')),
                ),
                TextButton(onPressed: submit, child: Text(tr('common.ok'))),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _adjust({required bool add}) async {
    if (busy) return;
    final amount = await _askAmount(
      tr(add ? 'details.addStock' : 'details.deductStock'),
    );
    if (amount == null || !mounted) return;
    if (!add && !await _confirmUnusual(amount)) return;
    if (!mounted) return;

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
      await _loadInsight();
      if (!add) tutorial.report(TutorialEvent.stockDeducted, supply.id);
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
      _loadInsight();
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr('details.deleteTitle')),
        content: Text(tr('details.deleteBody', {'name': supply.name})),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(tr('common.cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              tr('common.delete'),
              style: const TextStyle(color: kRed),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => busy = true);
    try {
      await ApiService.instance.deleteSupply(supply.id);
      if (!mounted) return;
      showMessage(context, tr('details.deleted'));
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
        ? tr('details.noExpiry')
        : formatMonthYear(supply.expiryDate!) +
              (supply.isExpired ? ' (${tr('waste.expired')})' : '');

    return Scaffold(
      backgroundColor: const Color(0xFFF5FAFC),
      appBar: AppBar(
        backgroundColor: kNavy,
        foregroundColor: Colors.white,
        title: Text(tr('details.title')),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: tr('details.edit'),
            onPressed: busy ? null : _edit,
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            tooltip: tr('common.delete'),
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
                        trLabel(supply.priority),
                        priorityColor(supply.priority),
                      ),
                      _statusLabel(
                        statusLabel(supply.status),
                        statusColor(supply.status),
                      ),
                      if (insight?.forecastLow == true)
                        _statusLabel(
                          tr('details.runningOut'),
                          const Color(0xFFFF5F15),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '${trLabel(supply.category)} | ${trLabel(supply.unit)}',
                    style: const TextStyle(color: Colors.black54),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 25),

            // QUANTITY DETAILS
            Text(
              tr('details.stockInfo'),
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.bold,
                color: kNavy,
              ),
            ),
            const SizedBox(height: 12),

            _infoCard(
              tr('details.remaining'),
              '${supply.quantity} ${trLabel(supply.unit)}',
            ),
            _infoCard(
              tr('details.minStock'),
              supply.minStock == null
                  ? tr('details.notSet')
                  : '${supply.minStock} ${trLabel(supply.unit)}',
            ),
            _infoCard(tr('details.expiry'), expiryText),
            if (supply.perPersonDaily != null)
              _infoCard(
                tr('details.dailyNeed'),
                '${formatAmount(supply.perPersonDaily!)} '
                '${trLabel(supply.unit)}',
              ),

            if (insight != null) ..._buildForecast(insight!),

            const SizedBox(height: 25),

            // QUICK ACTIONS
            Text(
              tr('details.quickActions'),
              style: const TextStyle(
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
                    label: Text(tr('details.addStock')),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: kGreen,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TutorialTarget(
                    id: 'details-deduct',
                    child: ElevatedButton.icon(
                      onPressed: (busy || supply.quantity <= 0)
                          ? null
                          : () => _adjust(add: false),
                      icon: const Icon(Icons.remove),
                      label: Text(tr('details.deductStock')),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: kRed,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 25),

            // NOTES
            Text(
              tr('details.notes'),
              style: const TextStyle(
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
                supply.notes.isEmpty ? tr('details.noNotes') : supply.notes,
                style: const TextStyle(color: Colors.black54),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildForecast(ItemInsight insight) {
    return [
      const SizedBox(height: 15),
      Text(
        tr('details.forecast'),
        style: const TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.bold,
          color: kNavy,
        ),
      ),
      const SizedBox(height: 12),
      _infoCard(
        tr('details.averageUse'),
        dailyUsageText(insight.dailyUsage, supply.unit),
      ),
      TutorialTarget(
        id: 'details-forecast',
        child: _infoCard(
          tr('daysLeft.title'),
          supply.quantity <= 0
              ? tr('insight.outOfStock')
              : daysLeftText(insight.daysLeft),
        ),
      ),
      if (insight.wasteFlag)
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF4E0),
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: const Color(0xFFE5A13A)),
          ),
          child: Row(
            children: [
              const Icon(Icons.recycling, color: Color(0xFFE5A13A)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  tr('details.wasteWarning', {
                    'amount': insight.wasteRisk.ceil(),
                    'unit': trLabel(supply.unit),
                  }),
                  style: const TextStyle(color: kNavy),
                ),
              ),
            ],
          ),
        ),
    ];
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
          // Both sides wrap, so long labels (e.g. in Filipino) never overflow.
          Flexible(
            child: Text(
              title,
              style: const TextStyle(color: kNavy, fontWeight: FontWeight.w500),
            ),
          ),
          const SizedBox(width: 12),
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
