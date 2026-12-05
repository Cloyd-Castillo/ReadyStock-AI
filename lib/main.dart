import 'package:flutter/material.dart';

import 'api/api_service.dart';
import 'models/models.dart';
import 'screens/inventory_screen.dart';
import 'screens/usage_history_screen.dart';
import 'screens/notification_screen.dart';
import 'screens/readiness_screen.dart';
import 'screens/settings_screen.dart';
import 'utils/format.dart';
import 'utils/insight_text.dart';
import 'utils/ui_helpers.dart';

void main() {
  runApp(const ReadyStockApp());
}

// READY STOCK COLORS
class AppColors {
  static const navy = Color(0xFF122F50);
  static const lightBlue = Color(0xFFD2EEF5);
  static const paleBlue = Color(0xFFEAF5FA);
  static const green = Color(0xFF27B987);
  static const red = Color(0xFFD83F3F);
  static const orange = Color(0xFFF5AD99);
  static const white = Colors.white;
  static const black = Color(0xFF171717);
}

// MAIN APPLICATION
class ReadyStockApp extends StatelessWidget {
  const ReadyStockApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'ReadyStock',
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: AppColors.white,
        fontFamily: 'Roboto',
        colorScheme: ColorScheme.fromSeed(seedColor: AppColors.navy),
      ),
      home: const MainScreen(),
    );
  }
}

