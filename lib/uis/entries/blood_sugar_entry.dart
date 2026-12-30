import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/local_blood_sugar.dart';
import '../../provider/auth_provider.dart';
import '../../provider/blood_sugar_provider.dart';
import '../../services/clinical_scoring_service.dart';
import '../../widgets/components.dart';
import '../../widgets/date_picker.dart';
import 'entry_common.dart';

class BloodSugarEntry extends ConsumerStatefulWidget {
  const BloodSugarEntry({super.key});

  @override
  ConsumerState<BloodSugarEntry> createState() => _BloodSugarEntryState();
}

class _BloodSugarEntryState extends ConsumerState<BloodSugarEntry> {
  final _formKey = GlobalKey<FormState>();
  final _levelController = TextEditingController();
  final _noteController = TextEditingController();
  final _dateController = TextEditingController();
  final _timeController = TextEditingController();

  static const _measurementTypes = ['Fasting', 'Post-Meal', 'Random', 'HbA1c'];
  static const _mealRelations = [
    'Before Breakfast',
    'Before Meal',
    'After Meal',
    'Bedtime',
    'Random',
  ];

  String _typeMeasurement = 'Fasting';
  String _unit = 'mg/dL';
  String _mealRelation = 'Before Breakfast';

  @override
  void initState() {
    super.initState();
    _dateController.text = Datepicker.todayIso();
    _timeController.text = Datepicker.nowTimeIso();
    Future.microtask(() {
      final user = ref.read(authProvider);
      if (user?.id != null) {
        ref.read(bloodSugarProvider.notifier).getBloodSugarEntries(user!.id!);
      }
    });
  }

  @override
  void dispose() {
    _levelController.dispose();
    _noteController.dispose();
    _dateController.dispose();
    _timeController.dispose();
    super.dispose();
  }

  String? _validateLevel(String? v, String type, String unit) {
    if (type == 'HbA1c' || unit == '%') {
      return EntryValidators.doubleRange(
        v,
        min: 3.0,
        max: 20.0,
        label: 'HbA1c (%)',
      );
    }
    if (unit == 'mmol/L') {
      return EntryValidators.doubleRange(
        v,
        min: 1.1,
        max: 39.0,
        label: 'Blood Glucose (mmol/L)',
      );
    }
    return EntryValidators.doubleRange(
      v,
      min: 20.0,
      max: 700.0,
      label: 'Blood Glucose (mg/dL)',
    );
  }

  (String, Color) _statusBadge(LocalBloodSugar item) {
    if (ClinicalScoringService.isHbA1cRecord(item.typeMeasurement, item.unit)) {
      if (item.level < 7.0) return ('Target', Colors.green);
      if (item.level < 8.0) return ('Elevated', Colors.orange);
      return ('High', Colors.red);
    }
    final mgDl = ClinicalScoringService.normalizeGlucoseMgdl(
      item.level,
      item.unit,
    );
    final isFasting = ClinicalScoringService.isFastingReading(
      item.typeMeasurement,
      item.mealRelation,
    );
    if (mgDl < 54) return ('Critical Low', Colors.red[900]!);
    if (mgDl < 70) return ('Low', Colors.red);
    if (mgDl >= 300) return ('Critical High', Colors.red[900]!);
    if (isFasting) {
      if (mgDl <= 130) return ('Target', Colors.green);
      if (mgDl <= 180) return ('Elevated', Colors.orange);
      return ('High', Colors.red);
    }
    if (mgDl < 180) return ('Target', Colors.green);
    return ('High', Colors.red);
  }

  Future<void> _saveEntry() async {
    if (!_formKey.currentState!.validate()) return;
    final user = ref.read(authProvider);
    if (user?.id == null) return;

    final level = double.parse(_levelController.text.trim());
    final effectiveUnit = _typeMeasurement == 'HbA1c' ? '%' : _unit;

    final entry = LocalBloodSugar(
      userid: user!.id!,
      typeMeasurement: _typeMeasurement,
      mealRelation: _typeMeasurement == 'HbA1c' ? null : _mealRelation,
      level: level,
      unit: effectiveUnit,
      dateTakenOn: _dateController.text.trim(),
      timeTakenOn: Datepicker.normalizeTimeIso(_timeController.text),
      note: _noteController.text.trim().isEmpty ? null : _noteController.text.trim(),
    );

    await ref.read(bloodSugarProvider.notifier).addBloodSugarEntry(entry);
    if (!mounted) return;
    _levelController.clear();
    _noteController.clear();
    _dateController.text = Datepicker.todayIso();
    _timeController.text = Datepicker.nowTimeIso();
    showErrorSnackBar(
      context,
      'Blood sugar reading saved.',
      Icons.check_circle,
      Colors.green,
    );
  }

