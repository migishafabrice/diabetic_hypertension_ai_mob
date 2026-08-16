import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:diacare/provider/authProvider.dart';
import 'package:diacare/database/blood_pressure_dao.dart';
import 'package:diacare/database/blood_sugar_dao.dart';
import 'package:diacare/database/food_intake_dao.dart';
import 'package:diacare/database/physical_activity_dao.dart';
import 'package:diacare/database/medication_intake_dao.dart';
import 'package:diacare/database/symptom_dao.dart';
import 'package:diacare/database/body_measurement_dao.dart';
import 'package:diacare/widgets/app_bottom_nav.dart';
import 'package:diacare/widgets/components.dart';
import 'package:diacare/widgets/profile_icon.dart';

class BuildReport extends ConsumerStatefulWidget {
  const BuildReport({super.key});

  @override
  ConsumerState<BuildReport> createState() => _BuildReportState();
}

class _BuildReportState extends ConsumerState<BuildReport> {
  int _selectedIndex = 8;
  DateTimeRange? _selectedDateRange;
  bool _isLoading = true;

  final BloodPressureDao _bpDao = BloodPressureDao();
  final BloodSugarDao _sugarDao = BloodSugarDao();
  final FoodIntakeDao _foodDao = FoodIntakeDao();
  final PhysicalActivityDao _activityDao = PhysicalActivityDao();
  final MedicationIntakeDao _medIntakeDao = MedicationIntakeDao();
  final SymptomDao _symptomDao = SymptomDao();
  final BodyMeasurementDao _bmiDao = BodyMeasurementDao();

  int _bpCount = 0;
  String _bpAverage = '--';
  String _bpStatus = 'No logs';

  int _sugarCount = 0;
  String _sugarAverage = '--';
  String _sugarStatus = 'No logs';

  int _activityCount = 0;
  int _totalActivityMins = 0;
  int _totalCaloriesBurned = 0;

  int _foodCount = 0;
  int _totalCaloriesIntake = 0;

