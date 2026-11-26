import 'package:flutter/material.dart';

class AddSupplyScreen extends StatefulWidget {
  const AddSupplyScreen({super.key});

  @override
  State<AddSupplyScreen> createState() => _AddSupplyScreenState();
}

class _AddSupplyScreenState extends State<AddSupplyScreen> {
  final _formKey = GlobalKey<FormState>();

  final TextEditingController nameController = TextEditingController();
  final TextEditingController quantityController =
      TextEditingController(text: '2');
  final TextEditingController minStockController =
      TextEditingController();
  final TextEditingController notesController =
      TextEditingController();

  String selectedCategory = 'Disaster Kit';
  String selectedUnit = 'Supply';
  String selectedPriority = 'Essential';
  DateTime? selectedDate;

  final Color navy = const Color(0xFF122F50);
  final Color lightBlue = const Color(0xFFD9EDF3);

  final List<String> categories = [
    'Disaster Kit',
    'Food',
    'Medical',
    'Tools',
    'Others',
  ];

  final List<String> units = [
    'Supply',
    'Pieces',
    'Packs',
    'Bottles',
    'Cans',
    'Boxes',
    'Kits',
    'Sacks',
  ];

  Future<void> chooseDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );

    if (picked != null) {
      setState(() {
        selectedDate = picked;
      });
    }
  }

  void saveItem() {
    if (_formKey.currentState!.validate()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Supply details completed! Backend saving is not connected yet.',
          ),
        ),
      );

      Navigator.pop(context);
    }
  }

  @override
  void dispose() {
    nameController.dispose();
    quantityController.dispose();
    minStockController.dispose();
    notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: navy,
        foregroundColor: Colors.white,
        centerTitle: true,
        title: const Text(
          'Add Supply',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 22,
          ),
        ),
      ),

      body: SafeArea(
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ITEM NAME
                fieldLabel('Item Name *'),
                TextFormField(
                  controller: nameController,
                  decoration: inputDecoration('e.g. Water'),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Please enter an item name.';
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 20),

                // CATEGORY
                fieldLabel('Category'),
                DropdownButtonFormField<String>(
                initialValue: selectedCategory,
                  decoration: inputDecoration(null),
                  items: categories.map((category) {
                    return DropdownMenuItem(
                      value: category,
                      child: Text(category),
                    );
                  }).toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setState(() {
                        selectedCategory = value;
                      });
                    }
                  },
                ),

                const SizedBox(height: 20),

                // QUANTITY AND UNIT
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          fieldLabel('Quantity *'),
                          TextFormField(
                            controller: quantityController,
                            keyboardType: TextInputType.number,
                            decoration: inputDecoration('2'),
                            validator: (value) {
                              final quantity = int.tryParse(value ?? '');
                              if (quantity == null || quantity <= 0) {
                                return 'Enter a valid quantity.';
                              }
                              return null;
                            },
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(width: 15),

                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          fieldLabel('Unit'),
                          DropdownButtonFormField<String>(
                            initialValue: selectedUnit,
                            decoration: inputDecoration(null),
                            items: units.map((unit) {
                              return DropdownMenuItem(
                                value: unit,
                                child: Text(unit),
                              );
                            }).toList(),
                            onChanged: (value) {
                              if (value != null) {
                                setState(() {
                                  selectedUnit = value;
                                });
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                // PRIORITY LABEL
                fieldLabel('Priority Label'),
                Wrap(
                  spacing: 8,
                  children: [
                    'Essential',
                    'Important',
                    'Others',
                  ].map((priority) {
                    final isSelected =
                        selectedPriority == priority;

                    return ChoiceChip(
                      label: Text(priority),
                      selected: isSelected,
                      showCheckmark: false,
                      selectedColor: lightBlue,
                      backgroundColor: Colors.white,
                      side: BorderSide(
                        color: isSelected ? navy : Colors.grey.shade400,
                      ),
                      labelStyle: TextStyle(
                        color: navy,
                        fontWeight: isSelected
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                      onSelected: (selected) {
                        setState(() {
                          selectedPriority = priority;
                        });
                      },
                    );
                  }).toList(),
                ),

                const SizedBox(height: 20),

                // MINIMUM STOCK AND EXPIRY DATE
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          fieldLabel('Min. Stock (opt.)'),
                          TextFormField(
                            controller: minStockController,
                            keyboardType: TextInputType.number,
                            decoration: inputDecoration('e.g. 5'),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(width: 15),

                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          fieldLabel('Expiry Date (opt.)'),
                          InkWell(
                            onTap: chooseDate,
                            child: InputDecorator(
                              decoration: inputDecoration(null),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      selectedDate == null
                                          ? 'Select Date'
                                          : '${selectedDate!.day}/${selectedDate!.month}/${selectedDate!.year}',
                                      style: const TextStyle(
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                  const Icon(
                                    Icons.calendar_month,
                                    size: 20,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                // NOTES
                fieldLabel('Notes (opt.)'),
                TextFormField(
                  controller: notesController,
                  maxLines: 3,
                  decoration: inputDecoration(
                    'Enter additional notes...',
                  ),
                ),

                const SizedBox(height: 30),

                // SAVE BUTTON
                SizedBox(
                  width: double.infinity,
                  height: 55,
                  child: ElevatedButton(
                    onPressed: saveItem,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: navy,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                    child: const Text(
                      'Save Item',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget fieldLabel(String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: Color(0xFF122F50),
        ),
      ),
    );
  }

  InputDecoration inputDecoration(String? hint) {
    return InputDecoration(
      hintText: hint,
      filled: true,
      fillColor: const Color(0xFFF2F6F8),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 15,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: Colors.grey.shade300,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(
          color: Color(0xFF122F50),
          width: 1.5,
        ),
      ),
    );
  }
}
