import 'package:diacare/provider/auth_provider.dart';
import 'package:diacare/services/clinical_scoring_service.dart';
import 'package:diacare/widgets/app_bottom_nav.dart';
import 'package:diacare/widgets/components.dart';
import 'package:diacare/widgets/profile_icon.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class BuildReport extends ConsumerStatefulWidget {
  const BuildReport({super.key});

  @override
  ConsumerState<BuildReport> createState() => _BuildReportState();
}

class _BuildReportState extends ConsumerState<BuildReport> {
  int _selectedIndex = 8;
  late DateTimeRange _selectedDateRange;
  bool _isLoading = true;
  ClinicalSummary? _summary;

  DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  @override
  void initState() {
    super.initState();
    final today = _dateOnly(DateTime.now());
    _selectedDateRange = DateTimeRange(
      start: today.subtract(const Duration(days: 29)),
      end: today,
    );
    Future.microtask(_loadReportData);
  }

  void _onTabTapped(int index) {
    setState(() => _selectedIndex = index);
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
      final summary = await ClinicalScoringService.buildLocalSummary(
        user,
        startDate: _selectedDateRange.start,
        endDate: _selectedDateRange.end,
      );
      if (mounted) {
        setState(() {
          _summary = summary;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Error loading report data: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _selectDateRange() async {
    final today = _dateOnly(DateTime.now());
    final picked = await showDateRangePicker(
      context: context,
      firstDate: today.subtract(const Duration(days: 365)),
      lastDate: today,
      initialDateRange: _selectedDateRange,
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
        _selectedDateRange = DateTimeRange(
          start: _dateOnly(picked.start),
          end: _dateOnly(picked.end),
        );
      });
      _loadReportData();
    }
  }

  void _setPresetRange(int days) {
    final today = _dateOnly(DateTime.now());
    setState(() {
      _selectedDateRange = DateTimeRange(
        start: today.subtract(Duration(days: days - 1)),
        end: today,
      );
    });
    _loadReportData();
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider);
    final s = _summary;

    final bpAvg = (s?.avgSystolic != null && s?.avgDiastolic != null)
        ? '${s!.avgSystolic!.round()}/${s.avgDiastolic!.round()}'
        : '--';
    late String bpStat;
    late Color bpColor;
    if (s?.avgSystolic == null || s?.avgDiastolic == null) {
      bpStat = 'No logs';
      bpColor = Colors.grey;
    } else if (s!.avgSystolic! < 90 || s.avgDiastolic! < 60) {
      bpStat = 'Low (<90/60)';
      bpColor = Colors.red;
    } else if (s.avgSystolic! >= 140 || s.avgDiastolic! >= 90) {
      bpStat = 'High';
      bpColor = Colors.red;
    } else if (s.avgSystolic! >= 130 || s.avgDiastolic! >= 80) {
      bpStat = 'Elevated';
      bpColor = Colors.orange;
    } else {
      bpStat = 'Normal (<130/80)';
      bpColor = Colors.green;
    }

    final gVal = s?.avgFastingMgdl ?? s?.avgGlucoseMgdl;
    final gIsFasting = s?.avgFastingMgdl != null;
    final sugarAvg = gVal == null ? '--' : '${gVal.round()} mg/dL';
    late String sugarStat;
    late Color sugarColor;
    if (gVal == null) {
      sugarStat = 'No logs';
      sugarColor = Colors.grey;
    } else if (gVal < 70) {
      sugarStat = 'Low (<70)';
      sugarColor = Colors.red;
    } else if (gIsFasting) {
      if (gVal <= 130) {
        sugarStat = 'Target (80-130)';
        sugarColor = Colors.green;
      } else if (gVal <= 180) {
        sugarStat = 'Elevated';
        sugarColor = Colors.orange;
      } else {
        sugarStat = 'High';
        sugarColor = Colors.red;
      }
    } else {
      if (gVal < 180) {
        sugarStat = 'Target (<180)';
        sugarColor = Colors.green;
      } else {
        sugarStat = 'High (>=180)';
        sugarColor = Colors.red;
      }
    }

    final portions = s?.portionBreakdown ?? const {};
    final portionSummary = (s?.foodCount ?? 0) == 0
        ? 'No meals logged'
        : 'L:${portions['Light'] ?? 0} M:${portions['Moderate'] ?? 0} H:${portions['Heavy'] ?? 0}';

    final whoTarget = s?.whoTargetMinutes ?? 150.0;
    final actMins = s?.totalActivityMinutes ?? 0;
    final actOnTarget = actMins >= whoTarget;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      body: SingleChildScrollView(
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.only(
                top: 50,
                left: 20,
                right: 20,
                bottom: 20,
              ),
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
                      const Row(
                        children: [
                          Icon(Icons.assessment, color: Colors.white, size: 28),
                          SizedBox(width: 8),
                          Text(
                            'DiaCare Reports',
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
                              if (context.mounted) {
                                Navigator.pushNamedAndRemoveUntil(
                                  context,
                                  '/Login',
                                  (_) => false,
                                );
                              }
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Clinical summary for ${user?.nickname ?? 'User'}',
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
                          color: Colors.grey.withValues(alpha: 0.06),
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
                            const Row(
                              children: [
                                Icon(Icons.date_range,
                                    color: Color(0xFF2E7D32), size: 20),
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
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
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
                          'Period: ${_selectedDateRange.start.day}/${_selectedDateRange.start.month}/${_selectedDateRange.start.year} - ${_selectedDateRange.end.day}/${_selectedDateRange.end.month}/${_selectedDateRange.end.year} (${_selectedDateRange.end.difference(_selectedDateRange.start).inDays + 1} days)',
                          style: TextStyle(fontSize: 12, color: Colors.grey[700]),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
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
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF4CAF50).withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${s?.totalLogs ?? 0} Total Log(s)',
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
                          color: bpColor,
                          count: '${s?.bpCount ?? 0} logs',
                          metricAvg: bpAvg,
                          status: bpStat,
                        ),
                        _buildDynamicReportCard(
                          title: gIsFasting ? 'Fasting Glucose' : 'Blood Glucose',
                          icon: Icons.water_drop,
                          color: sugarColor,
                          count: '${s?.glucoseCount ?? 0} logs',
                          metricAvg: sugarAvg,
                          status: sugarStat,
                        ),
                        _buildDynamicReportCard(
                          title: 'Physical Activity',
                          icon: Icons.directions_run,
                          color: actOnTarget ? Colors.green : Colors.blue,
                          count: '${s?.activityCount ?? 0} sessions',
                          metricAvg: '$actMins min',
                          status: 'Target: ${whoTarget.round()} min',
                        ),
                        _buildDynamicReportCard(
                          title: 'Food & Portions',
                          icon: Icons.restaurant,
                          color: Colors.green,
                          count: '${s?.foodCount ?? 0} meals',
                          metricAvg: s?.dietCompliance == null
                              ? '--'
                              : '${(s!.dietCompliance! * 100).round()}%',
                          status: portionSummary,
                        ),
                        _buildDynamicReportCard(
                          title: 'Medications',
                          icon: Icons.medical_services,
                          color: Colors.purple,
                          count: '${s?.dosesTaken ?? 0} doses',
                          metricAvg: !(s?.medicationApplicable ?? false)
                              ? 'N/A'
                              : s!.medicationAdherence == null
                                  ? '--'
                                  : '${(s.medicationAdherence! * 100).round()}%',
                          status: !(s?.medicationApplicable ?? false)
                              ? 'No active Rx'
                              : '${s!.activePrescriptionCount} active Rx',
                        ),
                        _buildDynamicReportCard(
                          title: 'Body & Symptoms',
                          icon: Icons.monitor_weight,
                          color: Colors.teal,
                          count: '${s?.bmiCount ?? 0} BMI logs',
                          metricAvg: s?.latestBmi == null
                              ? 'BMI: --'
                              : 'BMI: ${s!.latestBmi!.toStringAsFixed(1)}',
                          status: '${s?.symptomCount ?? 0} symptom(s)',
                        ),
                      ],
                    ),
                    if ((s?.glucoseTrend.length ?? 0) >= 2) ...[
                      const SizedBox(height: 16),
                      _buildGlucoseTrendCard(s!.glucoseTrend),
                    ],
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.grey.withValues(alpha: 0.06),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.insights,
                                  color: Color(0xFF2E7D32), size: 20),
                              SizedBox(width: 8),
                              Text(
                                'Clinical Summary',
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
                            'Control Score / CDRI',
                            (s == null || s.insufficientData)
                                ? 'Insufficient core vitals'
                                : '${s.controlScore}/100 (CDRI ${s.cdriScore!.toStringAsFixed(2)} — ${s.riskLevel})',
                            (s == null || s.insufficientData)
                                ? Colors.grey
                                : (s.riskLevel == 'Low'
                                    ? Colors.green
                                    : (s.riskLevel == 'Moderate'
                                        ? Colors.orange
                                        : Colors.red)),
                          ),
                          const SizedBox(height: 10),
                          _buildDetailRow(
                            'HbA1c (90-day lookback)',
                            s?.latestHba1c == null
                                ? 'Not recorded'
                                : '${s!.latestHba1c!.toStringAsFixed(1)}% (Target <7.0%)',
                            s?.latestHba1c == null
                                ? Colors.grey
                                : (s!.latestHba1c! < 7.0
                                    ? Colors.green
                                    : (s.latestHba1c! < 8.0
                                        ? Colors.orange
                                        : Colors.red)),
                          ),
                          const SizedBox(height: 10),
                          _buildDetailRow(
                            'Blood Pressure',
                            (s?.bpCount ?? 0) > 0
                                ? 'Avg $bpAvg mmHg ($bpStat)'
                                : 'No readings in period',
                            bpColor,
                          ),
                          const SizedBox(height: 10),
                          _buildDetailRow(
                            'Glucose Control',
                            (s?.glucoseCount ?? 0) > 0
                                ? 'Avg $sugarAvg ($sugarStat)'
                                : 'No readings in period',
                            sugarColor,
                          ),
                          const SizedBox(height: 10),
                          _buildDetailRow(
                            'Exercise (WHO Scaled)',
                            s?.exerciseCompliance == null
                                ? '$actMins min logged. Too few days to judge yet'
                                : '$actMins / ${whoTarget.round()} min',
                            s?.exerciseCompliance == null
                                ? Colors.blueGrey
                                : (actOnTarget ? Colors.green : Colors.orange),
                          ),
                          const SizedBox(height: 10),
                          _buildDetailRow(
                            'Medication Adherence',
                            !(s?.medicationApplicable ?? false)
                                ? 'Not Applicable (No active Rx)'
                                : s!.medicationAdherence == null
                                    ? '${s.dosesTaken} dose${s.dosesTaken == 1 ? '' : 's'} logged. Too few days to judge yet'
                                    : '${s.dosesTaken}/${s.expectedDoses} doses (${(s.medicationAdherence! * 100).round()}%)',
                            s?.medicationAdherence == null
                                ? Colors.blueGrey
                                : (s!.medicationAdherence! >= 0.85
                                    ? Colors.green
                                    : Colors.orange),
                          ),
                          const SizedBox(height: 16),
                          InkWell(
                            onTap: () => Navigator.pushNamed(
                              context,
                              '/AIRecommendations',
                            ),
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE8F5E9),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Row(
                                children: [
                                  Icon(
                                    Icons.auto_awesome,
                                    color: Color(0xFF1B5E20),
                                    size: 20,
                                  ),
                                  SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Tap to open DiaCare AI Health Coach for personalized insights over this period.',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Color(0xFF1B5E20),
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  Icon(
                                    Icons.chevron_right,
                                    color: Color(0xFF1B5E20),
                                  ),
                                ],
                              ),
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

  Widget _buildGlucoseTrendCard(List<GlucosePoint> points) {
    final spots = List.generate(
      points.length,
      (i) => FlSpot(i.toDouble(), points[i].mgDl),
    );
    final maxY = points.fold<double>(
      180.0,
      (m, p) => p.mgDl > m ? p.mgDl : m,
    );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withValues(alpha: 0.06),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.show_chart, color: Color(0xFF2E7D32), size: 20),
              SizedBox(width: 8),
              Text(
                'Blood Glucose Trend (mg/dL)',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 160,
            child: LineChart(
              LineChartData(
                minY: 40,
                maxY: (maxY + 20).ceilToDouble(),
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  getDrawingHorizontalLine: (_) => FlLine(
                    color: Colors.grey.withValues(alpha: 0.2),
                    strokeWidth: 1,
                  ),
                ),
                titlesData: const FlTitlesData(
                  rightTitles:
                      AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  topTitles:
                      AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  bottomTitles:
                      AxisTitles(sideTitles: SideTitles(showTitles: false)),
                ),
                borderData: FlBorderData(show: false),
                lineBarsData: [
                  LineChartBarData(
                    spots: spots,
                    isCurved: true,
                    color: const Color(0xFF2E7D32),
                    barWidth: 3,
                    dotData: const FlDotData(show: true),
                    belowBarData: BarAreaData(
                      show: true,
                      color: const Color(0xFF4CAF50).withValues(alpha: 0.12),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPresetChip(String label, int days) {
    final currentDays =
        _selectedDateRange.end.difference(_selectedDateRange.start).inDays + 1;
    final isSelected = currentDays == days;

    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          color: isSelected ? Colors.white : Colors.black87,
        ),
      ),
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
            color: Colors.grey.withValues(alpha: 0.06),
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
                  color: color.withValues(alpha: 0.1),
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
                  style: const TextStyle(
                    fontSize: 10,
                    color: Colors.black54,
                    fontWeight: FontWeight.bold,
                  ),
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
            style: const TextStyle(
              fontSize: 13,
              color: Colors.black87,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: statusColor,
            ),
          ),
        ),
      ],
    );
  }
}
