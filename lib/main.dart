import 'package:flutter/material.dart';
import 'screens/inventory_screen.dart';
import 'screens/usage_history_screen.dart';
import 'screens/notification_screen.dart';
import 'screens/settings_screen.dart';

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
        colorScheme: ColorScheme.fromSeed(
          seedColor: AppColors.navy,
        ),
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

  final List<String> pageTitles = [
    'ReadyStock',
    'Inventory',
    'Usage History',
    'Notifications',
    'Settings',
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: selectedIndex == 0
    ? const DashboardScreen()
    : selectedIndex == 1
        ? const InventoryScreen()
        : selectedIndex == 2
            ? const UsageHistoryScreen()
            : selectedIndex == 3
              ? const NotificationsScreen()
              : selectedIndex == 4 
                ? const SettingsScreen()
                : Center(
                    child: Text(pageTitles[selectedIndex]),
                  ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: AppColors.white,
          border: Border.all(
            color: AppColors.navy,
            width: 2,
          ),
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(38),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              vertical: 8,
              horizontal: 12,
            ),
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
      onPressed: () {
        setState(() {
          selectedIndex = index;
        });
      },
      icon: Icon(
        icon,
        size: 35,
        color: selectedIndex == index
            ? AppColors.navy
            : Colors.blueGrey,
      ),
    );
  }
}

// DASHBOARD SCREEN
class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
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
                          padding: EdgeInsets.only(
                            top: 28,
                            left: 25,
                          ),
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
                            color: Colors.white.withValues(alpha: 0.75)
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
                    child: InventoryOverview(),
                  ),
                ],
              ),
            ),

            // LOW STOCK WARNING
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 35,
                vertical: 18,
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 15,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: AppColors.orange,
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(
                    color: AppColors.red,
                    width: 1.5,
                  ),
                ),
                child: const Row(
                  children: [
                    Icon(
                      Icons.error_outline,
                      color: AppColors.red,
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Canned Goods is running low!',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.chevron_right,
                      color: AppColors.red,
                      size: 30,
                    ),
                  ],
                ),
              ),
            ),

            // ESSENTIAL SUPPLIES
            Container(
              margin: const EdgeInsets.symmetric(
                horizontal: 30,
                vertical: 5,
              ),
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
                  const Icon(
                    Icons.shopping_basket,
                    size: 55,
                    color: AppColors.navy,
                  ),
                  const SizedBox(width: 15),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Essential Supplies',
                          style: TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const Text(
                          '4/5 Ready!',
                          style: TextStyle(
                            fontSize: 19,
                            color: AppColors.green,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 5),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: const LinearProgressIndicator(
                            value: 0.8,
                            minHeight: 12,
                            backgroundColor: AppColors.lightBlue,
                            valueColor: AlwaysStoppedAnimation(
                              AppColors.green,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // RECENT ACTIVITY
            Padding(
              padding: const EdgeInsets.fromLTRB(25, 20, 15, 10),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Recent Activity',
                  style: TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.bold,
                    color: AppColors.navy,
                  ),
                ),
              ),
            ),

            Container(
              margin: const EdgeInsets.fromLTRB(10, 0, 10, 20),
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: AppColors.navy,
                borderRadius: BorderRadius.circular(25),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.water_drop,
                    size: 50,
                    color: AppColors.lightBlue,
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Added 3 bottles of water',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        SizedBox(height: 5),
                        Text(
                          'Today, 10:33 AM',
                          style: TextStyle(
                            color: AppColors.lightBlue,
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    'View All →',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// INVENTORY OVERVIEW CARD
class InventoryOverview extends StatelessWidget {
  const InventoryOverview({super.key});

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
          const Row(
            children: [
              Expanded(
                child: Text(
                  'Inventory Overview',
                  style: TextStyle(
                    fontSize: 20,
                    color: AppColors.navy,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Text(
                'View All →',
                style: TextStyle(
                  fontSize: 17,
                  color: AppColors.navy,
                  fontWeight: FontWeight.bold,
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
            child: const Row(
              children: [
                StatItem(
                  icon: Icons.inventory_2,
                  value: '25',
                  label: 'Total Items',
                  color: AppColors.navy,
                ),
                StatItem(
                  icon: Icons.check_circle,
                  value: '25',
                  label: 'Available',
                  color: AppColors.green,
                ),
                StatItem(
                  icon: Icons.warning,
                  value: '5',
                  label: 'Low Stock',
                  color: Color.fromARGB(255, 255, 95, 21),
                ),
                StatItem(
                  icon: Icons.cancel,
                  value: '3',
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
          Icon(
            icon,
            size: 30,
            color: color,
          ),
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
            style: const TextStyle(
              fontSize: 11,
              color: AppColors.black,
            ),
          ),
        ],
      ),
    );
  }
}
