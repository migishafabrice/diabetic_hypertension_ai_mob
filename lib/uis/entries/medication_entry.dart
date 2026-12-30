import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/local_medication.dart';
import '../../models/local_medication_intake.dart';
import '../../provider/auth_provider.dart';
import '../../provider/medication_intake_provider.dart';
import '../../provider/medication_provider.dart';
import '../../widgets/components.dart';
import '../../widgets/date_picker.dart';
import 'entry_common.dart';

class MedicationEntry extends ConsumerStatefulWidget {
  const MedicationEntry({super.key});

  @override
  ConsumerState<MedicationEntry> createState() => _MedicationEntryState();
}

class _MedicationEntryState extends ConsumerState<MedicationEntry>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  // Prescription form
  final _rxFormKey = GlobalKey<FormState>();
  final _medNameCtrl = TextEditingController();
  final _dosageCtrl = TextEditingController();
  final _freqCtrl = TextEditingController(text: '1');
  final _rxNoteCtrl = TextEditingController();
  String _medType = 'Oral Tablet';

  // Dose intake form
  final _intakeFormKey = GlobalKey<FormState>();
  final _dosageTakenCtrl = TextEditingController();
  final _intakeNoteCtrl = TextEditingController();
  final _intakeDateCtrl = TextEditingController();
  final _intakeTimeCtrl = TextEditingController();
  int? _selectedMedId;
  String _session = 'Morning';

  static const _medTypes = ['Oral Tablet', 'Insulin', 'Injectable', 'Other'];
  static const _sessions = ['Morning', 'Afternoon', 'Evening', 'Bedtime'];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _intakeDateCtrl.text = Datepicker.todayIso();
    _intakeTimeCtrl.text = Datepicker.nowTimeIso();
    Future.microtask(() {
      final user = ref.read(authProvider);
      if (user?.id != null) {
        ref.read(medicationProvider.notifier).getMedicationEntries(user!.id!);
        ref
            .read(medicationIntakeProvider.notifier)
            .getMedicationIntakeEntries(user.id!);
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _medNameCtrl.dispose();
    _dosageCtrl.dispose();
    _freqCtrl.dispose();
    _rxNoteCtrl.dispose();
    _dosageTakenCtrl.dispose();
    _intakeNoteCtrl.dispose();
    _intakeDateCtrl.dispose();
    _intakeTimeCtrl.dispose();
    super.dispose();
  }

  Future<void> _savePrescription() async {
    if (!_rxFormKey.currentState!.validate()) return;
    final user = ref.read(authProvider);
    if (user?.id == null) return;

    final med = LocalMedication(
      userid: user!.id!,
      medicationName: _medNameCtrl.text.trim(),
      medicationType: _medType,
      dosage: _dosageCtrl.text.trim(),
      frequency: int.parse(_freqCtrl.text.trim()),
      note: _rxNoteCtrl.text.trim().isEmpty ? null : _rxNoteCtrl.text.trim(),
      active: true,
    );
    await ref.read(medicationProvider.notifier).addMedicationEntry(med);
    if (!mounted) return;
    _medNameCtrl.clear();
    _dosageCtrl.clear();
    _freqCtrl.text = '1';
    _rxNoteCtrl.clear();
    showErrorSnackBar(
      context,
      'Prescription added.',
      Icons.check_circle,
      Colors.green,
    );
  }

  Future<void> _saveIntake(List<LocalMedication> activeMeds) async {
    if (!_intakeFormKey.currentState!.validate()) return;
    final user = ref.read(authProvider);
    if (user?.id == null) return;

    final medId = _selectedMedId ??
        (activeMeds.isNotEmpty ? activeMeds.first.id : null);
    if (medId == null) {
      showErrorSnackBar(
        context,
        'Please add a prescription first before logging a dose.',
        Icons.warning_amber_rounded,
        Colors.orange,
      );
      return;
    }

    final intake = LocalMedicationIntake(
      userid: user!.id!,
      medicationId: medId,
      dosageTaken: _dosageTakenCtrl.text.trim(),
      session: _session,
      intakeDate: _intakeDateCtrl.text.trim(),
      intakeTime: Datepicker.normalizeTimeIso(_intakeTimeCtrl.text),
      note: _intakeNoteCtrl.text.trim().isEmpty
          ? null
          : _intakeNoteCtrl.text.trim(),
    );

    await ref
        .read(medicationIntakeProvider.notifier)
        .addMedicationIntakeEntry(intake);
    if (!mounted) return;
    _dosageTakenCtrl.clear();
    _intakeNoteCtrl.clear();
    _intakeDateCtrl.text = Datepicker.todayIso();
    _intakeTimeCtrl.text = Datepicker.nowTimeIso();
    showErrorSnackBar(
      context,
      'Medication dose logged.',
      Icons.check_circle,
      Colors.green,
    );
  }

  void _showEditPrescriptionModal(LocalMedication item) {
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController(text: item.medicationName);
    final doseCtrl = TextEditingController(text: item.dosage);
    final freqCtrl = TextEditingController(text: item.frequency.toString());
    final noteCtrl = TextEditingController(text: item.note ?? '');
    String typeVal =
        _medTypes.contains(item.medicationType) ? item.medicationType : 'Other';
    bool activeVal = item.active;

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
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Edit Prescription',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF2E7D32),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: nameCtrl,
                    decoration: entryInputDecoration('Medication Name', Icons.medication),
                    validator: (v) => EntryValidators.requiredText(v, 'medication name'),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: typeVal,
                    decoration: entryInputDecoration('Type', Icons.category),
                    items: _medTypes
                        .map((t) => DropdownMenuItem(value: t, child: Text(t)))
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
                          controller: doseCtrl,
                          decoration: entryInputDecoration('Dosage (e.g. 500mg)', Icons.scale),
                          validator: (v) => EntryValidators.requiredText(v, 'dosage'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: freqCtrl,
                          keyboardType: TextInputType.number,
                          decoration: entryInputDecoration('Times / day', Icons.repeat),
                          validator: (v) => EntryValidators.intRange(
                            v,
                            min: 1,
                            max: 12,
                            label: 'Frequency',
                          ),
                        ),
                      ),
                    ],
                  ),
                  SwitchListTile(
                    title: const Text('Active Prescription'),
                    value: activeVal,
                    activeColor: const Color(0xFF2E7D32),
                    onChanged: (v) => setModalState(() => activeVal = v),
                  ),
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
                        medicationName: nameCtrl.text.trim(),
                        medicationType: typeVal,
                        dosage: doseCtrl.text.trim(),
                        frequency: int.parse(freqCtrl.text.trim()),
                        active: activeVal,
                        note: noteCtrl.text.trim().isEmpty
                            ? null
                            : noteCtrl.text.trim(),
                      );
                      await ref
                          .read(medicationProvider.notifier)
                          .updateMedicationEntry(updated);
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
      nameCtrl.dispose();
      doseCtrl.dispose();
      freqCtrl.dispose();
      noteCtrl.dispose();
    });
  }

  void _showEditIntakeModal(LocalMedicationIntake item) {
    final formKey = GlobalKey<FormState>();
    final doseCtrl = TextEditingController(text: item.dosageTaken);
    final noteCtrl = TextEditingController(text: item.note ?? '');
    final dateCtrl = TextEditingController(text: item.intakeDate);
    final timeCtrl = TextEditingController(
      text: Datepicker.normalizeTimeIso(item.intakeTime),
    );
    String sessVal = _sessions.contains(item.session) ? item.session : 'Morning';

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
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Edit Dose Log',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF2E7D32),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: doseCtrl,
                    decoration: entryInputDecoration('Dosage Taken', Icons.medication_liquid),
                    validator: (v) => EntryValidators.requiredText(v, 'dosage taken'),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: sessVal,
                    decoration: entryInputDecoration('Session', Icons.schedule),
                    items: _sessions
                        .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setModalState(() => sessVal = v);
                    },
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
                      final updated = item.copyWith(
                        dosageTaken: doseCtrl.text.trim(),
                        session: sessVal,
                        intakeDate: dateCtrl.text.trim(),
                        intakeTime: Datepicker.normalizeTimeIso(timeCtrl.text),
                        note: noteCtrl.text.trim().isEmpty
                            ? null
                            : noteCtrl.text.trim(),
                      );
                      await ref
                          .read(medicationIntakeProvider.notifier)
                          .updateMedicationIntakeEntry(updated);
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
      doseCtrl.dispose();
      noteCtrl.dispose();
      dateCtrl.dispose();
      timeCtrl.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final meds = ref.watch(medicationProvider);
    final intakes = ref.watch(medicationIntakeProvider);
    final user = ref.watch(authProvider);
    final activeMeds = meds.where((m) => m.active).toList();
    final medNameById = <int, String>{
      for (final m in meds)
        if (m.id != null) m.id!: '${m.medicationName} (${m.dosage})',
    };

    if (_selectedMedId != null &&
        !activeMeds.any((m) => m.id == _selectedMedId)) {
      _selectedMedId = activeMeds.isNotEmpty ? activeMeds.first.id : null;
    }

    return EntryPageScaffold(
      title: 'Medications',
      subtitle: 'Manage prescriptions and log daily doses',
      icon: Icons.medical_services,
      navIndex: 5,
      bottom: TabBar(
        controller: _tabController,
        indicatorColor: Colors.white,
        labelColor: Colors.white,
        unselectedLabelColor: Colors.white70,
        tabs: const [
          Tab(text: 'Log Dose'),
          Tab(text: 'Prescriptions'),
        ],
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          // Tab 1: Log Dose
          SingleChildScrollView(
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
                    child: activeMeds.isEmpty
                        ? Column(
                            children: [
                              const Text(
                                'No active prescriptions yet. Add a prescription in the Prescriptions tab to track adherence.',
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 10),
                              ElevatedButton(
                                onPressed: () => _tabController.animateTo(1),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF2E7D32),
                                  foregroundColor: Colors.white,
                                ),
                                child: const Text('Add Prescription'),
                              ),
                            ],
                          )
                        : Form(
                            key: _intakeFormKey,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                DropdownButtonFormField<int>(
                                  value: _selectedMedId ?? activeMeds.first.id,
                                  decoration: entryInputDecoration(
                                    'Prescription',
                                    Icons.medication,
                                  ),
                                  items: activeMeds
                                      .where((m) => m.id != null)
                                      .map(
                                        (m) => DropdownMenuItem(
                                          value: m.id!,
                                          child: Text(
                                            '${m.medicationName} (${m.dosage})',
                                          ),
                                        ),
                                      )
                                      .toList(),
                                  onChanged: (v) {
                                    setState(() {
                                      _selectedMedId = v;
                                      final chosen = activeMeds
                                          .where((m) => m.id == v)
                                          .firstOrNull;
                                      if (chosen != null &&
                                          _dosageTakenCtrl.text.isEmpty) {
                                        _dosageTakenCtrl.text = chosen.dosage;
                                      }
                                    });
                                  },
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextFormField(
                                        controller: _dosageTakenCtrl,
                                        decoration: entryInputDecoration(
                                          'Dosage Taken',
                                          Icons.medication_liquid,
                                        ),
                                        validator: (v) =>
                                            EntryValidators.requiredText(
                                          v,
                                          'dosage taken',
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: DropdownButtonFormField<String>(
                                        value: _session,
                                        decoration: entryInputDecoration(
                                          'Session',
                                          Icons.schedule,
                                        ),
                                        items: _sessions
                                            .map((s) => DropdownMenuItem(
                                                value: s, child: Text(s)))
                                            .toList(),
                                        onChanged: (v) {
                                          if (v != null) {
                                            setState(() => _session = v);
                                          }
                                        },
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Datepicker(
                                  dateController: _intakeDateCtrl,
                                  timeController: _intakeTimeCtrl,
                                ),
                                const SizedBox(height: 12),
                                TextFormField(
                                  controller: _intakeNoteCtrl,
                                  decoration: entryInputDecoration(
                                    'Note (optional)',
                                    Icons.notes,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                ElevatedButton.icon(
                                  onPressed: () => _saveIntake(activeMeds),
                                  icon: const Icon(Icons.check),
                                  label: const Text('Log Dose'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF2E7D32),
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 14,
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
                  'Recent Doses Taken',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                if (intakes.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Text(
                        'No doses logged yet.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                else
                  ...intakes.map(
                    (item) => CommonHistory(
                      title:
                          medNameById[item.medicationId] ?? 'Medication Dose',
                      subtitle:
                          '${item.dosageTaken} • ${item.intakeDate} at ${Datepicker.formatDisplayTime(item.intakeTime)}',
                      badgeText: item.session,
                      badgeColor: Colors.purple,
                      icon: Icons.medication_liquid,
                      onEdit: () => _showEditIntakeModal(item),
                      onDelete: () {
                        if (item.id != null && user?.id != null) {
                          ref
                              .read(medicationIntakeProvider.notifier)
                              .deleteMedicationIntakeEntry(item.id!, user!.id!);
                        }
                      },
                    ),
                  ),
              ],
            ),
          ),

          // Tab 2: Prescriptions
          SingleChildScrollView(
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
                      key: _rxFormKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextFormField(
                            controller: _medNameCtrl,
                            decoration: entryInputDecoration(
                              'Medication Name (e.g. Metformin)',
                              Icons.medication,
                            ),
                            validator: (v) => EntryValidators.requiredText(
                              v,
                              'medication name',
                            ),
                          ),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<String>(
                            value: _medType,
                            decoration: entryInputDecoration(
                              'Medication Type',
                              Icons.category,
                            ),
                            items: _medTypes
                                .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                                .toList(),
                            onChanged: (v) {
                              if (v != null) setState(() => _medType = v);
                            },
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: TextFormField(
                                  controller: _dosageCtrl,
                                  decoration: entryInputDecoration(
                                    'Dosage (e.g. 500mg)',
                                    Icons.scale,
                                  ),
                                  validator: (v) =>
                                      EntryValidators.requiredText(v, 'dosage'),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: TextFormField(
                                  controller: _freqCtrl,
                                  keyboardType: TextInputType.number,
                                  decoration: entryInputDecoration(
                                    'Times / day',
                                    Icons.repeat,
                                  ),
                                  validator: (v) => EntryValidators.intRange(
                                    v,
                                    min: 1,
                                    max: 12,
                                    label: 'Daily frequency',
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _rxNoteCtrl,
                            decoration: entryInputDecoration(
                              'Note (optional)',
                              Icons.notes,
                            ),
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton.icon(
                            onPressed: _savePrescription,
                            icon: const Icon(Icons.add),
                            label: const Text('Add Prescription'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF2E7D32),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Your Prescriptions',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                if (meds.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Text(
                        'No prescriptions recorded (lifestyle-managed).',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                else
                  ...meds.map(
                    (item) => CommonHistory(
                      title: '${item.medicationName} • ${item.dosage}',
                      subtitle:
                          '${item.medicationType} • ${item.frequency}x/day',
                      badgeText: item.active ? 'Active' : 'Paused',
                      badgeColor: item.active ? Colors.green : Colors.grey,
                      icon: Icons.medical_services,
                      onEdit: () => _showEditPrescriptionModal(item),
                      onDelete: () {
                        if (item.id != null && user?.id != null) {
                          ref
                              .read(medicationProvider.notifier)
                              .deleteMedicationEntry(item.id!, user!.id!);
                        }
                      },
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
