import 'package:flutter/material.dart';

import '../api/api_service.dart';
import '../models/models.dart';
import '../utils/insight_text.dart';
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

  ReadinessReport? report;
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
      if (!mounted) return;
      setState(() {
        report = result;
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
        title: const Text('Readiness'),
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
      return ErrorView(
        message: error ?? 'Something went wrong.',
        onRetry: _load,
      );
    }
    final r = report!;

    return RefreshIndicator(
      onRefresh: () => _load(showSpinner: false),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        children: [
          _ScoreHeader(report: r),
          const SizedBox(height: 12),
          _buildDisasterSwitch(r),
          if (r.disasterMode) ..._buildRations(r),
          if (r.urgent.isNotEmpty) ..._buildUrgent(r),
          ..._buildRestock(r),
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
        title: const Text(
          'Disaster Mode',
          style: TextStyle(fontWeight: FontWeight.bold, color: kNavy),
        ),
        subtitle: const Text(
          'Turn on during an emergency to get a daily ration plan.',
          style: TextStyle(fontSize: 12, color: Colors.black54),
        ),
      ),
    );
  }

  List<Widget> _buildRations(ReadinessReport r) {
    return [
      const _SectionTitle('Ration Plan', key: ValueKey('section-rations')),
      if (r.rations.isEmpty)
        _EmptyNote('Everything should last ${dayCountText(r.targetDays)}.')
      else
        for (final i in r.rations)
          _ItemRow(
            insight: i,
            subtitle:
                '${i.quantity} ${i.unit} left · ${daysLeftText(i.daysLeft)}',
            trailing: _rationText(i),
            trailingColor: kRed,
            onTap: () => _openItem(i.supplyId),
          ),
    ];
  }

  List<Widget> _buildUrgent(ReadinessReport r) {
    return [
      const _SectionTitle('Most Urgent', key: ValueKey('section-urgent')),
      for (final i in r.urgent.take(_urgentShown))
        _ItemRow(
          insight: i,
          subtitle: '${i.priority} · ${i.quantity} ${i.unit} left',
          trailing: i.quantity == 0 ? 'Out of stock' : daysLeftText(i.daysLeft),
          trailingColor: kRed,
          onTap: () => _openItem(i.supplyId),
        ),
    ];
  }

  List<Widget> _buildRestock(ReadinessReport r) {
    return [
      const _SectionTitle('Restock List', key: ValueKey('section-restock')),
      if (r.restock.isEmpty)
        _EmptyNote(
          r.score == null
              ? 'Set the daily need per person on your supplies to see '
                    'what to buy.'
              : 'Nothing to restock for ${peopleText(r.householdSize)} '
                    'for ${dayCountText(r.targetDays)}.',
        )
      else
        for (final i in r.restock)
          _ItemRow(
            insight: i,
            subtitle:
                'Have ${i.quantity}, need '
                '${formatAmount(i.requiredUnits ?? 0)} ${i.unit}',
            trailing: 'Buy ${formatAmount(i.shortfall.ceilToDouble())}',
            trailingColor: kNavy,
            onTap: () => _openItem(i.supplyId),
          ),
    ];
  }

  List<Widget> _buildWaste(ReadinessReport r) {
    return [
      const _SectionTitle('Use First', key: ValueKey('section-waste')),
      for (final i in r.wasteRisk)
        _ItemRow(
          insight: i,
          subtitle: i.isExpired
              ? 'Expired'
              : 'Expires in ${dayCountText(i.daysToExpiry ?? 0)}',
          trailing:
              '${formatAmount(i.wasteRisk.ceilToDouble())} ${i.unit} '
              'may go to waste',
          trailingColor: const Color(0xFFE5A13A),
          onTap: () => _openItem(i.supplyId),
        ),
    ];
  }

  List<Widget> _buildDaysLeft(ReadinessReport r) {
    return [
      const _SectionTitle('Days Left', key: ValueKey('section-days-left')),
      if (r.items.isEmpty)
        const _EmptyNote('No supplies yet.')
      else
        for (final i in r.items)
          _ItemRow(
            insight: i,
            subtitle: dailyUsageText(i.dailyUsage, i.unit),
            trailing: i.quantity == 0
                ? 'Out of stock'
                : daysLeftText(i.daysLeft),
            trailingColor: i.forecastLow || i.quantity == 0 ? kRed : kNavy,
            onTap: () => _openItem(i.supplyId),
          ),
    ];
  }

  static String _rationText(ItemInsight i) {
    final perDay = i.rationPerDay ?? 0;
    return perDay >= 1
        ? 'Use $perDay ${i.unit} a day'
        : 'Less than 1 a day';
  }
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
            'Ready for $people for $days',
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
                ? 'Set the daily need per person on your supplies to see '
                      'how ready you are.'
                : report.warning
                ? 'Below 70%. Restock the items below.'
                : 'Good. Keep your supplies topped up.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: score != null && report.warning ? kRed : kNavy,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Change household size and days in Settings.',
            style: TextStyle(fontSize: 11, color: Colors.black45),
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
