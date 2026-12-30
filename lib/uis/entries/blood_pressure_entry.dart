import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/local_blood_pressure.dart';
import '../../provider/auth_provider.dart';
import '../../provider/blood_pressure_provider.dart';
import '../../widgets/components.dart';
import '../../widgets/date_picker.dart';
import 'entry_common.dart';

class BloodPressureEntry extends ConsumerStatefulWidget {
  const BloodPressureEntry({super.key});

  @override
  ConsumerState<BloodPressureEntry> createState() => _BloodPressureEntryState();
}

class _BloodPressureEntryState extends ConsumerState<BloodPressureEntry> {
  final _formKey = GlobalKey<FormState>();
  final _systolicController = TextEditingController();
  final _diastolicController = TextEditingController();
  final _pulseController = TextEditingController();
  final _noteController = TextEditingController();
  final _dateController = TextEditingController();
  final _timeController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _dateController.text = Datepicker.todayIso();
    _timeController.text = Datepicker.nowTimeIso();
    Future.microtask(() {
      final user = ref.read(authProvider);
      if (user?.id != null) {
        ref.read(bloodPressureProvider.notifier).getBloodPressureEntries(user!.id!);
      }
    });
  }

  @override
  void dispose() {
    _systolicController.dispose();
    _diastolicController.dispose();
    _pulseController.dispose();
    _noteController.dispose();
    _dateController.dispose();
    _timeController.dispose();
    super.dispose();
  }

  (String, Color) _bpClassification(int sys, int dia) {
    if (sys < 90 || dia < 60) return ('Low', Colors.red);
    if (sys >= 180 || dia >= 120) return ('Crisis', Colors.red[900]!);
    if (sys >= 140 || dia >= 90) return ('High', Colors.red);
    if (sys >= 130 || dia >= 80) return ('Elevated', Colors.orange);
    return ('Normal', Colors.green);
  }

  Future<void> _saveEntry() async {
    if (!_formKey.currentState!.validate()) return;
    final user = ref.read(authProvider);
    if (user?.id == null) return;

    final sys = int.parse(_systolicController.text.trim());
    final dia = int.parse(_diastolicController.text.trim());
    if (dia >= sys) {
      showErrorSnackBar(
        context,
        'Diastolic blood pressure must be lower than systolic.',
        Icons.error,
        Colors.red,
      );
      return;
    }

    final pulseText = _pulseController.text.trim();
    final pulse = pulseText.isEmpty ? null : int.tryParse(pulseText);

    final entry = LocalBloodPressure(
      userid: user!.id!,
      systolic: sys,
      diastolic: dia,
      pulse: pulse,
      dateTakenOn: _dateController.text.trim(),
      timeTakenOn: Datepicker.normalizeTimeIso(_timeController.text),
      note: _noteController.text.trim().isEmpty ? null : _noteController.text.trim(),
    );

    await ref.read(bloodPressureProvider.notifier).addBloodPressureEntry(entry);
    if (!mounted) return;
    _systolicController.clear();
    _diastolicController.clear();
    _pulseController.clear();
    _noteController.clear();
    _dateController.text = Datepicker.todayIso();
    _timeController.text = Datepicker.nowTimeIso();
    showErrorSnackBar(
      context,
      'Blood pressure reading saved.',
      Icons.check_circle,
      Colors.green,
    );
  }

  void _showEditModal(LocalBloodPressure item) {
    final editFormKey = GlobalKey<FormState>();
    final sysCtrl = TextEditingController(text: item.systolic.toString());
    final diaCtrl = TextEditingController(text: item.diastolic.toString());
    final pulseCtrl = TextEditingController(text: item.pulse?.toString() ?? '');
    final noteCtrl = TextEditingController(text: item.note ?? '');
    final dateCtrl = TextEditingController(
      text: item.dateTakenOn ?? Datepicker.todayIso(),
    );
    final timeCtrl = TextEditingController(
      text: Datepicker.normalizeTimeIso(item.timeTakenOn),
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
            key: editFormKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Edit Blood Pressure',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF2E7D32),
                  ),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: sysCtrl,
                  keyboardType: TextInputType.number,
                  decoration: entryInputDecoration('Systolic (mmHg)', Icons.arrow_upward),
                  validator: (v) => EntryValidators.intRange(
                    v,
                    min: 50,
                    max: 300,
                    label: 'Systolic',
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: diaCtrl,
                  keyboardType: TextInputType.number,
                  decoration: entryInputDecoration('Diastolic (mmHg)', Icons.arrow_downward),
                  validator: (v) => EntryValidators.intRange(
                    v,
                    min: 30,
                    max: 200,
                    label: 'Diastolic',
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: pulseCtrl,
                  keyboardType: TextInputType.number,
                  decoration: entryInputDecoration('Heart Rate / Pulse (bpm, optional)', Icons.favorite_border),
                  validator: (v) => EntryValidators.intRange(
                    v,
                    min: 25,
                    max: 250,
                    label: 'Pulse',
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
                    final sys = int.parse(sysCtrl.text.trim());
                    final dia = int.parse(diaCtrl.text.trim());
                    if (dia >= sys) {
                      showErrorSnackBar(
                        modalCtx,
                        'Diastolic must be lower than systolic.',
                        Icons.error,
                        Colors.red,
                      );
                      return;
                    }
                    final updated = item.copyWith(
                      systolic: sys,
                      diastolic: dia,
                      pulse: pulseCtrl.text.trim().isEmpty
                          ? null
                          : int.tryParse(pulseCtrl.text.trim()),
                      dateTakenOn: dateCtrl.text.trim(),
                      timeTakenOn: Datepicker.normalizeTimeIso(timeCtrl.text),
                      note: noteCtrl.text.trim().isEmpty
                          ? null
                          : noteCtrl.text.trim(),
                    );
                    await ref
                        .read(bloodPressureProvider.notifier)
                        .updateBloodPressureEntry(updated);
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
      sysCtrl.dispose();
      diaCtrl.dispose();
      pulseCtrl.dispose();
      noteCtrl.dispose();
      dateCtrl.dispose();
      timeCtrl.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final entries = ref.watch(bloodPressureProvider);
    final user = ref.watch(authProvider);

    return EntryPageScaffold(
      title: 'Blood Pressure',
      subtitle: 'Target: < 130/80 mmHg (ADA/ACC)',
      icon: Icons.monitor_heart,
      navIndex: 1,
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
                              controller: _systolicController,
                              keyboardType: TextInputType.number,
                              decoration: entryInputDecoration(
                                'Systolic (mmHg)',
                                Icons.arrow_upward,
                              ),
                              validator: (v) => EntryValidators.intRange(
                                v,
                                min: 50,
                                max: 300,
                                label: 'Systolic',
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: _diastolicController,
                              keyboardType: TextInputType.number,
                              decoration: entryInputDecoration(
                                'Diastolic (mmHg)',
                                Icons.arrow_downward,
                              ),
                              validator: (v) => EntryValidators.intRange(
                                v,
                                min: 30,
                                max: 200,
                                label: 'Diastolic',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _pulseController,
                        keyboardType: TextInputType.number,
                        decoration: entryInputDecoration(
                          'Heart Rate / Pulse (bpm, optional)',
                          Icons.favorite_border,
                        ),
                        validator: (v) => EntryValidators.intRange(
                          v,
                          min: 25,
                          max: 250,
                          label: 'Pulse',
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
                    'No blood pressure readings logged yet.',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            else
              ...entries.map((item) {
                final (label, color) =
                    _bpClassification(item.systolic, item.diastolic);
                final pulsePart =
                    item.pulse != null ? ' • Pulse ${item.pulse} bpm' : '';
                final notePart =
                    (item.note != null && item.note!.isNotEmpty)
                        ? '\nNote: ${item.note}'
                        : '';
                return CommonHistory(
                  title: '${item.systolic}/${item.diastolic} mmHg',
                  subtitle:
                      '${item.dateTakenOn ?? ''} at ${Datepicker.formatDisplayTime(item.timeTakenOn)}$pulsePart$notePart',
                  badgeText: label,
                  badgeColor: color,
                  icon: Icons.monitor_heart,
                  onEdit: () => _showEditModal(item),
                  onDelete: () {
                    if (item.id != null && user?.id != null) {
                      ref
                          .read(bloodPressureProvider.notifier)
                          .deleteBloodPressureEntry(item.id!, user!.id!);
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
