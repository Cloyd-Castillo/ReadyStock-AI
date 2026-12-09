import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/api_service.dart';
import '../models/models.dart';
import '../utils/format.dart';
import '../utils/insight_text.dart';
import '../utils/shopping_text.dart';
import '../utils/strings.dart';
import '../utils/ui_helpers.dart';
import 'item_details_screen.dart';

/// F6 Readiness Assistant: everything the ReadyStock agent knows, on one
/// screen. Reuses the readiness report; no formulas of its own.
class ReadinessScreen extends StatefulWidget {
  const ReadinessScreen({super.key});

  @override
  State<ReadinessScreen> createState() => _ReadinessScreenState();
}

class _ReadinessScreenState extends State<ReadinessScreen> {
  static const int _urgentShown = 3;

  static const int _minReliefDays = 1;
  static const int _maxReliefDays = 30;

  ReadinessReport? report;

  /// F11 plan, loaded only in disaster mode.
  RationPlan? plan;

  /// Days until relief chosen on this screen; null = target days.
  int? reliefDays;

  /// I4: restock items plus items the user added.
  List<ShoppingItem> shopping = [];

  /// F7: when storms were last checked.
  TyphoonStatus? typhoon;
  bool loading = true;
  bool saving = false;
  String? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool showSpinner = true}) async {
    if (showSpinner) {
      setState(() {
        loading = true;
        error = null;
      });
    }
    try {
      final result = await ApiService.instance.getReadiness();
      final rations = result.disasterMode
          ? await ApiService.instance.getRationPlan(reliefDays: reliefDays)
          : null;
      final list = await ApiService.instance.getShoppingList();
      final storms = await ApiService.instance.getTyphoonStatus();
      if (!mounted) return;
      setState(() {
        report = result;
        plan = rations;
        shopping = list;
        typhoon = storms;
        loading = false;
        error = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        error = e.message;
      });
    }
  }

  /// Pull to refresh: also checks for storms (F7; at most once an hour).
  Future<void> _refresh() async {
    try {
      await ApiService.instance.checkTyphoons();
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
    await _load(showSpinner: false);
  }

  Future<void> _setDisasterMode(bool value) async {
    setState(() => saving = true);
    try {
      await ApiService.instance.updateSettings({'disaster_mode': value});
      await _load(showSpinner: false);
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  /// Runs a shopping list change, then reloads the list.
  Future<void> _updateShopping(Future<void> Function() change) async {
    try {
      await change();
      final list = await ApiService.instance.getShoppingList();
      if (mounted) setState(() => shopping = list);
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  Future<void> _addShoppingItem() async {
    final body = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const _AddShoppingDialog(),
    );
    if (body == null) return;
    await _updateShopping(() => ApiService.instance.addShoppingItem(body));
  }

  Future<void> _shareShopping() async {
    final text = shoppingListText(shopping);
    if (text == null) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) {
      showMessage(context, tr('shopping.copied'));
    }
  }

  Future<void> _changeReliefDays(int days) async {
    if (days < _minReliefDays || days > _maxReliefDays) return;
    setState(() => reliefDays = days);
    try {
      final result = await ApiService.instance.getRationPlan(reliefDays: days);
      if (!mounted || reliefDays != days) return; // a newer change won
      setState(() => plan = result);
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  Future<void> _openItem(int supplyId) async {
    try {
      final supply = await ApiService.instance.getSupply(supplyId);
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => ItemDetailsScreen(supply: supply)),
      );
      if (mounted) _load(showSpinner: false);
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5FAFC),
      appBar: AppBar(
        backgroundColor: kNavy,
        foregroundColor: Colors.white,
        title: Text(tr('readiness.title')),
        centerTitle: true,
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (error != null || report == null) {
      return ErrorView(message: error ?? tr('common.error'), onRetry: _load);
    }
    final r = report!;

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        children: [
          _ScoreHeader(report: r),
          const SizedBox(height: 12),
          _buildDisasterSwitch(r),
          if (typhoon != null) _TyphoonStatusLine(status: typhoon!),
          if (r.disasterMode) ..._buildReliefPlan(r),
          if (r.disasterMode) ..._buildRations(r),
          if (r.urgent.isNotEmpty) ..._buildUrgent(r),
          ..._buildShopping(r),
          if (r.wasteRisk.isNotEmpty) ..._buildWaste(r),
          ..._buildDaysLeft(r),
        ],
      ),
    );
  }

  Widget _buildDisasterSwitch(ReadinessReport r) {
    return Material(
      color: r.disasterMode ? const Color(0xFFFBE3E3) : kCardBlue,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: SwitchListTile(
        key: const ValueKey('readiness-disaster-mode'),
        value: r.disasterMode,
        onChanged: saving ? null : _setDisasterMode,
        activeThumbColor: kRed,
        secondary: Icon(
          Icons.warning_amber_rounded,
          color: r.disasterMode ? kRed : kNavy,
        ),
        title: Text(
          tr('disaster.title'),
          style: const TextStyle(fontWeight: FontWeight.bold, color: kNavy),
        ),
        subtitle: Text(
          tr('disaster.subtitle'),
          style: const TextStyle(fontSize: 12, color: Colors.black54),
        ),
      ),
    );
  }

  List<Widget> _buildReliefPlan(ReadinessReport r) {
    final days = reliefDays ?? r.targetDays;
    return [
      _SectionTitle(tr('relief.title'), key: const ValueKey('section-relief')),
      _ReliefDaysStepper(
        days: days,
        onMinus: days > _minReliefDays
            ? () => _changeReliefDays(days - 1)
            : null,
        onPlus: days < _maxReliefDays
            ? () => _changeReliefDays(days + 1)
            : null,
      ),
      const SizedBox(height: 10),
      if (plan == null)
        _EmptyNote(tr('relief.setNeeds'))
      else
        _RationPlanView(plan: plan!),
    ];
  }

  List<Widget> _buildRations(ReadinessReport r) {
    // Water and Food in the relief plan are rationed there instead.
    final planned = {...?plan?.items.map((i) => i.supplyId)};
    final rations = r.rations
        .where((i) => !planned.contains(i.supplyId))
        .toList();
    return [
      _SectionTitle(
        tr('rations.title'),
        key: const ValueKey('section-rations'),
      ),
      if (rations.isEmpty)
        _EmptyNote(tr('rations.allLast', {'days': dayCountText(r.targetDays)}))
      else
        for (final i in rations)
          _ItemRow(
            insight: i,
            subtitle: '${_leftText(i)} · ${daysLeftText(i.daysLeft)}',
            trailing: _rationText(i),
            trailingColor: kRed,
            onTap: () => _openItem(i.supplyId),
          ),
    ];
  }

  List<Widget> _buildUrgent(ReadinessReport r) {
    return [
      _SectionTitle(tr('urgent.title'), key: const ValueKey('section-urgent')),
      for (final i in r.urgent.take(_urgentShown))
        _ItemRow(
          insight: i,
          subtitle: '${trLabel(i.priority)} · ${_leftText(i)}',
          trailing: i.quantity == 0
              ? tr('insight.outOfStock')
              : daysLeftText(i.daysLeft),
          trailingColor: kRed,
          onTap: () => _openItem(i.supplyId),
        ),
    ];
  }

  List<Widget> _buildShopping(ReadinessReport r) {
    final anyOpen = shopping.any((i) => !i.checked);
    final anyManualChecked = shopping.any((i) => i.isManual && i.checked);
    return [
      _SectionTitle(
        tr('shopping.title'),
        key: const ValueKey('section-shopping'),
      ),
      Wrap(
        spacing: 8,
        children: [
          TextButton.icon(
            key: const ValueKey('shopping-add'),
            onPressed: _addShoppingItem,
            icon: const Icon(Icons.add),
            label: Text(tr('shopping.add')),
          ),
          TextButton.icon(
            key: const ValueKey('shopping-share'),
            onPressed: anyOpen ? _shareShopping : null,
            icon: const Icon(Icons.copy),
            label: Text(tr('shopping.copy')),
          ),
          if (anyManualChecked)
            TextButton.icon(
              key: const ValueKey('shopping-clear'),
              onPressed: () =>
                  _updateShopping(ApiService.instance.clearCheckedShopping),
              icon: const Icon(Icons.done_all),
              label: Text(tr('shopping.clear')),
            ),
        ],
      ),
      if (r.restock.isEmpty)
        _EmptyNote(
          r.score == null
              ? tr('shopping.setNeeds')
              : tr('shopping.nothing', {
                  'people': peopleText(r.householdSize),
                  'days': dayCountText(r.targetDays),
                }),
        ),
      for (final item in shopping)
        _ShoppingRow(
          key: ValueKey('shopping-${item.key}'),
          item: item,
          onChecked: (value) => _updateShopping(
            () => ApiService.instance.setShoppingChecked(item.key, value),
          ),
          onTap: item.isManual ? null : () => _openItem(item.supplyId!),
          onRemove: item.isManual
              ? () => _updateShopping(
                  () => ApiService.instance.removeShoppingItem(item.manualId!),
                )
              : null,
        ),
    ];
  }

  List<Widget> _buildWaste(ReadinessReport r) {
    return [
      _SectionTitle(tr('waste.title'), key: const ValueKey('section-waste')),
      for (final i in r.wasteRisk)
        _ItemRow(
          insight: i,
          subtitle: i.isExpired
              ? tr('waste.expired')
              : tr('waste.expiresIn', {
                  'days': dayCountText(i.daysToExpiry ?? 0),
                }),
          trailing: tr('waste.amount', {
            'amount': formatAmount(i.wasteRisk.ceilToDouble()),
            'unit': trLabel(i.unit),
          }),
          trailingColor: const Color(0xFFE5A13A),
          onTap: () => _openItem(i.supplyId),
        ),
    ];
  }

  List<Widget> _buildDaysLeft(ReadinessReport r) {
    return [
      _SectionTitle(
        tr('daysLeft.title'),
        key: const ValueKey('section-days-left'),
      ),
      if (r.items.isEmpty)
        _EmptyNote(tr('daysLeft.empty'))
      else
        for (final i in r.items)
          _ItemRow(
            insight: i,
            subtitle: dailyUsageText(i.dailyUsage, i.unit),
            trailing: i.quantity == 0
                ? tr('insight.outOfStock')
                : daysLeftText(i.daysLeft),
            trailingColor: i.forecastLow || i.quantity == 0 ? kRed : kNavy,
            onTap: () => _openItem(i.supplyId),
          ),
    ];
  }

  static String _rationText(ItemInsight i) {
    final perDay = i.rationPerDay ?? 0;
    return perDay >= 1
        ? tr('rations.perDay', {'amount': perDay, 'unit': trLabel(i.unit)})
        : tr('rations.lessThanOne');
  }

  /// "6 Bottles left".
  static String _leftText(ItemInsight i) =>
      tr('insight.left', {'amount': i.quantity, 'unit': trLabel(i.unit)});
}

class _ScoreHeader extends StatelessWidget {
  final ReadinessReport report;

  const _ScoreHeader({required this.report});

  @override
  Widget build(BuildContext context) {
    final score = report.score;
    final color = score == null
        ? Colors.blueGrey
        : report.warning
        ? kRed
        : kGreen;
    final people = peopleText(report.householdSize);
    final days = dayCountText(report.targetDays);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withValues(alpha: 0.15),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          Text(
            score == null ? '--' : scoreText(score),
            key: const ValueKey('readiness-score'),
            style: TextStyle(
              fontSize: 56,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          Text(
            tr('score.readyFor', {'people': people, 'days': days}),
            style: const TextStyle(fontSize: 14, color: Colors.black54),
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: LinearProgressIndicator(
              value: (score ?? 0) / 100,
              minHeight: 14,
              backgroundColor: const Color(0xFFD2EEF5),
              valueColor: AlwaysStoppedAnimation(color),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            score == null
                ? tr('readiness.setNeeds')
                : report.warning
                ? tr('score.low')
                : tr('score.good'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: score != null && report.warning ? kRed : kNavy,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            tr('score.settingsHint'),
            style: const TextStyle(fontSize: 11, color: Colors.black45),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;

  const _SectionTitle(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 10, left: 4),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.bold,
          color: kNavy,
        ),
      ),
    );
  }
}

class _EmptyNote extends StatelessWidget {
  final String text;

  const _EmptyNote(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text(
        text,
        style: const TextStyle(fontSize: 13, color: Colors.black54),
      ),
    );
  }
}

/// F7: when storms were last checked, and what the alerts are based on.
class _TyphoonStatusLine extends StatelessWidget {
  final TyphoonStatus status;

  const _TyphoonStatusLine({required this.status});

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(fontSize: 12, color: Colors.black54);
    final checked = status.checkedAt;
    return Padding(
      key: const ValueKey('typhoon-status'),
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.cyclone, size: 16, color: Colors.black54),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  checked == null
                      ? tr('typhoon.neverChecked')
                      : tr('typhoon.lastChecked', {
                          'time': formatTimestamp(checked),
                        }),
                  style: style,
                ),
                if (status.region == null)
                  Text(tr('typhoon.noRegion'), style: style),
                Text(tr('typhoon.source'), style: style),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  final ItemInsight insight;
  final String subtitle;
  final String trailing;
  final Color trailingColor;
  final VoidCallback onTap;

  const _ItemRow({
    required this.insight,
    required this.subtitle,
    required this.trailing,
    required this.trailingColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: kCardBlue,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          onTap: onTap,
          title: Text(
            insight.name,
            style: const TextStyle(fontWeight: FontWeight.bold, color: kNavy),
          ),
          subtitle: Text(
            subtitle,
            style: const TextStyle(fontSize: 12, color: Colors.black54),
          ),
          trailing: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 130),
            child: Text(
              trailing,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: trailingColor,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ReliefDaysStepper extends StatelessWidget {
  final int days;
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;

  const _ReliefDaysStepper({
    required this.days,
    required this.onMinus,
    required this.onPlus,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: kCardBlue,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Row(
          children: [
            Expanded(
              child: Text(
                tr('relief.expectedIn'),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: kNavy,
                ),
              ),
            ),
            IconButton(
              key: const ValueKey('relief-days-minus'),
              onPressed: onMinus,
              icon: const Icon(Icons.remove_circle_outline),
              color: kNavy,
            ),
            Text(
              dayCountText(days),
              key: const ValueKey('relief-days'),
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: kNavy,
              ),
            ),
            IconButton(
              key: const ValueKey('relief-days-plus'),
              onPressed: onPlus,
              icon: const Icon(Icons.add_circle_outline),
              color: kNavy,
            ),
          ],
        ),
      ),
    );
  }
}

/// The F11 plan: day ranges with each Water / Food item's daily amount.
class _RationPlanView extends StatelessWidget {
  final RationPlan plan;

  const _RationPlanView({required this.plan});

  @override
  Widget build(BuildContext context) {
    if (!plan.feasible) return _buildNoPlan();
    final full = plan.cost == 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _EmptyNote(
          full
              ? tr('relief.full')
              : tr('relief.cuts', {'people': peopleText(plan.householdSize)}),
        ),
        const SizedBox(height: 8),
        for (final step in plan.steps) _buildStep(step),
      ],
    );
  }

  Widget _buildStep(RationStep step) {
    final title = step.firstDay == step.lastDay
        ? tr('relief.day', {'day': step.firstDay})
        : tr('relief.days', {'from': step.firstDay, 'to': step.lastDay});
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: kCardBlue,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.bold, color: kNavy),
          ),
          const SizedBox(height: 4),
          for (final item in plan.items)
            Text(
              _amountText(
                item,
                item.group == 'water' ? step.waterPercent : step.foodPercent,
              ),
              style: const TextStyle(fontSize: 13, color: Colors.black87),
            ),
        ],
      ),
    );
  }

  String _amountText(RationPlanItem item, int percent) {
    final amount = plan.householdSize * item.perPersonDaily * percent / 100;
    return tr('relief.amount', {
      'name': item.name,
      'amount': formatAmount(amount),
      'unit': trLabel(item.unit),
      'percent': percent,
    });
  }

  Widget _buildNoPlan() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFBE3E3),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('relief.none', {'days': dayCountText(plan.reliefDays)}),
            style: const TextStyle(fontWeight: FontWeight.bold, color: kRed),
          ),
          const SizedBox(height: 4),
          for (final item in plan.shortItems)
            Text(
              tr('relief.short', {
                'name': item.name,
                'have': item.quantity,
                'unit': trLabel(item.unit),
                'need': _minimumNeed(item),
              }),
              style: const TextStyle(fontSize: 13, color: Colors.black87),
            ),
        ],
      ),
    );
  }

  /// Whole units needed to last until relief at half rations.
  String _minimumNeed(RationPlanItem item) {
    final need =
        plan.householdSize * item.perPersonDaily * plan.reliefDays * 0.5;
    return formatAmount((need - 1e-9).ceilToDouble());
  }
}

