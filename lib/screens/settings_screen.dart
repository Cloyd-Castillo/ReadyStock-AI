import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/api_service.dart';
import '../data/typhoon.dart';
import '../models/models.dart';
import '../utils/insight_text.dart';
import '../utils/strings.dart';
import '../utils/ui_helpers.dart';
import 'account_screen.dart';
import 'help_screen.dart';
import 'tutorial/tutorial_target.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool notificationsEnabled = true;
  String selectedLanguage = 'English';
  int householdSize = 4;
  int targetDays = 3;
  bool disasterMode = false;

  /// F7 region code, or null when not set.
  String? region;

  /// F8/F9 account on this phone, or null when signed out.
  SyncAccount? syncAccount;
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final settings = await ApiService.instance.getSettings();
      final account = await ApiService.instance.getSyncAccount();
      if (!mounted) return;
      setState(() {
        _apply(settings);
        syncAccount = account;
        loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        error = e.message;
      });
    }
  }

  void _apply(AppSettings settings) {
    notificationsEnabled = settings.notificationsEnabled;
    selectedLanguage = settings.language;
    setAppLanguage(settings.language); // the whole app follows the setting
    householdSize = settings.householdSize;
    targetDays = settings.targetDays;
    disasterMode = settings.disasterMode;
    region = settings.region;
  }

  Future<void> _save(Map<String, dynamic> patch) async {
    final previousNotifications = notificationsEnabled;
    final previousLanguage = selectedLanguage;
    final previousHousehold = householdSize;
    final previousTargetDays = targetDays;
    final previousDisasterMode = disasterMode;
    final previousRegion = region;
    try {
      final settings = await ApiService.instance.updateSettings(patch);
      if (!mounted) return;
      setState(() => _apply(settings));
    } on ApiException catch (e) {
      if (!mounted) return;
      // Revert the optimistic change.
      setState(() {
        notificationsEnabled = previousNotifications;
        selectedLanguage = previousLanguage;
        householdSize = previousHousehold;
        targetDays = previousTargetDays;
        disasterMode = previousDisasterMode;
        region = previousRegion;
      });
      showMessage(context, e.message);
    }
  }

  /// Asks for a whole number from [min] to [max]; null when cancelled.
  Future<int?> _askNumber({
    required String title,
    required String label,
    required int current,
    required int min,
    required int max,
  }) {
    final controller = TextEditingController(text: '$current');
    return showDialog<int>(
      context: context,
      builder: (dialogContext) {
        String? errorText;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            void submit() {
              final value = int.tryParse(controller.text.trim());
              if (value == null || value < min || value > max) {
                setDialogState(
                  () => errorText = tr('settings.numberError', {
                    'min': min,
                    'max': max,
                  }),
                );
                return;
              }
              Navigator.pop(dialogContext, value);
            }

            return AlertDialog(
              title: Text(title),
              content: TextField(
                key: const ValueKey('number-input'),
                controller: controller,
                autofocus: true,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: label,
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

  Future<void> _editHouseholdSize() async {
    final value = await _askNumber(
      title: tr('settings.household'),
      label: tr('settings.householdLabel'),
      current: householdSize,
      min: 1,
      max: 50,
    );
    if (value == null || !mounted) return;
    setState(() => householdSize = value);
    _save({'household_size': value});
  }

  Future<void> _editTargetDays() async {
    final value = await _askNumber(
      title: tr('settings.targetDays'),
      label: tr('settings.targetDaysLabel'),
      current: targetDays,
      min: 1,
      max: 30,
    );
    if (value == null || !mounted) return;
    setState(() => targetDays = value);
    _save({'target_days': value});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5FAFC),
      appBar: AppBar(
        backgroundColor: kNavy,
        foregroundColor: Colors.white,
        title: Text(tr('settings.title')),
        centerTitle: true,
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null
          ? ErrorView(message: error!, onRetry: _load)
          : _buildList(),
    );
  }

  Widget _buildList() {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        // HOUSEHOLD (used by the readiness score and forecasts)
        _sectionTitle(tr('settings.householdSection')),
        _settingsCard(
          key: const ValueKey('setting-household-size'),
          icon: Icons.people_outline,
          title: tr('settings.household'),
          subtitle: peopleText(householdSize),
          trailing: const Icon(Icons.chevron_right, color: kNavy),
          onTap: _editHouseholdSize,
        ),
        _settingsCard(
          key: const ValueKey('setting-target-days'),
          icon: Icons.event_available_outlined,
          title: tr('settings.targetDays'),
          subtitle: targetDays == 1
              ? tr('settings.lastOne')
              : tr('settings.lastMany', {'days': targetDays}),
          trailing: const Icon(Icons.chevron_right, color: kNavy),
          onTap: _editTargetDays,
        ),
        _settingsCard(
          icon: Icons.warning_amber_rounded,
          title: tr('disaster.title'),
          subtitle: disasterMode
              ? tr('settings.disasterOn')
              : tr('settings.disasterOff'),
          trailing: Switch(
            key: const ValueKey('setting-disaster-mode'),
            value: disasterMode,
            activeThumbColor: kRed,
            onChanged: (value) {
              setState(() => disasterMode = value);
              _save({'disaster_mode': value});
            },
          ),
        ),
        TutorialTarget(
          id: 'setting-region',
          child: _settingsCard(
            key: const ValueKey('setting-region'),
            icon: Icons.cyclone,
            title: tr('settings.region'),
            subtitle: regionByCode(region)?.name ?? tr('settings.regionNotSet'),
            trailing: const Icon(Icons.chevron_right, color: kNavy),
            onTap: _showRegionDialog,
          ),
        ),

        const SizedBox(height: 25),

        // FAMILY SYNC (optional)
        _sectionTitle(tr('settings.familySection')),
        TutorialTarget(
          id: 'setting-family',
          child: _settingsCard(
            key: const ValueKey('setting-family'),
            icon: Icons.family_restroom,
            title: tr('settings.family'),
            subtitle: _familySubtitle(),
            trailing: const Icon(Icons.chevron_right, color: kNavy),
            onTap: _openFamilySync,
          ),
        ),

        const SizedBox(height: 25),

        // NOTIFICATION SETTINGS
        _sectionTitle(tr('settings.notificationSection')),
        _settingsCard(
          icon: Icons.notifications_outlined,
          title: tr('notifications.title'),
          subtitle: tr('settings.notificationsSubtitle'),
          trailing: Switch(
            value: notificationsEnabled,
            activeThumbColor: kGreen,
            onChanged: (value) {
              setState(() => notificationsEnabled = value);
              _save({'notifications_enabled': value});
            },
          ),
        ),

        const SizedBox(height: 25),

        // LANGUAGE SETTINGS
        _sectionTitle(tr('settings.language')),
        _settingsCard(
          icon: Icons.language,
          title: tr('settings.language'),
          subtitle: trLabel(selectedLanguage),
          trailing: const Icon(Icons.chevron_right, color: kNavy),
          onTap: _showLanguageDialog,
        ),

        const SizedBox(height: 25),

        // MANAGE DATA
        _sectionTitle(tr('settings.dataSection')),
        _settingsCard(
          icon: Icons.backup_outlined,
          title: tr('settings.backup'),
          subtitle: tr('settings.backupSubtitle'),
          trailing: const Icon(Icons.chevron_right, color: kNavy),
          onTap: _backup,
        ),
        _settingsCard(
          icon: Icons.delete_outline,
          title: tr('settings.clear'),
          subtitle: tr('settings.clearSubtitle'),
          trailing: const Icon(Icons.chevron_right, color: Colors.red),
          onTap: _showClearDataDialog,
        ),
        _settingsCard(
          key: const ValueKey('setting-demo'),
          icon: Icons.slideshow_outlined,
          title: tr('settings.demo'),
          subtitle: tr('settings.demoSubtitle'),
          trailing: const Icon(Icons.chevron_right, color: kNavy),
          onTap: _confirmLoadDemo,
        ),

        const SizedBox(height: 25),

        // ABOUT
        _sectionTitle(tr('settings.aboutSection')),
        TutorialTarget(
          id: 'setting-help',
          child: _settingsCard(
            key: const ValueKey('setting-help'),
            icon: Icons.menu_book_outlined,
            title: tr('settings.help'),
            subtitle: tr('settings.helpSubtitle'),
            trailing: const Icon(Icons.chevron_right, color: kNavy),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const HelpScreen()),
            ),
          ),
        ),
        _settingsCard(
          icon: Icons.info_outline,
          title: tr('settings.about'),
          subtitle: tr('settings.aboutSubtitle'),
          trailing: const Icon(Icons.chevron_right, color: kNavy),
          onTap: _showAboutDialog,
        ),

        const SizedBox(height: 25),

        const Center(
          child: Text(
            'ReadyStock',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: kNavy,
            ),
          ),
        ),
      ],
    );
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.bold,
          color: kNavy,
        ),
      ),
    );
  }

  Widget _settingsCard({
    Key? key,
    required IconData icon,
    required String title,
    required String subtitle,
    Widget? trailing,
    VoidCallback? onTap,
  }) {
    // Material (not a decorated Container) so the ListTile ripple is visible.
    return Padding(
      key: key,
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: kCardBlue,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          onTap: onTap,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 5,
          ),
          leading: Icon(icon, color: kNavy, size: 26),
          title: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.bold, color: kNavy),
          ),
          subtitle: Text(
            subtitle,
            style: const TextStyle(fontSize: 12, color: Colors.black54),
          ),
          trailing: trailing,
        ),
      ),
    );
  }

  void _showLanguageDialog() {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(tr('settings.selectLanguage')),
          content: RadioGroup<String>(
            groupValue: selectedLanguage,
            onChanged: (value) {
              if (value != null) {
                Navigator.pop(dialogContext);
                setState(() => selectedLanguage = value);
                _save({'language': value});
              }
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: ['English', 'Filipino'].map((language) {
                return RadioListTile<String>(
                  title: Text(trLabel(language)),
                  value: language,
                  activeColor: kGreen,
                );
              }).toList(),
            ),
          ),
        );
      },
    );
  }

  String _familySubtitle() {
    final account = syncAccount;
    if (account == null) return tr('settings.familyOff');
    final household = account.household;
    return household == null
        ? tr('settings.familySignedIn', {'name': account.name})
        : tr('settings.familyHousehold', {
            'household': household.name,
            'name': account.name,
          });
  }

  Future<void> _openFamilySync() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AccountScreen()),
    );
    if (mounted) _load();
  }

  /// "Not set" is the empty code in the dialog (stored as null).
  void _showRegionDialog() {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(tr('settings.selectRegion')),
          content: SingleChildScrollView(
            child: RadioGroup<String>(
              groupValue: region ?? '',
              onChanged: (value) {
                if (value == null) return;
                Navigator.pop(dialogContext);
                final code = value.isEmpty ? null : value;
                setState(() => region = code);
                _save({'region': code});
              },
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  RadioListTile<String>(
                    key: const ValueKey('region-none'),
                    title: Text(tr('settings.regionNone')),
                    value: '',
                    activeColor: kGreen,
                  ),
                  for (final r in phRegions)
                    RadioListTile<String>(
                      key: ValueKey('region-${r.code}'),
                      title: Text(r.name),
                      value: r.code,
                      activeColor: kGreen,
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _backup() async {
    try {
      final backup = await ApiService.instance.getBackup();
      const encoder = JsonEncoder.withIndent('  ');
      await Clipboard.setData(ClipboardData(text: encoder.convert(backup)));
      if (!mounted) return;
      final supplies = (backup['supplies'] as List).length;
      final history = (backup['usage_history'] as List).length;
      showMessage(
        context,
        tr('settings.backupDone', {'supplies': supplies, 'history': history}),
      );
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  void _showClearDataDialog() {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(tr('settings.clearTitle')),
          content: Text(tr('settings.clearBody')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(tr('common.cancel')),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
                _clearData();
              },
              child: Text(
                tr('settings.clearConfirm'),
                style: const TextStyle(color: kRed),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _clearData() async {
    try {
      await ApiService.instance.clearAllData();
      if (mounted) showMessage(context, tr('settings.cleared'));
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  Future<void> _confirmLoadDemo() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr('settings.demoTitle')),
        content: Text(tr('settings.demoBody')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(tr('common.cancel')),
          ),
          TextButton(
            key: const ValueKey('demo-confirm'),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(tr('settings.demoConfirm')),
          ),
        ],
      ),
    );
    if (yes == true) await _loadDemo();
  }

  Future<void> _loadDemo() async {
    try {
      final text = await rootBundle.loadString(demoDataAsset);
      final count = await ApiService.instance.loadDemoData(
        jsonDecode(text) as Map<String, dynamic>,
      );
      await _load();
      if (mounted) {
        showMessage(context, tr('settings.demoLoaded', {'count': count}));
      }
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    } on FormatException {
      if (mounted) showMessage(context, tr('demo.invalid'));
    }
  }

  void _showAboutDialog() {
    showAboutDialog(
      context: context,
      applicationName: 'ReadyStock',
      applicationVersion: '1.0.0',
      applicationLegalese: tr('settings.legalese'),
    );
  }
}
