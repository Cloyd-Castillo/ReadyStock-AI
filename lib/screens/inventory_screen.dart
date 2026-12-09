import 'dart:async';

import 'package:flutter/material.dart';

import '../api/api_service.dart';
import '../models/models.dart';
import '../utils/strings.dart';
import '../utils/ui_helpers.dart';
import 'add_supply_screen.dart';
import 'item_details_screen.dart';
import 'tutorial/tutorial_target.dart';

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  final TextEditingController searchController = TextEditingController();
  Timer? _debounce;
  int _requestId = 0; // used to ignore out-of-date responses

  int selectedCategory = 0;

  // Must match LocalStore.categories (plus 'All').
  final List<String> categories = [
    'All',
    'Disaster Kit',
    'Food',
    'Medical',
    'Tools',
    'Others',
  ];

  List<Supply> supplies = [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    searchController.dispose();
    super.dispose();
  }

  Future<void> _load({bool showSpinner = true}) async {
    final requestId = ++_requestId;
    if (showSpinner) {
      setState(() {
        loading = true;
        error = null;
      });
    }
    try {
      final result = await ApiService.instance.listSupplies(
        search: searchController.text,
        category: categories[selectedCategory],
      );
      if (!mounted || requestId != _requestId) return;
      setState(() {
        supplies = result;
        loading = false;
        error = null;
      });
    } on ApiException catch (e) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        loading = false;
        error = e.message;
      });
    }
  }

  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), _load);
  }

  Future<void> _openAdd() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const AddSupplyScreen()),
    );
    if (mounted) _load(showSpinner: false);
  }

  Future<void> _openDetails(Supply supply) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ItemDetailsScreen(supply: supply),
      ),
    );
    if (mounted) _load(showSpinner: false);
  }

  Widget _buildBody() {
    if (loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (error != null) {
      return ErrorView(message: error!, onRetry: _load);
    }

    final hasFilter =
        searchController.text.trim().isNotEmpty || selectedCategory != 0;

    if (supplies.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => _load(showSpinner: false),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 120),
            Center(
              child: Text(
                tr(hasFilter ? 'inventory.noResults' : 'inventory.empty'),
                style: const TextStyle(color: Colors.grey, fontSize: 16),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _load(showSpinner: false),
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 90),
        itemCount: supplies.length,
        itemBuilder: (context, index) {
          final supply = supplies[index];
          return TutorialTarget(
            id: 'supply-${supply.id}',
            child: SupplyCard(
              supply: supply,
              onTap: () => _openDetails(supply),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: kNavy,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        title: Text(
          tr('inventory.title'),
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 24),
        ),
      ),
      body: Column(
        children: [
          // SEARCH BAR
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 15),
            child: TextField(
              controller: searchController,
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                hintText: tr('inventory.search'),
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
                    label: Text(trLabel(categories[index])),
                    selected: isSelected,
                    onSelected: (_) {
                      setState(() => selectedCategory = index);
                      _load();
                    },
                    selectedColor: kNavy,
                    backgroundColor: const Color(0xFFEAF2F7),
                    labelStyle: TextStyle(
                      color: isSelected ? Colors.white : kNavy,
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
          Expanded(child: _buildBody()),
        ],
      ),

      // ADD SUPPLY BUTTON
      floatingActionButton: TutorialTarget(
        id: 'inventory-add',
        child: FloatingActionButton(
          onPressed: _openAdd,
          backgroundColor: kNavy,
          foregroundColor: Colors.white,
          child: const Icon(Icons.add),
        ),
      ),
    );
  }
}

// REUSABLE SUPPLY CARD
class SupplyCard extends StatelessWidget {
  final Supply supply;
  final VoidCallback onTap;

  const SupplyCard({super.key, required this.supply, required this.onTap});

  Widget _pill(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 15),
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: kCardBlue,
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
              child: Icon(supplyIcon(supply.icon), color: kNavy, size: 35),
            ),

            const SizedBox(width: 15),

            // SUPPLY DETAILS
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    supply.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: kNavy,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '${supply.quantityLabel} | ${supply.expiryLabel}',
                    style: TextStyle(
                      fontSize: 13,
                      color: supply.isExpired ? kRed : Colors.black87,
                      fontWeight: supply.isExpired
                          ? FontWeight.bold
                          : FontWeight.normal,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(width: 8),

            // PRIORITY + STOCK STATUS
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                _pill(trLabel(supply.priority), priorityColor(supply.priority)),
                if (supply.status != 'available') ...[
                  const SizedBox(height: 6),
                  _pill(statusLabel(supply.status), statusColor(supply.status)),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
