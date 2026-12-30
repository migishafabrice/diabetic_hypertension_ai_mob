import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/local_food_intake.dart';
import '../../provider/auth_provider.dart';
import '../../provider/food_provider.dart';
import '../../widgets/components.dart';
import '../../widgets/date_picker.dart';
import 'entry_common.dart';

class FoodIntakeEntry extends ConsumerStatefulWidget {
  const FoodIntakeEntry({super.key});

  @override
  ConsumerState<FoodIntakeEntry> createState() => _FoodIntakeEntryState();
}

class _FoodIntakeEntryState extends ConsumerState<FoodIntakeEntry> {
  final _formKey = GlobalKey<FormState>();
  final _foodController = TextEditingController();
  final _caloriesController = TextEditingController();
  final _noteController = TextEditingController();
  final _dateController = TextEditingController();
  final _timeController = TextEditingController();

  static const _mealTypes = ['Breakfast', 'Lunch', 'Dinner', 'Snack'];
  static const _portionSizes = ['Light', 'Moderate', 'Heavy'];

  String _mealType = 'Breakfast';
  String _portionSize = 'Moderate';

  @override
  void initState() {
    super.initState();
    _dateController.text = Datepicker.todayIso();
    _timeController.text = Datepicker.nowTimeIso();
    Future.microtask(() {
      final user = ref.read(authProvider);
      if (user?.id != null) {
        ref.read(foodProvider.notifier).getFoodEntries(user!.id!);
      }
    });
  }

  @override
  void dispose() {
    _foodController.dispose();
    _caloriesController.dispose();
    _noteController.dispose();
    _dateController.dispose();
    _timeController.dispose();
    super.dispose();
  }

  Color _portionColor(String? p) {
    switch ((p ?? '').toLowerCase()) {
      case 'light':
        return Colors.teal;
      case 'moderate':
        return Colors.green;
      case 'heavy':
        return Colors.orange;
      default:
        return Colors.blueGrey;
    }
  }

  Future<void> _saveEntry() async {
    if (!_formKey.currentState!.validate()) return;
    final user = ref.read(authProvider);
    if (user?.id == null) return;

    final calText = _caloriesController.text.trim();
    final entry = LocalFoodIntake(
      userid: user!.id!,
      foodDescription: _foodController.text.trim(),
      mealType: _mealType,
      portionSize: _portionSize,
      calories: calText.isEmpty ? null : int.tryParse(calText),
      intakeDate: _dateController.text.trim(),
      intakeTime: Datepicker.normalizeTimeIso(_timeController.text),
      note: _noteController.text.trim().isEmpty ? null : _noteController.text.trim(),
    );

    await ref.read(foodProvider.notifier).addFoodEntry(entry);
    if (!mounted) return;
    _foodController.clear();
    _caloriesController.clear();
    _noteController.clear();
    _dateController.text = Datepicker.todayIso();
    _timeController.text = Datepicker.nowTimeIso();
    showErrorSnackBar(
      context,
      'Meal logged successfully.',
      Icons.check_circle,
      Colors.green,
    );
  }

