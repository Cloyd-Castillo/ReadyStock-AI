import 'package:flutter/material.dart';

class ItemDetailsScreen extends StatefulWidget {
  final String name;
  final String quantity;
  final String expiry;
  final String priority;
  final IconData icon;
  final Color priorityColor;

  const ItemDetailsScreen({
    super.key,
    required this.name,
    required this.quantity,
    required this.expiry,
    required this.priority,
    required this.icon,
    required this.priorityColor,
  });

  @override
  State<ItemDetailsScreen> createState() => _ItemDetailsScreenState();
}

class _ItemDetailsScreenState extends State<ItemDetailsScreen> {
  int stock = 2;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5FAFC),
      appBar: AppBar(
        backgroundColor: const Color(0xFF122F50),
        foregroundColor: Colors.white,
        title: const Text('Item Details'),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ITEM INFORMATION
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFFD9EDF3),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                children: [
                  Icon(
                    widget.icon,
                    size: 55,
                    color: const Color(0xFF122F50),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    widget.name,
                    style: const TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF122F50),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _statusLabel(
                        widget.priority,
                        widget.priorityColor,
                      ),
                      const SizedBox(width: 8),
                      _statusLabel(
                        stock <= 0 ? 'Out of Stock' : 'Available',
                        stock <= 0
                            ? Colors.red
                            : const Color(0xFF27B987),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Supply | Medical Kit',
                    style: TextStyle(color: Colors.black54),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 25),

            // QUANTITY DETAILS
            const Text(
              'Stock Information',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.bold,
                color: Color(0xFF122F50),
              ),
            ),
            const SizedBox(height: 12),

            _infoCard(
              'Remaining Quantity',
              '$stock kits',
            ),
            _infoCard(
              'Minimum Stock',
              '2 kits',
            ),
            _infoCard(
              'Expiration Date',
              widget.expiry == '--'
                  ? 'No Exp. Date'
                  : widget.expiry,
            ),

            const SizedBox(height: 25),

            // QUICK ACTIONS
            const Text(
              'Quick Actions',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.bold,
                color: Color(0xFF122F50),
              ),
            ),
            const SizedBox(height: 12),

            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      setState(() {
                        stock++;
                      });
                    },
                    icon: const Icon(Icons.add),
                    label: const Text('Add Stock'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF27B987),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        vertical: 14,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: stock > 0
                        ? () {
                            setState(() {
                              stock--;
                            });
                          }
                        : null,
                    icon: const Icon(Icons.remove),
                    label: const Text('Deduct Stock'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFD83F3F),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        vertical: 14,
                      ),
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 25),

            // NOTES
            const Text(
              'Notes',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.bold,
                color: Color(0xFF122F50),
              ),
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(15),
                border: Border.all(
                  color: const Color(0xFFD9EDF3),
                ),
              ),
              child: const Text(
                'e.g. keep away from kids',
                style: TextStyle(color: Colors.black54),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statusLabel(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _infoCard(String title, String value) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: const Color(0xFFD9EDF3),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Color(0xFF122F50),
              fontWeight: FontWeight.w500,
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              color: Color(0xFF122F50),
            ),
          ),
        ],
      ),
    );
  }
}