class _ShoppingRow extends StatelessWidget {
  final ShoppingItem item;
  final ValueChanged<bool> onChecked;
  final VoidCallback? onTap;
  final VoidCallback? onRemove;

  const _ShoppingRow({
    super.key,
    required this.item,
    required this.onChecked,
    this.onTap,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final done = item.checked;
    final subtitle = item.isManual
        ? (item.amount == null
              ? tr('shopping.added')
              : '${tr('shopping.added')} · ${item.amount}')
        : tr('shopping.haveNeed', {
            'have': item.have,
            'need': formatAmount(item.need ?? 0),
            'unit': trLabel(item.unit ?? ''),
          });
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: done ? const Color(0xFFEDF3F5) : kCardBlue,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          onTap: onTap ?? () => onChecked(!done),
          leading: Checkbox(
            key: ValueKey('shopping-check-${item.key}'),
            value: done,
            activeColor: kGreen,
            onChanged: (value) => onChecked(value ?? false),
          ),
          title: Text(
            item.name,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: done ? Colors.black38 : kNavy,
              decoration: done ? TextDecoration.lineThrough : null,
            ),
          ),
          subtitle: Text(
            subtitle,
            style: const TextStyle(fontSize: 12, color: Colors.black54),
          ),
          trailing: onRemove != null
              ? IconButton(
                  key: ValueKey('shopping-remove-${item.key}'),
                  tooltip: tr('common.remove'),
                  onPressed: onRemove,
                  icon: const Icon(Icons.close),
                  color: Colors.black54,
                )
              : Text(
                  tr('shopping.buy', {'amount': item.amount}),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: done ? Colors.black38 : kNavy,
                  ),
                ),
        ),
      ),
    );
  }
}