// MAIN SCREEN AND NAVIGATION
class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int selectedIndex = 0;

  void _goTo(int index) {
    setState(() {
      selectedIndex = index;
    });
  }

  // Screens are rebuilt when you switch tabs, so each one fetches fresh data
  // from the on-device store every time it is opened.
  Widget _currentPage() {
    switch (selectedIndex) {
      case 0:
        return DashboardScreen(
          onViewInventory: () => _goTo(1),
          onViewHistory: () => _goTo(2),
        );
      case 1:
        return const InventoryScreen();
      case 2:
        return const UsageHistoryScreen();
      case 3:
        return const NotificationsScreen();
      default:
        return const SettingsScreen();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _currentPage(),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: AppColors.white,
          border: Border.all(color: AppColors.navy, width: 2),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(38)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _navItem(Icons.home, 0),
                _navItem(Icons.inventory_2, 1),
                _navItem(Icons.history, 2),
                _navItem(Icons.notifications_active, 3),
                _navItem(Icons.settings, 4),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _navItem(IconData icon, int index) {
    return IconButton(
      key: ValueKey('nav-$index'),
      onPressed: () => _goTo(index),
      icon: Icon(
        icon,
        size: 35,
        color: selectedIndex == index ? AppColors.navy : Colors.blueGrey,
      ),
    );
  }
}

// DASHBOARD SCREEN
class DashboardScreen extends StatefulWidget {
  final VoidCallback? onViewInventory;
  final VoidCallback? onViewHistory;

  const DashboardScreen({super.key, this.onViewInventory, this.onViewHistory});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Dashboard? data;
  ReadinessReport? readiness;
  bool loading = true;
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
      final result = await ApiService.instance.getDashboard();
      ReadinessReport? report;
      try {
        report = await ApiService.instance.getReadiness();
      } on ApiException {
        report = null; // The dashboard still works without the card.
      }
      if (!mounted) return;
      setState(() {
        data = result;
        readiness = report;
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

  // Disaster mode can change on the Readiness screen, so reload afterwards.
  Future<void> _openReadiness() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ReadinessScreen()),
    );
    if (mounted) _load(showSpinner: false);
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (error != null || data == null) {
      return SafeArea(
        child: ErrorView(
          message: error ?? 'Something went wrong.',
          onRetry: _load,
        ),
      );
    }

    final dashboard = data!;

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: () => _load(showSpinner: false),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(
            children: [
              // HEADER AND INVENTORY OVERVIEW
              SizedBox(
                height: 390,
                child: Stack(
                  children: [
                    Container(
                      height: 340,
                      width: double.infinity,
                      decoration: const BoxDecoration(
                        color: AppColors.navy,
                        borderRadius: BorderRadius.vertical(
                          bottom: Radius.circular(30),
                        ),
                      ),
                      child: Column(
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 28, left: 25),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                'ReadyStock',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 29,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          Expanded(
                            child: Icon(
                              Icons.house_rounded,
                              size: 180,
                              color: Colors.white.withValues(alpha: 0.75),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // INVENTORY OVERVIEW CARD
                    Positioned(
                      bottom: 0,
                      left: 10,
                      right: 10,
                      child: InventoryOverview(
                        data: dashboard,
                        onViewAll: widget.onViewInventory,
                      ),
                    ),
                  ],
                ),
              ),

              // LOW / OUT OF STOCK WARNINGS
              ..._buildWarnings(dashboard),

              // ESSENTIAL SUPPLIES
              _buildEssential(dashboard),

              // READINESS SCORE
              if (readiness != null)
                ReadinessCard(report: readiness!, onTap: _openReadiness),

              // RECENT ACTIVITY
              Padding(
                padding: const EdgeInsets.fromLTRB(25, 20, 15, 10),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: const Text(
                    'Recent Activity',
                    style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.bold,
                      color: AppColors.navy,
                    ),
                  ),
                ),
              ),

              ..._buildRecentActivity(dashboard),

              const SizedBox(height: 10),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildWarnings(Dashboard dashboard) {
    if (dashboard.attention.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 35, vertical: 18),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.lightBlue,
              borderRadius: BorderRadius.circular(30),
              border: Border.all(color: AppColors.green, width: 1.5),
            ),
            child: const Row(
              children: [
                Icon(Icons.check_circle_outline, color: AppColors.green),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'All supplies are well stocked.',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                  ),
                ),
              ],
            ),
          ),
        ),
      ];
    }

    // Show the three most urgent (out of stock first).
    return dashboard.attention.take(3).map((item) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 35, vertical: 6),
        child: InkWell(
          borderRadius: BorderRadius.circular(30),
          onTap: widget.onViewInventory,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.orange,
              borderRadius: BorderRadius.circular(30),
              border: Border.all(color: AppColors.red, width: 1.5),
            ),
            child: Row(
              children: [
                const Icon(Icons.error_outline, color: AppColors.red),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    item.message,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                const Icon(Icons.chevron_right, color: AppColors.red, size: 30),
              ],
            ),
          ),
        ),
      );
    }).toList();
  }

  Widget _buildEssential(Dashboard dashboard) {
    final total = dashboard.essentialTotal;
    final ready = dashboard.essentialReady;
    final progress = total == 0 ? 0.0 : ready / total;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 30, vertical: 5),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(25),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withValues(alpha: 0.15),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          const Icon(Icons.shopping_basket, size: 55, color: AppColors.navy),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Essential Supplies',
                  style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
                ),
                Text(
                  total == 0 ? 'None added yet' : '$ready/$total Ready!',
                  style: const TextStyle(
                    fontSize: 19,
                    color: AppColors.green,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 5),
                ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 12,
                    backgroundColor: AppColors.lightBlue,
                    valueColor: const AlwaysStoppedAnimation(AppColors.green),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildRecentActivity(Dashboard dashboard) {
    if (dashboard.recentActivity.isEmpty) {
      return [
        Container(
          margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
          padding: const EdgeInsets.all(20),
          width: double.infinity,
          decoration: BoxDecoration(
            color: AppColors.navy,
            borderRadius: BorderRadius.circular(25),
          ),
          child: const Text(
            'No activity yet. Add a supply to get started.',
            style: TextStyle(color: Colors.white, fontSize: 15),
          ),
        ),
      ];
    }

    final entries = dashboard.recentActivity.take(3).toList();
    return [
      for (var i = 0; i < entries.length; i++)
        Container(
          margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: AppColors.navy,
            borderRadius: BorderRadius.circular(25),
          ),
          child: Row(
            children: [
              Icon(
                entries[i].isAdded ? Icons.add_circle : Icons.remove_circle,
                size: 50,
                color: AppColors.lightBlue,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entries[i].title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      formatTimestamp(entries[i].createdAt),
                      style: const TextStyle(
                        color: AppColors.lightBlue,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
              ),
              if (i == 0)
                InkWell(
                  onTap: widget.onViewHistory,
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Text(
                      'View All →',
                      style: TextStyle(color: Colors.white, fontSize: 14),
                    ),
                  ),
                ),
            ],
          ),
        ),
    ];
  }
}

