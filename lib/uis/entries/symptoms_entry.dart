import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/local_symptom.dart';
import '../../provider/auth_provider.dart';
import '../../provider/symptom_provider.dart';
import '../../widgets/components.dart';
import '../../widgets/date_picker.dart';
import 'entry_common.dart';

class SymptomsEntry extends ConsumerStatefulWidget {
  const SymptomsEntry({super.key});

  @override
  ConsumerState<SymptomsEntry> createState() => _SymptomsEntryState();
}

class _SymptomsEntryState extends ConsumerState<SymptomsEntry> {
  final _formKey = GlobalKey<FormState>();
  final _symptomController = TextEditingController();
  final _noteController = TextEditingController();
  final _dateController = TextEditingController();
  final _timeController = TextEditingController();
  int _severity = 2;

  static const _commonSymptoms = [
    'Fatigue',
    'Excessive Thirst',
    'Frequent Urination',
    'Blurred Vision',
    'Dizziness',
    'Numbness / Tingling',
    'Headache',
    'Sweating / Shakiness',
  ];

  @override
  void initState() {
    super.initState();
    _dateController.text = Datepicker.todayIso();
    _timeController.text = Datepicker.nowTimeIso();
    Future.microtask(() {
      final user = ref.read(authProvider);
      if (user?.id != null) {
        ref.read(symptomProvider.notifier).getSymptomEntries(user!.id!);
      }
    });
  }

  @override
  void dispose() {
    _symptomController.dispose();
    _noteController.dispose();
    _dateController.dispose();
    _timeController.dispose();
    super.dispose();
  }

  (String, Color) _severityMeta(int sev) {
    switch (sev.clamp(1, 5)) {
      case 1:
        return ('1/5 Mild', Colors.green);
      case 2:
        return ('2/5 Light', Colors.lightGreen[700]!);
      case 3:
        return ('3/5 Moderate', Colors.orange);
      case 4:
        return ('4/5 High', Colors.deepOrange);
      default:
        return ('5/5 Severe', Colors.red);
    }
  }

  Future<void> _saveEntry() async {
    if (!_formKey.currentState!.validate()) return;
    final user = ref.read(authProvider);
    if (user?.id == null) return;

    final entry = LocalSymptom(
      userid: user!.id!,
      symptomName: _symptomController.text.trim(),
      severity: _severity,
      recordedDate: _dateController.text.trim(),
      recordedTime: Datepicker.normalizeTimeIso(_timeController.text),
      note: _noteController.text.trim().isEmpty ? null : _noteController.text.trim(),
    );

    await ref.read(symptomProvider.notifier).addSymptomEntry(entry);
    if (!mounted) return;
    _symptomController.clear();
    _noteController.clear();
    _dateController.text = Datepicker.todayIso();
    _timeController.text = Datepicker.nowTimeIso();
    setState(() => _severity = 2);
    showErrorSnackBar(
      context,
      'Symptom recorded.',
      Icons.check_circle,
      Colors.green,
    );
  }

  void _showEditModal(LocalSymptom item) {
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController(text: item.symptomName);
    final noteCtrl = TextEditingController(text: item.note ?? '');
    final dateCtrl = TextEditingController(
      text: item.recordedDate ?? Datepicker.todayIso(),
    );
    final timeCtrl = TextEditingController(
      text: Datepicker.normalizeTimeIso(item.recordedTime),
    );
    int sevVal = (item.severity ?? 2).clamp(1, 5);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (modalCtx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final (label, color) = _severityMeta(sevVal);
          return Padding(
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
                      'Edit Symptom',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF2E7D32),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: nameCtrl,
                      decoration: entryInputDecoration('Symptom', Icons.healing),
                      validator: (v) =>
                          EntryValidators.requiredText(v, 'symptom name'),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Severity', style: TextStyle(fontWeight: FontWeight.w600)),
                        Text(label, style: TextStyle(fontWeight: FontWeight.bold, color: color)),
                      ],
                    ),
                    Slider(
                      value: sevVal.toDouble(),
                      min: 1,
                      max: 5,
                      divisions: 4,
                      activeColor: color,
                      onChanged: (v) => setModalState(() => sevVal = v.round()),
                    ),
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
                        final updated = item.copyWith(
                          symptomName: nameCtrl.text.trim(),
                          severity: sevVal,
                          recordedDate: dateCtrl.text.trim(),
                          recordedTime: Datepicker.normalizeTimeIso(timeCtrl.text),
                          note: noteCtrl.text.trim().isEmpty
                              ? null
                              : noteCtrl.text.trim(),
                        );
                        await ref
                            .read(symptomProvider.notifier)
                            .updateSymptomEntry(updated);
                        if (modalCtx.mounted) Navigator.pop(modalCtx);
                      },
                      child: const Text('Save Changes'),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ).whenComplete(() {
      nameCtrl.dispose();
      noteCtrl.dispose();
      dateCtrl.dispose();
      timeCtrl.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final entries = ref.watch(symptomProvider);
    final user = ref.watch(authProvider);
    final (sevLabel, sevColor) = _severityMeta(_severity);

    return EntryPageScaffold(
      title: 'Symptoms Log',
      subtitle: 'Track symptoms & severity (1 Mild – 5 Severe)',
      icon: Icons.healing,
      navIndex: 7,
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
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: _commonSymptoms
                            .map(
                              (s) => ActionChip(
                                label: Text(s, style: const TextStyle(fontSize: 11)),
                                onPressed: () {
                                  _symptomController.text = s;
                                },
                              ),
                            )
                            .toList(),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _symptomController,
                        decoration: entryInputDecoration(
                          'Symptom Name',
                          Icons.healing,
                        ),
                        validator: (v) =>
                            EntryValidators.requiredText(v, 'symptom name'),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Severity',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            sevLabel,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: sevColor,
                            ),
                          ),
                        ],
                      ),
                      Slider(
                        value: _severity.toDouble(),
                        min: 1,
                        max: 5,
                        divisions: 4,
                        activeColor: sevColor,
                        onChanged: (v) => setState(() => _severity = v.round()),
                      ),
                      if (_severity >= 5)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 8),
                          child: Text(
                            'Severe symptom (5/5): If you feel acutely unwell, please contact your clinician or seek medical attention.',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.red,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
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
                        label: const Text('Save Symptom'),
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
              'Recent Symptoms',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            if (entries.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                    'No symptoms logged.',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            else
              ...entries.map((item) {
                final (label, color) = _severityMeta(item.severity ?? 2);
                final notePart = (item.note != null && item.note!.isNotEmpty)
                    ? '\nNote: ${item.note}'
                    : '';
                return CommonHistory(
                  title: item.symptomName,
                  subtitle:
                      '${item.recordedDate ?? ''} at ${Datepicker.formatDisplayTime(item.recordedTime)}$notePart',
                  badgeText: label,
                  badgeColor: color,
                  icon: Icons.healing,
                  onEdit: () => _showEditModal(item),
                  onDelete: () {
                    if (item.id != null && user?.id != null) {
                      ref
                          .read(symptomProvider.notifier)
                          .deleteSymptomEntry(item.id!, user!.id!);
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