  void _showEditModal(LocalBloodSugar item) {
    final editFormKey = GlobalKey<FormState>();
    final levelCtrl = TextEditingController(text: item.level.toString());
    final noteCtrl = TextEditingController(text: item.note ?? '');
    final dateCtrl = TextEditingController(
      text: item.dateTakenOn ?? Datepicker.todayIso(),
    );
    final timeCtrl = TextEditingController(
      text: Datepicker.normalizeTimeIso(item.timeTakenOn),
    );
    String typeVal = _measurementTypes.contains(item.typeMeasurement)
        ? item.typeMeasurement!
        : (ClinicalScoringService.isHbA1cRecord(item.typeMeasurement, item.unit)
            ? 'HbA1c'
            : 'Fasting');
    String unitVal = typeVal == 'HbA1c'
        ? '%'
        : ((item.unit == 'mmol/L') ? 'mmol/L' : 'mg/dL');
    String mealVal = _mealRelations.contains(item.mealRelation)
        ? item.mealRelation!
        : 'Before Breakfast';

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
                    'Edit Blood Sugar Reading',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF2E7D32),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: typeVal,
                    decoration: entryInputDecoration('Measurement Type', Icons.category),
                    items: _measurementTypes
                        .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                        .toList(),
                    onChanged: (v) {
                      if (v == null) return;
                      setModalState(() {
                        typeVal = v;
                        unitVal = v == 'HbA1c'
                            ? '%'
                            : (unitVal == '%' ? 'mg/dL' : unitVal);
                      });
                    },
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextFormField(
                          controller: levelCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: entryInputDecoration('Level', Icons.water_drop),
                          validator: (v) => _validateLevel(v, typeVal, unitVal),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: unitVal,
                          decoration: entryInputDecoration('Unit', Icons.straighten),
                          items: (typeVal == 'HbA1c'
                                  ? const ['%']
                                  : const ['mg/dL', 'mmol/L'])
                              .map((u) => DropdownMenuItem(value: u, child: Text(u)))
                              .toList(),
                          onChanged: typeVal == 'HbA1c'
                              ? null
                              : (v) {
                                  if (v != null) setModalState(() => unitVal = v);
                                },
                        ),
                      ),
                    ],
                  ),
                  if (typeVal != 'HbA1c') ...[
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      value: mealVal,
                      decoration: entryInputDecoration('Meal Context', Icons.schedule),
                      items: _mealRelations
                          .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setModalState(() => mealVal = v);
                      },
                    ),
                  ],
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
                        typeMeasurement: typeVal,
                        unit: typeVal == 'HbA1c' ? '%' : unitVal,
                        mealRelation: typeVal == 'HbA1c' ? null : mealVal,
                        level: double.parse(levelCtrl.text.trim()),
                        dateTakenOn: dateCtrl.text.trim(),
                        timeTakenOn: Datepicker.normalizeTimeIso(timeCtrl.text),
                        note: noteCtrl.text.trim().isEmpty
                            ? null
                            : noteCtrl.text.trim(),
                      );
                      await ref
                          .read(bloodSugarProvider.notifier)
                          .updateBloodSugarEntry(updated);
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
      levelCtrl.dispose();
      noteCtrl.dispose();
      dateCtrl.dispose();
      timeCtrl.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final entries = ref.watch(bloodSugarProvider);
    final user = ref.watch(authProvider);

    return EntryPageScaffold(
      title: 'Blood Sugar & HbA1c',
      subtitle: 'Fasting 80–130 • Post-Meal <180 • HbA1c <7%',
      icon: Icons.water_drop,
      navIndex: 2,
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
                        value: _typeMeasurement,
                        decoration: entryInputDecoration(
                          'Measurement Type',
                          Icons.category,
                        ),
                        items: _measurementTypes
                            .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                            .toList(),
                        onChanged: (v) {
                          if (v == null) return;
                          setState(() {
                            _typeMeasurement = v;
                            if (v == 'HbA1c') {
                              _unit = '%';
                            } else if (_unit == '%') {
                              _unit = 'mg/dL';
                            }
                            if (v == 'Fasting') {
                              _mealRelation = 'Before Breakfast';
                            } else if (v == 'Post-Meal') {
                              _mealRelation = 'After Meal';
                            }
                          });
                        },
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: TextFormField(
                              controller: _levelController,
                              keyboardType: const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              decoration: entryInputDecoration(
                                _typeMeasurement == 'HbA1c'
                                    ? 'HbA1c (%)'
                                    : 'Glucose ($_unit)',
                                Icons.water_drop,
                              ),
                              validator: (v) =>
                                  _validateLevel(v, _typeMeasurement, _unit),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              value: _unit,
                              decoration: entryInputDecoration(
                                'Unit',
                                Icons.straighten,
                              ),
                              items: (_typeMeasurement == 'HbA1c'
                                      ? const ['%']
                                      : const ['mg/dL', 'mmol/L'])
                                  .map((u) => DropdownMenuItem(value: u, child: Text(u)))
                                  .toList(),
                              onChanged: _typeMeasurement == 'HbA1c'
                                  ? null
                                  : (v) {
                                      if (v != null) setState(() => _unit = v);
                                    },
                            ),
                          ),
                        ],
                      ),
                      if (_typeMeasurement != 'HbA1c') ...[
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          value: _mealRelation,
                          decoration: entryInputDecoration(
                            'Meal Context',
                            Icons.schedule,
                          ),
                          items: _mealRelations
                              .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setState(() => _mealRelation = v);
                          },
                        ),
                      ],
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
                        label: const Text('Save Reading'),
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
              'Recent Readings',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            if (entries.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                    'No blood sugar readings logged yet.',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            else
              ...entries.map((item) {
                final (badge, color) = _statusBadge(item);
                final unitStr = item.unit ?? 'mg/dL';
                final ctxPart = item.mealRelation != null
                    ? ' • ${item.mealRelation}'
                    : '';
                final notePart =
                    (item.note != null && item.note!.isNotEmpty)
                        ? '\nNote: ${item.note}'
                        : '';
                return CommonHistory(
                  title:
                      '${item.level.toStringAsFixed(unitStr == 'mg/dL' ? 0 : 1)} $unitStr (${item.typeMeasurement ?? 'Glucose'})',
                  subtitle:
                      '${item.dateTakenOn ?? ''} at ${Datepicker.formatDisplayTime(item.timeTakenOn)}$ctxPart$notePart',
                  badgeText: badge,
                  badgeColor: color,
                  icon: Icons.water_drop,
                  onEdit: () => _showEditModal(item),
                  onDelete: () {
                    if (item.id != null && user?.id != null) {
                      ref
                          .read(bloodSugarProvider.notifier)
                          .deleteBloodSugarEntry(item.id!, user!.id!);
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