// READINESS CARD: how prepared the household is for the target days.
class ReadinessCard extends StatelessWidget {
  final ReadinessReport report;
  final VoidCallback? onTap;

  const ReadinessCard({super.key, required this.report, this.onTap});

  @override
  Widget build(BuildContext context) {
    final score = report.score;
    final color = score == null
        ? Colors.blueGrey
        : report.warning
        ? AppColors.red
        : AppColors.green;
    final people = peopleText(report.householdSize);
    final days = dayCountText(report.targetDays);

    return Container(
      key: const ValueKey('readiness-card'),
      margin: const EdgeInsets.symmetric(horizontal: 30, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(25),
        border: report.disasterMode
            ? Border.all(color: AppColors.red, width: 2)
            : null,
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withValues(alpha: 0.15),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(25),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Row(
            children: [
              Icon(Icons.shield_outlined, size: 55, color: color),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Readiness',
                            style: TextStyle(
                              fontSize: 21,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        if (score != null)
                          Text(
                            scoreText(score),
                            style: TextStyle(
                              fontSize: 21,
                              fontWeight: FontWeight.bold,
                              color: color,
                            ),
                          ),
                      ],
                    ),
                    if (report.disasterMode)
                      const Text(
                        'Disaster mode is on',
                        style: TextStyle(
                          color: AppColors.red,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    if (score == null)
                      const Text(
                        'Set the daily need per person on your supplies to '
                        'see how ready you are.',
                        style: TextStyle(fontSize: 13, color: Colors.black54),
                      )
                    else ...[
                      Text(
                        report.warning
                            ? 'Not enough for $people for $days. '
                                  'Check what to restock.'
                            : 'Supplies for $people for $days',
                        style: const TextStyle(
                          fontSize: 13,
                          color: Colors.black54,
                        ),
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: LinearProgressIndicator(
                          value: score / 100,
                          minHeight: 12,
                          backgroundColor: AppColors.lightBlue,
                          valueColor: AlwaysStoppedAnimation(color),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (onTap != null)
                const Icon(Icons.chevron_right, color: AppColors.navy),
            ],
          ),
        ),
      ),
    );
  }
}

// INVENTORY OVERVIEW CARD
class InventoryOverview extends StatelessWidget {
  final Dashboard data;
  final VoidCallback? onViewAll;

  const InventoryOverview({super.key, required this.data, this.onViewAll});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.lightBlue,
        borderRadius: BorderRadius.circular(25),
      ),
      child: Column(
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Inventory Overview',
                  style: TextStyle(
                    fontSize: 20,
                    color: AppColors.navy,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              InkWell(
                onTap: onViewAll,
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Text(
                    'View All →',
                    style: TextStyle(
                      fontSize: 17,
                      color: AppColors.navy,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 15),
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                StatItem(
                  icon: Icons.inventory_2,
                  value: '${data.totalItems}',
                  label: 'Total Items',
                  color: AppColors.navy,
                ),
                StatItem(
                  icon: Icons.check_circle,
                  value: '${data.available}',
                  label: 'Available',
                  color: AppColors.green,
                ),
                StatItem(
                  icon: Icons.warning,
                  value: '${data.lowStock}',
                  label: 'Low Stock',
                  color: const Color.fromARGB(255, 255, 95, 21),
                ),
                StatItem(
                  icon: Icons.cancel,
                  value: '${data.outOfStock}',
                  label: 'Out of Stock',
                  color: AppColors.red,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// REUSABLE STAT ITEM
class StatItem extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  final Color color;

  const StatItem({
    super.key,
    required this.icon,
    required this.value,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, size: 30, color: color),
          const SizedBox(height: 5),
          Text(
            value,
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11, color: AppColors.black),
          ),
        ],
      ),
    );
  }
}
