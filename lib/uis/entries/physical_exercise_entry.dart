import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/local_physical_activity.dart';
import '../../provider/auth_provider.dart';
import '../../provider/exercise_provider.dart';
import '../../widgets/components.dart';
import '../../widgets/date_picker.dart';
import 'entry_common.dart';

class PhysicalExerciseEntry extends ConsumerStatefulWidget {
  const PhysicalExerciseEntry({super.key});

  @override
  ConsumerState<PhysicalExerciseEntry> createState() =>
      _PhysicalExerciseEntryState();
}

class _PhysicalExerciseEntryState extends ConsumerState<PhysicalExerciseEntry> {
  final _formKey = GlobalKey<FormState>();
  final _durationController = TextEditingController();
  final _caloriesController = TextEditingController();
  final _noteController = TextEditingController();
  final _dateController = TextEditingController();
  final _timeController = TextEditingController();

  static const _exerciseTypes = [
    'Walking',
    'Running',
    'Cycling',
    'Swimming',
    'Yoga',
    'Strength Training',
    'Dancing',
    'Other',
  ];
  static const _intensities = ['Low', 'Moderate', 'Vigorous'];

  String _exerciseType = 'Walking';
  String _intensity = 'Moderate';

  @override
  void initState() {
    super.initState();
    _dateController.text = Datepicker.todayIso();
    _timeController.text = Datepicker.nowTimeIso();
    Future.microtask(() {
      final user = ref.read(authProvider);
      if (user?.id != null) {
        ref.read(exerciseProvider.notifier).getExerciseEntries(user!.id!);
      }
    });
  }

  @override
  void dispose() {
    _durationController.dispose();
    _caloriesController.dispose();
    _noteController.dispose();
    _dateController.dispose();
    _timeController.dispose();
    super.dispose();
  }

  Future<void> _saveEntry() async {
    if (!_formKey.currentState!.validate()) return;
    final user = ref.read(authProvider);
    if (user?.id == null) return;

    final calText = _caloriesController.text.trim();
    final entry = LocalPhysicalActivity(
      userid: user!.id!,
      exerciseType: _exerciseType,
      intensity: _intensity,
      durationMinutes: int.parse(_durationController.text.trim()),
      caloriesBurned: calText.isEmpty ? null : int.tryParse(calText),
      exerciseDate: _dateController.text.trim(),
      exerciseTime: Datepicker.normalizeTimeIso(_timeController.text),
      note: _noteController.text.trim().isEmpty ? null : _noteController.text.trim(),
    );

    await ref.read(exerciseProvider.notifier).addExerciseEntry(entry);
    if (!mounted) return;
    _durationController.clear();
    _caloriesController.clear();
    _noteController.clear();
    _dateController.text = Datepicker.todayIso();
    _timeController.text = Datepicker.nowTimeIso();
    showErrorSnackBar(
      context,
      'Physical activity logged.',
      Icons.check_circle,
      Colors.green,
    );
  }

