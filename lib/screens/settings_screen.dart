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
  }

  Future<void> _save(Map<String, dynamic> patch) async {
    final previousNotifications = notificationsEnabled;
    final previousLanguage = selectedLanguage;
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
      });
      showMessage(context, e.message);
    }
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
    required IconData icon,
    required String title,
    required String subtitle,
    Widget? trailing,
    VoidCallback? onTap,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: kCardBlue,
        borderRadius: BorderRadius.circular(16),
      ),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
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