  void _showEditModal(LocalFoodIntake item) {
    final editFormKey = GlobalKey<FormState>();
    final foodCtrl = TextEditingController(text: item.foodDescription);
    final calCtrl = TextEditingController(text: item.calories?.toString() ?? '');
    final noteCtrl = TextEditingController(text: item.note ?? '');
    final dateCtrl = TextEditingController(text: item.intakeDate);
    final timeCtrl = TextEditingController(
      text: Datepicker.normalizeTimeIso(item.intakeTime),
    );
    String mealVal = _mealTypes.contains(item.mealType) ? item.mealType! : 'Lunch';
    String portionVal = _portionSizes.contains(item.portionSize)
        ? item.portionSize!
        : 'Moderate';

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (modalCtx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(modalCtx).viewInsets.bottom + 20,
            left: 20,
            right: 20,
            top: 20,
          ),
          child: SingleChildScrollView(
            child: Form(
              key: editFormKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Edit Meal Log',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF2E7D32),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: foodCtrl,
                    decoration: entryInputDecoration('Meal Description', Icons.restaurant),
                    validator: (v) => EntryValidators.requiredText(v, 'meal description', maxLength: 500),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: mealVal,
                          decoration: entryInputDecoration('Meal Type', Icons.schedule),
                          items: _mealTypes
                              .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setModalState(() => mealVal = v);
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: portionVal,
                          decoration: entryInputDecoration('Portion', Icons.pie_chart_outline),
                          items: _portionSizes
                              .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setModalState(() => portionVal = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: calCtrl,
                    keyboardType: TextInputType.number,
                    decoration: entryInputDecoration('Calories (optional)', Icons.local_fire_department),
                    validator: (v) => EntryValidators.intRange(
                      v,
                      min: 0,
                      max: 5000,
                      label: 'Calories',
                      optional: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Datepicker(dateController: dateCtrl, timeController: timeCtrl),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: noteCtrl,
                    decoration: entryInputDecoration('Note (optional)', Icons.notes),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2E7D32),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    onPressed: () async {
                      if (!editFormKey.currentState!.validate()) return;
                      final updated = item.copyWith(
                        foodDescription: foodCtrl.text.trim(),
                        mealType: mealVal,
                        portionSize: portionVal,
                        calories: calCtrl.text.trim().isEmpty
                            ? null
                            : int.tryParse(calCtrl.text.trim()),
                        intakeDate: dateCtrl.text.trim(),
                        intakeTime: Datepicker.normalizeTimeIso(timeCtrl.text),
                        note: noteCtrl.text.trim().isEmpty
                            ? null
                            : noteCtrl.text.trim(),
                      );
                      await ref.read(foodProvider.notifier).updateFoodEntry(updated);
                      if (modalCtx.mounted) Navigator.pop(modalCtx);
                    },
                    child: const Text('Save Changes'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ).whenComplete(() {
      foodCtrl.dispose();
      calCtrl.dispose();
      noteCtrl.dispose();
      dateCtrl.dispose();
      timeCtrl.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final entries = ref.watch(foodProvider);
    final user = ref.watch(authProvider);

    return EntryPageScaffold(
      title: 'Food & Meal Log',
      subtitle: 'Track meals and Light / Moderate / Heavy portions',
      icon: Icons.restaurant,
      navIndex: 3,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextFormField(
                        controller: _foodController,
                        decoration: entryInputDecoration(
                          'What did you eat?',
                          Icons.restaurant,
                        ),
                        validator: (v) =>
                            EntryValidators.requiredText(v, 'food description', maxLength: 500),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              value: _mealType,
                              decoration: entryInputDecoration(
                                'Meal Type',
                                Icons.schedule,
                              ),
                              items: _mealTypes
                                  .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                                  .toList(),
                              onChanged: (v) {
                                if (v != null) setState(() => _mealType = v);
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              value: _portionSize,
                              decoration: entryInputDecoration(
                                'Portion Size',
                                Icons.pie_chart_outline,
                              ),
                              items: _portionSizes
                                  .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                                  .toList(),
                              onChanged: (v) {
                                if (v != null) setState(() => _portionSize = v);
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _caloriesController,
                        keyboardType: TextInputType.number,
                        decoration: entryInputDecoration(
                          'Estimated Calories (optional)',
                          Icons.local_fire_department,
                        ),
                        validator: (v) => EntryValidators.intRange(
                          v,
                          min: 0,
                          max: 5000,
                          label: 'Calories',
                          optional: true,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Datepicker(
                        dateController: _dateController,
                        timeController: _timeController,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _noteController,
                        decoration: entryInputDecoration(
                          'Note (optional)',
                          Icons.notes,
                        ),
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        onPressed: _saveEntry,
                        icon: const Icon(Icons.save),
                        label: const Text('Save Meal'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF2E7D32),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'Recent Meals',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            if (entries.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                    'No meals logged yet.',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            else
              ...entries.map((item) {
                final calStr = item.calories != null ? ' • ${item.calories} kcal' : '';
                final noteStr = (item.note != null && item.note!.isNotEmpty)
                    ? '\nNote: ${item.note}'
                    : '';
                return CommonHistory(
                  title: '${item.foodDescription} (${item.mealType ?? 'Meal'})',
                  subtitle:
                      '${item.intakeDate} at ${Datepicker.formatDisplayTime(item.intakeTime)}$calStr$noteStr',
                  badgeText: item.portionSize ?? 'Logged',
                  badgeColor: _portionColor(item.portionSize),
                  icon: Icons.restaurant,
                  onEdit: () => _showEditModal(item),
                  onDelete: () {
                    if (item.id != null && user?.id != null) {
                      ref
                          .read(foodProvider.notifier)
                          .deleteFoodEntry(item.id!, user!.id!);
                    }
                  },
                );
              }),
          ],
        ),
      ),
    );
  }
}
