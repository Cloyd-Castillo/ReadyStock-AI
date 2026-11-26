
import 'package:flutter/material.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool notificationsEnabled = true;
  String selectedLanguage = 'English';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5FAFC),
      appBar: AppBar(
        backgroundColor: const Color(0xFF122F50),
        foregroundColor: Colors.white,
        title: const Text('Settings'),
        centerTitle: true,
      ),
      body: ListView(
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
              activeThumbColor: const Color(0xFF27B987),
              onChanged: (value) {
                setState(() {
                  notificationsEnabled = value;
                });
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
            trailing: const Icon(
              Icons.chevron_right,
              color: Color(0xFF122F50),
            ),
            onTap: _showLanguageDialog,
          ),

          const SizedBox(height: 25),

          // MANAGE DATA
          _sectionTitle('Manage Data'),
          _settingsCard(
            icon: Icons.backup_outlined,
            title: 'Back Up',
            subtitle: 'Create a backup of your data',
            trailing: const Icon(
              Icons.chevron_right,
              color: Color(0xFF122F50),
            ),
            onTap: _showBackupMessage,
          ),
          _settingsCard(
            icon: Icons.delete_outline,
            title: 'Clear Data',
            subtitle: 'Clear application data',
            trailing: const Icon(
              Icons.chevron_right,
              color: Colors.red,
            ),
            onTap: _showClearDataDialog,
          ),

          const SizedBox(height: 25),

          // ABOUT
          _sectionTitle('About'),
          _settingsCard(
            icon: Icons.info_outline,
            title: 'About ReadyStock',
            subtitle: 'Application information',
            trailing: const Icon(
              Icons.chevron_right,
              color: Color(0xFF122F50),
            ),
            onTap: _showAboutDialog,
          ),

          const SizedBox(height: 25),

          const Center(
            child: Text(
              'ReadyStock',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: Color(0xFF122F50),
              ),
            ),
          ),
        ],
      ),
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
          color: Color(0xFF122F50),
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
        color: const Color(0xFFD9EDF3),
        borderRadius: BorderRadius.circular(16),
      ),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 5,
        ),
        leading: Icon(
          icon,
          color: const Color(0xFF122F50),
          size: 26,
        ),
        title: Text(
          title,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            color: Color(0xFF122F50),
          ),
        ),
        subtitle: Text(
          subtitle,
          style: const TextStyle(
            fontSize: 12,
            color: Colors.black54,
          ),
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
              setState(() {
                selectedLanguage = value;
              });
              Navigator.pop(dialogContext);
            }
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: ['English', 'Filipino'].map((language) {
              return RadioListTile<String>(
                title: Text(language),
                value: language,
                activeColor: const Color(0xFF27B987),
              );
            }).toList(),
          ),
        ),
      );
    },
  );
}


  void _showBackupMessage() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Backup feature is not connected yet.'),
      ),
    );
  }

  void _showClearDataDialog() {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Clear Data?'),
          content: const Text(
            'This feature is not connected yet. No data will be deleted.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        );
      },
    );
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