  int _medIntakeCount = 0;
  int _symptomCount = 0;
  int _bmiCount = 0;
  String _latestBmi = '--';

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedDateRange = DateTimeRange(
      start: now.subtract(const Duration(days: 30)),
      end: now,
    );
    Future.microtask(_loadReportData);
  }

  void _onTabTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
    dashboardWidget(context, index);
  }

  Future<void> _loadReportData() async {
    final user = ref.read(authProvider);
    if (user == null || user.id == null) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    if (mounted) setState(() => _isLoading = true);

    try {
      final userId = user.id!;
      final bpList = await _bpDao.getAllBloodPressureForUser(userId);
      final sugarList = await _sugarDao.getAllBloodSugarForUser(userId);
      final foodList = await _foodDao.getAllFoodForUser(userId);
      final activityList = await _activityDao.getAllActivityForUser(userId);
      final medList = await _medIntakeDao.getAllIntakeForUser(userId);
      final symptomList = await _symptomDao.getAllSymptomsForUser(userId);
      final bmiList = await _bmiDao.getMeasurementsByUserId(userId);

      final start = _selectedDateRange?.start ?? DateTime(2000);
      final end = _selectedDateRange?.end.add(const Duration(days: 1)) ?? DateTime(2100);

      bool inRange(String? dateStr) {
        if (dateStr == null || dateStr.trim().isEmpty) return false;
        final d = DateTime.tryParse(dateStr.trim());
        if (d == null) return false;
        return !d.isBefore(start) && d.isBefore(end);
      }

      // Filter BP
      final filteredBp = bpList.where((e) => inRange(e.dateTakenOn)).toList();
      int bpCount = filteredBp.length;
      String bpAvg = '--';
      String bpStat = 'No logs';
      if (filteredBp.isNotEmpty) {
        final avgSys = (filteredBp.fold<int>(0, (sum, e) => sum + e.systolic) / bpCount).round();
        final avgDia = (filteredBp.fold<int>(0, (sum, e) => sum + e.diastolic) / bpCount).round();
        bpAvg = '$avgSys/$avgDia';
        bpStat = (avgSys >= 140 || avgDia >= 90)
            ? 'High'
            : (avgSys >= 130 || avgDia >= 80)
            ? 'Elevated'
            : 'Normal';
      }

      // Filter Sugar
      final filteredSugar = sugarList.where((e) => inRange(e.dateTakenOn)).toList();
      int sugarCount = filteredSugar.length;
      String sugarAvg = '--';
      String sugarStat = 'No logs';
      if (filteredSugar.isNotEmpty) {
        final avg = (filteredSugar.fold<double>(0, (sum, e) => sum + e.level) / sugarCount).round();
        sugarAvg = '$avg mg/dL';
        sugarStat = avg < 70
            ? 'Low'
            : avg <= 140
            ? 'Normal'
            : 'Elevated';
      }

      // Filter Activity
      final filteredActivity = activityList.where((e) => inRange(e.exerciseDate)).toList();
      int actCount = filteredActivity.length;
      int actMins = filteredActivity.fold<int>(0, (sum, e) => sum + e.durationMinutes);
      int actCals = filteredActivity.fold<int>(0, (sum, e) => sum + (e.caloriesBurned ?? 0));

      // Filter Food
      final filteredFood = foodList.where((e) => inRange(e.intakeDate)).toList();
      int fCount = filteredFood.length;
      int fCals = filteredFood.fold<int>(0, (sum, e) => sum + (e.calories ?? 0));

      // Filter Meds, Symptoms, BMI
      final filteredMeds = medList.where((e) => inRange(e.intakeDate)).toList();
      final filteredSymptoms = symptomList.where((e) => inRange(e.recordedDate)).toList();
      final filteredBmi = bmiList.where((e) => inRange(e.measurementDate)).toList();
      String latestBmiVal = filteredBmi.isNotEmpty
          ? filteredBmi.first.bmi.toStringAsFixed(1)
          : (bmiList.isNotEmpty ? bmiList.first.bmi.toStringAsFixed(1) : '--');

      if (mounted) {
        setState(() {
          _bpCount = bpCount;
          _bpAverage = bpAvg;
          _bpStatus = bpStat;

          _sugarCount = sugarCount;
          _sugarAverage = sugarAvg;
          _sugarStatus = sugarStat;

          _activityCount = actCount;
          _totalActivityMins = actMins;
          _totalCaloriesBurned = actCals;

          _foodCount = fCount;
          _totalCaloriesIntake = fCals;

          _medIntakeCount = filteredMeds.length;
          _symptomCount = filteredSymptoms.length;
          _bmiCount = filteredBmi.length;
          _latestBmi = latestBmiVal;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint("Error loading report data: $e");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _selectDateRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now(),
      initialDateRange: _selectedDateRange ??
          DateTimeRange(
            start: DateTime.now().subtract(const Duration(days: 30)),
            end: DateTime.now(),
          ),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: Color(0xFF4CAF50),
              onPrimary: Colors.white,
              onSurface: Colors.black,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() {
        _selectedDateRange = picked;
      });
      _loadReportData();
    }
  }

  void _setPresetRange(int days) {
    final now = DateTime.now();
    setState(() {
      _selectedDateRange = DateTimeRange(
        start: now.subtract(Duration(days: days)),
        end: now,
      );
    });
    _loadReportData();
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider);
    final totalLogs = _bpCount + _sugarCount + _activityCount + _foodCount + _medIntakeCount + _symptomCount + _bmiCount;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      body: SingleChildScrollView(
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.only(top: 50, left: 20, right: 20, bottom: 20),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF4CAF50), Color(0xFF8BC34A)],
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                ),
                borderRadius: BorderRadius.only(
                  bottomLeft: Radius.circular(24),
                  bottomRight: Radius.circular(24),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: const [
                          Icon(Icons.assessment, color: Colors.white, size: 28),
                          SizedBox(width: 8),
                          Text(
                            'Health Reports',
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          const ProfileIcon(),
                          IconButton(
                            icon: const Icon(Icons.logout, color: Colors.white),
                            onPressed: () async {
                              await ref.read(authProvider.notifier).logout();
                              if (mounted) {
                                Navigator.pushReplacementNamed(context, '/Login');
                              }
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    "Dynamic summary for ${user?.nickname ?? 'User'}",
                    style: const TextStyle(fontSize: 14, color: Colors.white70),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Date Range Selector Card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.grey.withOpacity(0.06),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: const [
                                Icon(Icons.date_range, color: Color(0xFF2E7D32), size: 20),
                                SizedBox(width: 8),
                                Text(
                                  'Filter Date Range',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.black87,
                                  ),
                                ),
                              ],
                            ),
                            ElevatedButton.icon(
                              onPressed: _selectDateRange,
                              icon: const Icon(Icons.calendar_month, size: 16),
                              label: const Text('Custom'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF4CAF50),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                elevation: 0,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            _buildPresetChip('7 Days', 7),
                            const SizedBox(width: 8),
                            _buildPresetChip('30 Days', 30),
                            const SizedBox(width: 8),
                            _buildPresetChip('90 Days', 90),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _selectedDateRange == null
                              ? 'All time records'
                              : 'Period: ${_selectedDateRange!.start.day}/${_selectedDateRange!.start.month}/${_selectedDateRange!.start.year} - ${_selectedDateRange!.end.day}/${_selectedDateRange!.end.month}/${_selectedDateRange!.end.year}',
                          style: TextStyle(fontSize: 12, color: Colors.grey[700]),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Overview Summary Header
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Report Summary',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF2E7D32),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF4CAF50).withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '$totalLogs Total Log(s)',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF2E7D32),
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 12),

                  if (_isLoading)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(30.0),
                        child: CircularProgressIndicator(color: Color(0xFF4CAF50)),
                      ),
                    )
                  else ...[
                    // Dynamic Metrics Cards Grid
                    GridView.count(
                      crossAxisCount: 2,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      childAspectRatio: 1.25,
                      children: [
                        _buildDynamicReportCard(
                          title: 'Blood Pressure',
                          icon: Icons.favorite,
                          color: Colors.red,
                          count: '$_bpCount logs',
                          metricAvg: _bpAverage,
                          status: _bpStatus,
                        ),
                        _buildDynamicReportCard(
                          title: 'Blood Sugar',
                          icon: Icons.water_drop,
                          color: Colors.orange,
                          count: '$_sugarCount logs',
                          metricAvg: _sugarAverage,
                          status: _sugarStatus,
                        ),
                        _buildDynamicReportCard(
                          title: 'Physical Activity',
                          icon: Icons.directions_run,
                          color: Colors.blue,
                          count: '$_activityCount logs',
                          metricAvg: '$_totalActivityMins min',
                          status: '$_totalCaloriesBurned kcal',
                        ),
                        _buildDynamicReportCard(
                          title: 'Food Intake',
                          icon: Icons.restaurant,
                          color: Colors.green,
                          count: '$_foodCount logs',
                          metricAvg: '$_totalCaloriesIntake kcal',
                          status: 'Logged Meals',
                        ),
                        _buildDynamicReportCard(
                          title: 'Medications',
                          icon: Icons.medical_services,
                          color: Colors.purple,
                          count: '$_medIntakeCount doses',
                          metricAvg: 'Taken',
                          status: 'Prescriptions',
                        ),
                        _buildDynamicReportCard(
                          title: 'Body & Symptoms',
                          icon: Icons.monitor_weight,
                          color: Colors.teal,
                          count: '$_bmiCount measurements',
                          metricAvg: 'BMI: $_latestBmi',
                          status: '$_symptomCount symptom(s)',
                        ),
                      ],
                    ),

                    const SizedBox(height: 20),

                    // Detailed Vitals & Insights Summary Container
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.grey.withOpacity(0.06),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: const [
                              Icon(Icons.insights, color: Color(0xFF2E7D32), size: 20),
                              SizedBox(width: 8),
                              Text(
                                'Health Status & Clinical Summary',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.black87,
                                ),
                              ),
                            ],
                          ),
                          const Divider(height: 20),
                          _buildDetailRow(
                            'Blood Pressure Status',
                            _bpCount > 0 ? 'Avg $_bpAverage mmHg ($_bpStatus)' : 'No readings in period',
                            _bpStatus == 'Normal' ? Colors.green : (_bpStatus == 'High' ? Colors.red : Colors.grey),
                          ),
                          const SizedBox(height: 10),
                          _buildDetailRow(
                            'Glucose Control',
                            _sugarCount > 0 ? 'Avg $_sugarAverage ($_sugarStatus)' : 'No readings in period',
                            _sugarStatus == 'Normal' ? Colors.green : (_sugarStatus == 'Elevated' ? Colors.orange : Colors.grey),
                          ),
                          const SizedBox(height: 10),
                          _buildDetailRow(
                            'Exercise Compliance',
                            _totalActivityMins >= 150 ? 'On Target ($_totalActivityMins mins)' : '$_totalActivityMins mins logged',
                            _totalActivityMins >= 150 ? Colors.green : Colors.orange,
                          ),
                          const SizedBox(height: 10),
                          _buildDetailRow(
                            'Medication Adherence',
                            '$_medIntakeCount dose(s) recorded in range',
                            _medIntakeCount > 0 ? Colors.green : Colors.grey,
                          ),
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE8F5E9),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: const [
                                Icon(Icons.lightbulb_outline, color: Color(0xFF1B5E20), size: 20),
                                SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    "Tap 'AI Recommendations' on Dashboard for real-time intelligent analysis based on these logs.",
                                    style: TextStyle(fontSize: 12, color: Color(0xFF1B5E20)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: AppBottomNavigationBar(
        selectedIndex: _selectedIndex,
        onTap: _onTabTapped,
      ),
    );
  }

  Widget _buildPresetChip(String label, int days) {
    final isSelected = _selectedDateRange != null &&
        DateTime.now().difference(_selectedDateRange!.start).inDays >= days - 1 &&
        DateTime.now().difference(_selectedDateRange!.start).inDays <= days + 1;

    return ChoiceChip(
      label: Text(label, style: TextStyle(fontSize: 12, color: isSelected ? Colors.white : Colors.black87)),
      selected: isSelected,
      selectedColor: const Color(0xFF4CAF50),
      backgroundColor: Colors.grey[200],
      onSelected: (_) => _setPresetRange(days),
    );
  }

  Widget _buildDynamicReportCard({
    required String title,
    required IconData icon,
    required Color color,
    required String count,
    required String metricAvg,
    required String status,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.06),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 20, color: color),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.grey[100],
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  count,
                  style: const TextStyle(fontSize: 10, color: Colors.black54, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                metricAvg,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                status,
                style: const TextStyle(fontSize: 11, color: Colors.grey),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
          Text(
            title,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, Color statusColor) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontSize: 13, color: Colors.black87, fontWeight: FontWeight.w500),
          ),
        ),
        Text(
          value,
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: statusColor),
        ),
      ],
    );
  }
}
