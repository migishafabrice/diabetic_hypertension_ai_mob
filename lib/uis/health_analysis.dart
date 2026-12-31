import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../provider/auth_provider.dart';
import '../services/clinical_scoring_service.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/components.dart';
import '../widgets/profile_icon.dart';
import '../widgets/score_basis_panel.dart';

class HealthAnalysis extends ConsumerStatefulWidget {
  const HealthAnalysis({super.key});

  @override
  ConsumerState<HealthAnalysis> createState() => _HealthAnalysisState();
}

class _HealthAnalysisState extends ConsumerState<HealthAnalysis> {
  ClinicalSummary? _summary;
  bool _isLoading = true;
  int _selectedIndex = 0;

  void _onTabTapped(int index) {
    setState(() => _selectedIndex = index);
    dashboardWidget(context, index);
  }

  @override
  void initState() {
    super.initState();
    _loadRecords();
  }

  Future<void> _loadRecords() async {
    final user = ref.read(authProvider);
    if (user?.id == null) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    try {
      final summary = await ClinicalScoringService.buildLocalSummary(user!);
      if (!mounted) return;
      setState(() {
        _summary = summary;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('HealthAnalysis load error: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Color _scoreColor(ClinicalSummary? s) {
    if (s == null || s.insufficientData || s.controlScore == null) {
      return Colors.blueGrey;
    }
    if (s.redFlags.isNotEmpty || s.controlScore! < 46) return Colors.red[700]!;
    if (s.controlScore! < 70) return Colors.orange[800]!;
    return const Color(0xFF2E7D32);
  }

  @override
  Widget build(BuildContext context) {
    final s = _summary;
    final scoreColor = _scoreColor(s);
    final bool noData = s == null || s.insufficientData || s.controlScore == null;
    final int scoreVal = s?.controlScore ?? 0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('DiaCare Health Analysis'),
        backgroundColor: const Color(0xFF4CAF50),
        foregroundColor: Colors.white,
        elevation: 0,
        actions: const [ProfileIcon()],
      ),
      body: Column(
        children: [
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _loadRecords,
                    child: SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (s != null && s.redFlags.isNotEmpty) ...[
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFEBEE),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: const Color(0xFFEF5350),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Row(
                                    children: [
                                      Icon(Icons.warning_rounded,
                                          color: Color(0xFFC62828)),
                                      SizedBox(width: 8),
                                      Text(
                                        'Clinical Safety Alerts',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFFB71C1C),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  ...s.redFlags.map(
                                    (f) => Text(
                                      '• $f',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        color: Color(0xFF7F1D1D),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],
                          // Control Score & CDRI Card
                          Card(
                            elevation: 4,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(24.0),
                              child: Column(
                                children: [
                                  const Text(
                                    'Diabetes Control Score',
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  Container(
                                    width: 124,
                                    height: 124,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        width: 8,
                                        color: scoreColor,
                                      ),
                                    ),
                                    child: Center(
                                      child: Text(
                                        noData ? '--' : '$scoreVal',
                                        style: TextStyle(
                                          fontSize: 40,
                                          fontWeight: FontWeight.bold,
                                          color: scoreColor,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    noData
                                        ? 'No Data Yet'
                                        : '${s.ratingLabel} • CDRI ${s.cdriScore!.toStringAsFixed(2)} (${s.riskLevel} Risk)',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: scoreColor,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 14),
                                  LinearProgressIndicator(
                                    value: noData ? 0.0 : scoreVal / 100.0,
                                    backgroundColor: Colors.grey[300],
                                    color: scoreColor,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          if (!noData) ...[
                            ScoreBasisPanel(basis: s.basis),
                            const SizedBox(height: 16),
                          ],
                          // Unified Clinical Interpretation Card
                          Card(
                            elevation: 2,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(Icons.analytics_rounded,
                                          color: scoreColor, size: 22),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          s?.ratingLabel ??
                                              'Health Score Interpretation',
                                          style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.bold,
                                            color: scoreColor,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: scoreColor.withValues(alpha: 0.12),
                                          borderRadius: BorderRadius.circular(12),
                                        ),
                                        child: Text(
                                          noData ? '--/100' : '$scoreVal/100',
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            color: scoreColor,
                                            fontSize: 14,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    s?.summaryExplanation ??
                                        'Log your blood sugar, blood pressure, meals, and activity to see your clinical interpretation.',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      height: 1.4,
                                      color: Colors.black87,
                                    ),
                                  ),
                                  if (s != null &&
                                      s.positivePoints.isNotEmpty) ...[
                                    const SizedBox(height: 12),
                                    const Text(
                                      'What Is Going Well:',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13,
                                        color: Colors.green,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    ...s.positivePoints.map(
                                      (pt) => Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 2,
                                        ),
                                        child: Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            const Icon(
                                              Icons.check_circle,
                                              color: Colors.green,
                                              size: 16,
                                            ),
                                            const SizedBox(width: 6),
                                            Expanded(
                                              child: Text(
                                                pt,
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                  if (s != null &&
                                      s.attentionPoints.isNotEmpty) ...[
                                    const SizedBox(height: 10),
                                    const Text(
                                      'Needs Attention / Improvement:',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13,
                                        color: Colors.orange,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    ...s.attentionPoints.map(
                                      (pt) => Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 2,
                                        ),
                                        child: Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            const Icon(
                                              Icons.warning_amber_rounded,
                                              color: Colors.orange,
                                              size: 16,
                                            ),
                                            const SizedBox(width: 6),
                                            Expanded(
                                              child: Text(
                                                pt,
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          // Unified ADA / WHO Guideline Table
                          Card(
                            elevation: 2,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Row(
                                    children: [
                                      Icon(
                                        Icons.menu_book_rounded,
                                        color: Color(0xFF2E7D32),
                                        size: 22,
                                      ),
                                      SizedBox(width: 8),
                                      Text(
                                        'ADA & WHO Clinical Targets',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFF2E7D32),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  _buildTargetRangeRow(
                                    'Fasting Glucose',
                                    '80 – 130 mg/dL (ADA T2D Target)',
                                  ),
                                  _buildTargetRangeRow(
                                    'Post-Meal / Random',
                                    '< 180 mg/dL (2 hrs post-meal)',
                                  ),
                                  _buildTargetRangeRow(
                                    'HbA1c',
                                    '< 7.0% (ADA T2D Target)',
                                  ),
                                  _buildTargetRangeRow(
                                    'Blood Pressure',
                                    '< 130/80 mmHg & >= 90/60 mmHg',
                                  ),
                                  _buildTargetRangeRow(
                                    'Physical Exercise',
                                    '>= 150 min/week (WHO)',
                                  ),
                                  _buildTargetRangeRow(
                                    'BMI',
                                    '18.5 – 24.9 kg/m² (WHO Normal)',
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          const Text(
                            'Recommended Actions',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 10),
                          ...(s?.recommendations ?? const <String>[]).map(
                            (rec) => Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: ListTile(
                                leading: const Icon(
                                  Icons.lightbulb,
                                  color: Color(0xFFFFC107),
                                ),
                                title: Text(
                                  rec,
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          const Text(
                            '7-Day Tracking Overview',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                children: [
                                  ListTile(
                                    leading: const Icon(
                                      Icons.opacity,
                                      color: Color(0xFF1E88E5),
                                    ),
                                    title: const Text('Blood Glucose'),
                                    subtitle: Text(
                                      '${s?.glucoseCount ?? 0} reading(s) in last 7 days',
                                    ),
                                  ),
                                  const Divider(height: 1),
                                  ListTile(
                                    leading: const Icon(
                                      Icons.monitor_heart,
                                      color: Color(0xFFE53935),
                                    ),
                                    title: const Text('Blood Pressure'),
                                    subtitle: Text(
                                      '${s?.bpCount ?? 0} reading(s) in last 7 days',
                                    ),
                                  ),
                                  const Divider(height: 1),
                                  ListTile(
                                    leading: const Icon(
                                      Icons.health_and_safety,
                                      color: Color(0xFF00897B),
                                    ),
                                    title: const Text('Symptoms'),
                                    subtitle: Text(
                                      '${s?.symptomCount ?? 0} entry(s) in last 7 days',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.grey[100],
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.grey[300]!),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(Icons.info_outline, size: 18, color: Colors.grey[700]),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'DiaCare scores and guidance support Type 2 Diabetes self-management and do not constitute a medical diagnosis or prescription. Always consult a qualified clinician before changing treatment.',
                                    style: TextStyle(fontSize: 11.5, color: Colors.grey[700], height: 1.4),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
          _buildBottomNavigation(),
        ],
      ),
    );
  }

  Widget _buildTargetRangeRow(String metric, String t2dTarget) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Text(
              metric,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              t2dTarget,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Color(0xFF2E7D32),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomNavigation() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withValues(alpha: 0.1),
            blurRadius: 8,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: AppBottomNavigationBar(
        selectedIndex: _selectedIndex,
        onTap: _onTabTapped,
      ),
    );
  }
}