  void _showEditModal(LocalPhysicalActivity item) {
    final editFormKey = GlobalKey<FormState>();
    final durCtrl = TextEditingController(text: item.durationMinutes.toString());
    final calCtrl =
        TextEditingController(text: item.caloriesBurned?.toString() ?? '');
    final noteCtrl = TextEditingController(text: item.note ?? '');
    final dateCtrl = TextEditingController(text: item.exerciseDate);
    final timeCtrl = TextEditingController(
      text: Datepicker.normalizeTimeIso(item.exerciseTime),
    );
    String typeVal = _exerciseTypes.contains(item.exerciseType)
        ? item.exerciseType
        : 'Other';
    String intensityVal = _intensities.contains(item.intensity)
        ? item.intensity!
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
                    'Edit Physical Activity',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF2E7D32),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: typeVal,
                    decoration: entryInputDecoration('Exercise Type', Icons.directions_run),
                    items: _exerciseTypes
                        .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setModalState(() => typeVal = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: durCtrl,
                          keyboardType: TextInputType.number,
                          decoration: entryInputDecoration('Duration (min)', Icons.timer),
                          validator: (v) => EntryValidators.intRange(
                            v,
                            min: 1,
                            max: 600,
                            label: 'Duration (minutes)',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: intensityVal,
                          decoration: entryInputDecoration('Intensity', Icons.speed),
                          items: _intensities
                              .map((i) => DropdownMenuItem(value: i, child: Text(i)))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setModalState(() => intensityVal = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: calCtrl,
                    keyboardType: TextInputType.number,
                    decoration: entryInputDecoration(
                      'Calories Burned (optional)',
                      Icons.local_fire_department,
                    ),
                    validator: (v) => EntryValidators.intRange(
                      v,
                      min: 0,
                      max: 5000,
                      label: 'Calories burned',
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
                        exerciseType: typeVal,
                        intensity: intensityVal,
                        durationMinutes: int.parse(durCtrl.text.trim()),
                        caloriesBurned: calCtrl.text.trim().isEmpty
                            ? null
                            : int.tryParse(calCtrl.text.trim()),
                        exerciseDate: dateCtrl.text.trim(),
                        exerciseTime: Datepicker.normalizeTimeIso(timeCtrl.text),
                        note: noteCtrl.text.trim().isEmpty
                            ? null
                            : noteCtrl.text.trim(),
                      );
                      await ref
                          .read(exerciseProvider.notifier)
                          .updateExerciseEntry(updated);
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
      durCtrl.dispose();
      calCtrl.dispose();
      noteCtrl.dispose();
      dateCtrl.dispose();
      timeCtrl.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final entries = ref.watch(exerciseProvider);
    final user = ref.watch(authProvider);

    return EntryPageScaffold(
      title: 'Physical Activity',
      subtitle: 'WHO Target: >= 150 minutes/week',
      icon: Icons.directions_run,
      navIndex: 4,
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
                      DropdownButtonFormField<String>(
                        value: _exerciseType,
                        decoration: entryInputDecoration(
                          'Exercise Type',
                          Icons.directions_run,
                        ),
                        items: _exerciseTypes
                            .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _exerciseType = v);
                        },
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _durationController,
                              keyboardType: TextInputType.number,
                              decoration: entryInputDecoration(
                                'Duration (minutes)',
                                Icons.timer,
                              ),
                              validator: (v) => EntryValidators.intRange(
                                v,
                                min: 1,
                                max: 600,
                                label: 'Duration (minutes)',
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              value: _intensity,
                              decoration: entryInputDecoration(
                                'Intensity',
                                Icons.speed,
                              ),
                              items: _intensities
                                  .map((i) => DropdownMenuItem(value: i, child: Text(i)))
                                  .toList(),
                              onChanged: (v) {
                                if (v != null) setState(() => _intensity = v);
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
                          'Calories Burned (optional)',
                          Icons.local_fire_department,
                        ),
                        validator: (v) => EntryValidators.intRange(
                          v,
                          min: 0,
                          max: 5000,
                          label: 'Calories burned',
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
                        label: const Text('Save Activity'),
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
              'Recent Activities',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            if (entries.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                    'No physical activities logged yet.',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            else
              ...entries.map((item) {
                final calPart = item.caloriesBurned != null
                    ? ' • ${item.caloriesBurned} kcal'
                    : '';
                final notePart = (item.note != null && item.note!.isNotEmpty)
                    ? '\nNote: ${item.note}'
                    : '';
                return CommonHistory(
                  title: '${item.exerciseType} (${item.durationMinutes} min)',
                  subtitle:
                      '${item.exerciseDate} at ${Datepicker.formatDisplayTime(item.exerciseTime)}$calPart$notePart',
                  badgeText: item.intensity ?? 'Moderate',
                  badgeColor: Colors.blue,
                  icon: Icons.directions_run,
                  onEdit: () => _showEditModal(item),
                  onDelete: () {
                    if (item.id != null && user?.id != null) {
                      ref
                          .read(exerciseProvider.notifier)
                          .deleteExerciseEntry(item.id!, user!.id!);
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
