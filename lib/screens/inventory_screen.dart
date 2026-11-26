import 'package:flutter/material.dart';
import 'add_supply_screen.dart';
import 'item_details_screen.dart';

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  int selectedCategory = 0;

  final TextEditingController searchController =
      TextEditingController();

  final List<String> categories = [
    'All',
    'Food',
    'Medical',
    'Tools',
    'Others',
  ];

  final List<Map<String, String>> supplies = [
    {
      'name': 'Sack of rice',
      'quantity': '3 Sacks',
      'expiry': 'Exp: --',
      'priority': 'Essential',
      'category': 'Food',
      'icon': 'rice',
    },
    {
      'name': 'First Aid Kit',
      'quantity': '2 Kits',
      'expiry': 'Exp: --',
      'priority': 'Important',
      'category': 'Medical',
      'icon': 'medical',
    },
    {
      'name': 'Flashlight',
      'quantity': '4 pcs',
      'expiry': 'Exp: --',
      'priority': 'Important',
      'category': 'Tools',
      'icon': 'tools',
    },
    {
      'name': 'Drinking Water',
      'quantity': '5 packs',
      'expiry': 'Exp: Jan 2027',
      'priority': 'Essential',
      'category': 'Food',
      'icon': 'water',
    },
  ];

  IconData getSupplyIcon(String icon) {
    switch (icon) {
      case 'rice':
        return Icons.rice_bowl;
      case 'medical':
        return Icons.medical_services;
      case 'tools':
        return Icons.flashlight_on;
      case 'water':
        return Icons.water_drop;
      default:
        return Icons.inventory_2;
    }
  }

  Color getPriorityColor(String priority) {
    switch (priority) {
      case 'Essential':
        return const Color(0xFF2E9B70);
      case 'Important':
        return const Color(0xFFE5A13A);
      default:
        return Colors.grey;
    }
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filteredSupplies = supplies.where((supply) {
      final matchesSearch = supply['name']!
          .toLowerCase()
          .contains(searchController.text.toLowerCase());

      final matchesCategory = selectedCategory == 0 ||
          supply['category'] == categories[selectedCategory];

      return matchesSearch && matchesCategory;
    }).toList();

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: const Color(0xFF122F50),
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        title: const Text(
          'Inventory',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 24,
          ),
        ),
      ),

      body: Column(
        children: [
          // SEARCH BAR
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 15),
            child: TextField(
              controller: searchController,
              onChanged: (value) {
                setState(() {});
              },
              decoration: InputDecoration(
                hintText: 'Search supplies...',
                prefixIcon: const Icon(Icons.search),
                filled: true,
                fillColor: const Color(0xFFF0F4F7),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),

          // CATEGORY FILTERS
          SizedBox(
            height: 45,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 15),
              itemCount: categories.length,
              itemBuilder: (context, index) {
                final isSelected = selectedCategory == index;

                return Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: ChoiceChip(
                    label: Text(categories[index]),
                    selected: isSelected,
                    onSelected: (selected) {
                      setState(() {
                        selectedCategory = index;
                      });
                    },
                    selectedColor: const Color(0xFF122F50),
                    backgroundColor: const Color(0xFFEAF2F7),
                    labelStyle: TextStyle(
                      color: isSelected
                          ? Colors.white
                          : const Color(0xFF122F50),
                      fontWeight: FontWeight.w600,
                    ),
                    showCheckmark: false,
                  ),
                );
              },
            ),
          ),

          const SizedBox(height: 15),

          // INVENTORY LIST
          Expanded(
            child: filteredSupplies.isEmpty
                ? const Center(
                    child: Text(
                      'No supplies found.',
                      style: TextStyle(
                        color: Colors.grey,
                        fontSize: 16,
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                    ),
                    itemCount: filteredSupplies.length,
                    itemBuilder: (context, index) {
                      final supply = filteredSupplies[index];

                      return SupplyCard(
                        name: supply['name']!,
                        quantity: supply['quantity']!,
                        expiry: supply['expiry']!,
                        priority: supply['priority']!,
                        icon: getSupplyIcon(supply['icon']!),
                        priorityColor:
                            getPriorityColor(supply['priority']!),
                      );
                    },
                  ),
          ),
        ],
      ),

      // ADD SUPPLY BUTTON
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => const AddSupplyScreen(),
            ),
          );
        },
        backgroundColor: const Color(0xFF122F50),
        foregroundColor: Colors.white,
        child: const Icon(Icons.add),
      ),
    );
  }
}

// REUSABLE SUPPLY CARD
class SupplyCard extends StatelessWidget {
  final String name;
  final String quantity;
  final String expiry;
  final String priority;
  final IconData icon;
  final Color priorityColor;

  const SupplyCard({
    super.key,
    required this.name,
    required this.quantity,
    required this.expiry,
    required this.priority,
    required this.icon,
    required this.priorityColor,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => ItemDetailsScreen(
              name: name,
              quantity: quantity,
              expiry: expiry,
              priority: priority,
              icon: icon,
              priorityColor: priorityColor,
            ),
          ),
        );
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 15),
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: const Color(0xFFD9EDF3),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          children: [
            // SUPPLY ICON
            Container(
              height: 65,
              width: 65,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(15),
              ),
              child: Icon(
                icon,
                color: const Color(0xFF122F50),
                size: 35,
              ),
            ),

            const SizedBox(width: 15),

            // SUPPLY DETAILS
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF122F50),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '$quantity | $expiry',
                    style: const TextStyle(
                      fontSize: 13,
                      color: Colors.black87,
                    ),
                  ),
                ],
              ),
            ),

            // PRIORITY LABEL
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 6,
              ),
              decoration: BoxDecoration(
                color: priorityColor,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                priority,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}