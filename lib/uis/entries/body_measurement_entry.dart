import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/local_body_measurement.dart';
import '../../provider/auth_provider.dart';
import '../../provider/body_measurement_provider.dart';
import '../../services/clinical_scoring_service.dart';
import '../../widgets/components.dart';
import '../../widgets/date_picker.dart';
import 'entry_common.dart';

class BodyMeasurementEntry extends ConsumerStatefulWidget {
  const BodyMeasurementEntry({super.key});

  @override
  ConsumerState<BodyMeasurementEntry> createState() =>
      _BodyMeasurementEntryState();
}

class _BodyMeasurementEntryState extends ConsumerState<BodyMeasurementEntry> {
  final _formKey = GlobalKey<FormState>();
  final _heightController = TextEditingController();
  final _weightController = TextEditingController();
  final _noteController = TextEditingController();
  final _dateController = TextEditingController();
  final _timeController = TextEditingController();
  double? _previewBmi;

  @override
  void initState() {
    super.initState();
    _dateController.text = Datepicker.todayIso();
    _timeController.text = Datepicker.nowTimeIso();
    _heightController.addListener(_recalcBmi);
    _weightController.addListener(_recalcBmi);
    Future.microtask(() {
      final user = ref.read(authProvider);
      if (user?.id != null) {
        ref
            .read(bodyMeasurementProvider.notifier)
            .getBodyMeasurements(user!.id!);
      }
    });
  }

  @override
  void dispose() {
    _heightController.dispose();
    _weightController.dispose();
    _noteController.dispose();
    _dateController.dispose();
    _timeController.dispose();
    super.dispose();
  }

  void _recalcBmi() {
    final h = double.tryParse(_heightController.text.trim());
    final w = double.tryParse(_weightController.text.trim());
    double? next;
    if (h != null && w != null && h >= 50 && h <= 250 && w >= 15 && w <= 350) {
      next = LocalBodyMeasurement.calculateBMI(h, w);
    }
    if (next != _previewBmi && mounted) {
      setState(() => _previewBmi = next);
    }
  }

  Color _bmiColor(double bmi) {
    if (bmi < 16.0) return Colors.red;
    if (bmi < 18.5) return Colors.orange;
    if (bmi < 25.0) return Colors.green;
    if (bmi < 30.0) return Colors.orange;
    return Colors.red;
  }

  Future<void> _saveEntry() async {
    if (!_formKey.currentState!.validate()) return;
    final user = ref.read(authProvider);
    if (user?.id == null) return;

    final h = double.parse(_heightController.text.trim());
    final w = double.parse(_weightController.text.trim());
    final bmi = LocalBodyMeasurement.calculateBMI(h, w);

    final entry = LocalBodyMeasurement(
      userid: user!.id!,
      heightCm: h,
      weightKg: w,
      bmi: bmi,
      measurementDate: _dateController.text.trim(),
      measurementTime: Datepicker.normalizeTimeIso(_timeController.text),
      note: _noteController.text.trim().isEmpty ? null : _noteController.text.trim(),
    );

    await ref.read(bodyMeasurementProvider.notifier).addBodyMeasurement(entry);
    if (!mounted) return;
    _heightController.clear();
    _weightController.clear();
    _noteController.clear();
    _dateController.text = Datepicker.todayIso();
    _timeController.text = Datepicker.nowTimeIso();
    setState(() => _previewBmi = null);
    showErrorSnackBar(
      context,
      'Body measurement saved (BMI ${bmi.toStringAsFixed(1)}).',
      Icons.check_circle,
      Colors.green,
    );
  }

