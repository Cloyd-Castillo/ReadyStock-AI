import 'package:flutter/material.dart';

import '../api/api_service.dart';
import '../models/models.dart';
import '../utils/format.dart';
import '../utils/ui_helpers.dart';

/// Creates a supply, or edits one when [supply] is provided.
class AddSupplyScreen extends StatefulWidget {
  final Supply? supply;

  const AddSupplyScreen({super.key, this.supply});

  @override
  State<AddSupplyScreen> createState() => _AddSupplyScreenState();
}

class _AddSupplyScreenState extends State<AddSupplyScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController nameController;
  late final TextEditingController quantityController;
  late final TextEditingController minStockController;
  late final TextEditingController notesController;
  late final TextEditingController dailyNeedController;

  late String selectedCategory;
  late String selectedUnit;
  late String selectedPriority;
  DateTime? selectedDate;
  bool saving = false;

  final Color navy = kNavy;
  final Color lightBlue = kCardBlue;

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

  bool get isEditing => widget.supply != null;

  @override
  void initState() {
    super.initState();
    final s = widget.supply;
    nameController = TextEditingController(text: s?.name ?? '');
    quantityController = TextEditingController(text: '${s?.quantity ?? 2}');
    minStockController = TextEditingController(
      text: s?.minStock == null ? '' : '${s!.minStock}',
    );
    notesController = TextEditingController(text: s?.notes ?? '');
    dailyNeedController = TextEditingController(
      text: s?.perPersonDaily == null
          ? ''
          : '${s!.perPersonDaily}'.replaceFirst(RegExp(r'\.0$'), ''),
    );
    selectedCategory = s?.category ?? 'Disaster Kit';
    selectedUnit = s?.unit ?? 'Supply';
    selectedPriority = s?.priority ?? 'Essential';
    selectedDate = parseApiDate(s?.expiryDate);
  }

  Future<void> chooseDate() async {
    final now = DateTime.now();
    final initial = selectedDate ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      // Allow already-expired dates so existing items can be edited.
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );

    if (picked != null) {
      setState(() {
        selectedDate = picked;
      });
    }
  }

  Future<void> saveItem() async {
    if (saving || !_formKey.currentState!.validate()) return;

    final minText = minStockController.text.trim();
    final dailyNeedText = dailyNeedController.text.trim();
    final body = <String, dynamic>{
      'name': nameController.text.trim(),
      'category': selectedCategory,
      'quantity': int.parse(quantityController.text.trim()),
      'unit': selectedUnit,
      'priority': selectedPriority,
      'min_stock': minText.isEmpty ? null : int.parse(minText),
      'expiry_date': selectedDate == null ? null : toApiDate(selectedDate!),
      'notes': notesController.text.trim(),
      'per_person_daily': dailyNeedText.isEmpty
          ? null
          : double.parse(dailyNeedText),
    };

    setState(() => saving = true);
    try {
      if (isEditing) {
        await ApiService.instance.updateSupply(widget.supply!.id, body);
      } else {
        await ApiService.instance.createSupply(body);
      }
      if (!mounted) return;
      showMessage(context, isEditing ? 'Supply updated.' : 'Supply added.');
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => saving = false);
      showMessage(context, e.message);
    }
  }

  @override
  void dispose() {
    nameController.dispose();
    quantityController.dispose();
    minStockController.dispose();
    notesController.dispose();
    dailyNeedController.dispose();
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
        title: Text(
          isEditing ? 'Edit Supply' : 'Add Supply',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 22),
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
                    if (value.trim().length > 100) {
                      return 'Name must be at most 100 characters.';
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
                              final quantity = int.tryParse(
                                (value ?? '').trim(),
                              );
                              // New items need at least 1; existing items may be set to 0.
                              final min = isEditing ? 0 : 1;
                              if (quantity == null ||
                                  quantity < min ||
                                  quantity > 1000000) {
                                return 'Enter a whole number from $min to 1000000.';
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
                  children: ['Essential', 'Important', 'Others'].map((
                    priority,
                  ) {
                    final isSelected = selectedPriority == priority;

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
                            validator: (value) {
                              final text = (value ?? '').trim();
                              if (text.isEmpty) return null;
                              final n = int.tryParse(text);
                              if (n == null || n < 0 || n > 1000000) {
                                return 'Enter a whole number.';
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
                                          : toDisplayDate(selectedDate!),
                                      style: const TextStyle(fontSize: 13),
                                    ),
                                  ),
                                  if (selectedDate != null)
                                    GestureDetector(
                                      onTap: () =>
                                          setState(() => selectedDate = null),
                                      child: const Padding(
                                        padding: EdgeInsets.only(right: 6),
                                        child: Icon(Icons.close, size: 18),
                                      ),
                                    ),
                                  const Icon(Icons.calendar_month, size: 20),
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

                // DAILY NEED PER PERSON (feeds the readiness score)
                fieldLabel('Daily Need per Person (opt.)'),
                TextFormField(
                  key: const ValueKey('daily-need-field'),
                  controller: dailyNeedController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: inputDecoration('e.g. 2').copyWith(
                    suffixText: '$selectedUnit / person / day',
                    helperText:
                        'How much one person uses in a day. '
                        'Used for your readiness score.',
                    helperMaxLines: 2,
                  ),
                  validator: (value) {
                    final text = (value ?? '').trim();
                    if (text.isEmpty) return null;
                    final n = double.tryParse(text);
                    if (n == null || !n.isFinite || n <= 0 || n > 1000) {
                      return 'Enter a number above 0 and at most 1000.';
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 20),

                // NOTES
                fieldLabel('Notes (opt.)'),
                TextFormField(
                  controller: notesController,
                  maxLines: 3,
                  maxLength: 1000,
                  decoration: inputDecoration('Enter additional notes...'),
                ),

                const SizedBox(height: 30),

                // SAVE BUTTON
                SizedBox(
                  width: double.infinity,
                  height: 55,
                  child: ElevatedButton(
                    onPressed: saving ? null : saveItem,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: navy,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                    child: saving
                        ? const SizedBox(
                            height: 22,
                            width: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            isEditing ? 'Save Changes' : 'Save Item',
                            style: const TextStyle(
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
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFF122F50), width: 1.5),
      ),
    );
  }
}
