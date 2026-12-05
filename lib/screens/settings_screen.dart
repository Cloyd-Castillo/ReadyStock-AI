import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/api_service.dart';
import '../models/models.dart';
import '../utils/ui_helpers.dart';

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
      if (!mounted) return;
      setState(() {
        _apply(settings);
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
    householdSize = settings.householdSize;
    targetDays = settings.targetDays;
    disasterMode = settings.disasterMode;
  }

  Future<void> _save(Map<String, dynamic> patch) async {
    final previousNotifications = notificationsEnabled;
    final previousLanguage = selectedLanguage;
    final previousHousehold = householdSize;
    final previousTargetDays = targetDays;
    final previousDisasterMode = disasterMode;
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
                  () => errorText = 'Enter a whole number from $min to $max.',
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

  Future<void> _editHouseholdSize() async {
    final value = await _askNumber(
      title: 'Household Size',
      label: 'Number of people',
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
      title: 'Days to Prepare For',
      label: 'Number of days',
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
        title: const Text('Settings'),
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
        _sectionTitle('Household'),
        _settingsCard(
          key: const ValueKey('setting-household-size'),
          icon: Icons.people_outline,
          title: 'Household Size',
          subtitle: householdSize == 1 ? '1 person' : '$householdSize people',
          trailing: const Icon(Icons.chevron_right, color: kNavy),
          onTap: _editHouseholdSize,
        ),
        _settingsCard(
          key: const ValueKey('setting-target-days'),
          icon: Icons.event_available_outlined,
          title: 'Days to Prepare For',
          subtitle: targetDays == 1
              ? 'Supplies should last 1 day'
              : 'Supplies should last $targetDays days',
          trailing: const Icon(Icons.chevron_right, color: kNavy),
          onTap: _editTargetDays,
        ),
        _settingsCard(
          icon: Icons.warning_amber_rounded,
          title: 'Disaster Mode',
          subtitle: disasterMode
              ? 'On: showing daily ration suggestions'
              : 'Turn on during an emergency for ration suggestions',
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

        const SizedBox(height: 25),

        // NOTIFICATION SETTINGS
        _sectionTitle('Notification'),
        _settingsCard(
          icon: Icons.notifications_outlined,
          title: 'Notifications',
          subtitle: 'Receive inventory alerts',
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
        _sectionTitle('Language'),
        _settingsCard(
          icon: Icons.language,
          title: 'Language',
          subtitle: selectedLanguage,
          trailing: const Icon(Icons.chevron_right, color: kNavy),
          onTap: _showLanguageDialog,
        ),

        const SizedBox(height: 25),

        // MANAGE DATA
        _sectionTitle('Manage Data'),
        _settingsCard(
          icon: Icons.backup_outlined,
          title: 'Back Up',
          subtitle: 'Copy a backup of your data to the clipboard',
          trailing: const Icon(Icons.chevron_right, color: kNavy),
          onTap: _backup,
        ),
        _settingsCard(
          icon: Icons.delete_outline,
          title: 'Clear Data',
          subtitle: 'Clear application data',
          trailing: const Icon(Icons.chevron_right, color: Colors.red),
          onTap: _showClearDataDialog,
        ),

        const SizedBox(height: 25),

        // ABOUT
        _sectionTitle('About'),
        _settingsCard(
          icon: Icons.info_outline,
          title: 'About ReadyStock',
          subtitle: 'Application information',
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
          title: const Text('Select Language'),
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
                  title: Text(language),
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
        'Backup copied to clipboard ($supplies supplies, $history history entries).',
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
          title: const Text('Clear Data?'),
          content: const Text(
            'This permanently deletes all supplies, usage history and notifications. This cannot be undone.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
                _clearData();
              },
              child: const Text('Clear', style: TextStyle(color: kRed)),
            ),
          ],
        );
      },
    );
  }

  Future<void> _clearData() async {
    try {
      await ApiService.instance.clearAllData();
      if (mounted) showMessage(context, 'All data cleared.');
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  void _showAboutDialog() {
    showAboutDialog(
      context: context,
      applicationName: 'ReadyStock',
      applicationVersion: '1.0.0',
      applicationLegalese: 'Inventory Management Application',
    );
  }
}