  void _showEditModal(LocalBodyMeasurement item) {
    final formKey = GlobalKey<FormState>();
    final hCtrl = TextEditingController(text: item.heightCm.toString());
    final wCtrl = TextEditingController(text: item.weightKg.toString());
    final noteCtrl = TextEditingController(text: item.note ?? '');
    final dateCtrl = TextEditingController(text: item.measurementDate);
    final timeCtrl = TextEditingController(
      text: Datepicker.normalizeTimeIso(item.measurementTime),
    );

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (modalCtx) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(modalCtx).viewInsets.bottom + 20,
          left: 20,
          right: 20,
          top: 20,
        ),
        child: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Edit Body Measurement',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF2E7D32),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: hCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: entryInputDecoration('Height (cm)', Icons.height),
                  validator: (v) => EntryValidators.doubleRange(
                    v,
                    min: 50,
                    max: 250,
                    label: 'Height (cm)',
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: wCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: entryInputDecoration('Weight (kg)', Icons.monitor_weight),
                  validator: (v) => EntryValidators.weightKg(v, height: hCtrl.text),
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
                    if (!formKey.currentState!.validate()) return;
                    final h = double.parse(hCtrl.text.trim());
                    final w = double.parse(wCtrl.text.trim());
                    final updated = item.copyWith(
                      heightCm: h,
                      weightKg: w,
                      bmi: LocalBodyMeasurement.calculateBMI(h, w),
                      measurementDate: dateCtrl.text.trim(),
                      measurementTime: Datepicker.normalizeTimeIso(timeCtrl.text),
                      note: noteCtrl.text.trim().isEmpty
                          ? null
                          : noteCtrl.text.trim(),
                    );
                    await ref
                        .read(bodyMeasurementProvider.notifier)
                        .updateBodyMeasurement(updated);
                    if (modalCtx.mounted) Navigator.pop(modalCtx);
                  },
                  child: const Text('Save Changes'),
                ),
              ],
            ),
          ),
        ),
      ),
    ).whenComplete(() {
      hCtrl.dispose();
      wCtrl.dispose();
      noteCtrl.dispose();
      dateCtrl.dispose();
      timeCtrl.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final entries = ref.watch(bodyMeasurementProvider);
    final user = ref.watch(authProvider);

    return EntryPageScaffold(
      title: 'Body Measurements',
      subtitle: 'WHO Healthy BMI: 18.5 – 24.9 kg/m²',
      icon: Icons.monitor_weight,
      navIndex: 6,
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
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _heightController,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              decoration: entryInputDecoration(
                                'Height (cm)',
                                Icons.height,
                              ),
                              validator: (v) => EntryValidators.doubleRange(
                                v,
                                min: 50,
                                max: 250,
                                label: 'Height (cm)',
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: _weightController,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              decoration: entryInputDecoration(
                                'Weight (kg)',
                                Icons.monitor_weight,
                              ),
                              validator: (v) => EntryValidators.weightKg(v, height: _heightController.text),
                            ),
                          ),
                        ],
                      ),
                      if (_previewBmi != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: _bmiColor(_previewBmi!).withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Calculated BMI:',
                                style: TextStyle(fontWeight: FontWeight.w600),
                              ),
                              Text(
                                '${_previewBmi!.toStringAsFixed(1)} kg/m² (${ClinicalScoringService.bmiCategory(_previewBmi)})',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: _bmiColor(_previewBmi!),
                                ),
                              ),
                            ],
                          ),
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
                        label: const Text('Save Measurement'),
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
              'Measurement History',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            if (entries.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                    'No body measurements logged yet.',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            else
              ...entries.map((item) {
                final cat =
                    ClinicalScoringService.bmiCategory(item.bmi) ?? 'Recorded';
                return CommonHistory(
                  title:
                      'BMI ${item.bmi.toStringAsFixed(1)} • ${item.weightKg.toStringAsFixed(1)} kg / ${item.heightCm.toStringAsFixed(0)} cm',
                  subtitle:
                      '${item.measurementDate} at ${Datepicker.formatDisplayTime(item.measurementTime)}',
                  badgeText: cat,
                  badgeColor: _bmiColor(item.bmi),
                  icon: Icons.monitor_weight,
                  onEdit: () => _showEditModal(item),
                  onDelete: () {
                    if (item.id != null && user?.id != null) {
                      ref
                          .read(bodyMeasurementProvider.notifier)
                          .deleteBodyMeasurement(item.id!, user!.id!);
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