/// Asks for a shopping item's name and an optional quantity.
/// Pops a `{'name': ..., 'quantity': ...}` body, or null when cancelled.
class _AddShoppingDialog extends StatefulWidget {
  const _AddShoppingDialog();

  @override
  State<_AddShoppingDialog> createState() => _AddShoppingDialogState();
}

class _AddShoppingDialogState extends State<_AddShoppingDialog> {
  final _name = TextEditingController();
  final _quantity = TextEditingController();
  String? _nameError;

  @override
  void dispose() {
    _name.dispose();
    _quantity.dispose();
    super.dispose();
  }

  void _submit() {
    if (_name.text.trim().isEmpty) {
      setState(() => _nameError = tr('shopping.nameRequired'));
      return;
    }
    Navigator.pop(context, {
      'name': _name.text,
      'quantity': _quantity.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(tr('shopping.dialogTitle')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const ValueKey('shopping-name'),
            controller: _name,
            autofocus: true,
            maxLength: 100,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: tr('shopping.itemLabel'),
              hintText: tr('shopping.itemHint'),
              errorText: _nameError,
            ),
          ),
          TextField(
            key: const ValueKey('shopping-quantity'),
            controller: _quantity,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: tr('shopping.quantityLabel'),
            ),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('common.cancel')),
        ),
        TextButton(onPressed: _submit, child: Text(tr('common.add'))),
      ],
    );
  }
}
