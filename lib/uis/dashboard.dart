import 'dart:io' show Platform;

import 'package:diacare/provider/auth_provider.dart';
import 'package:diacare/provider/sync_provider.dart';
import 'package:diacare/services/clinical_scoring_service.dart';
import 'package:diacare/widgets/app_bottom_nav.dart';
import 'package:diacare/widgets/components.dart';
import 'package:diacare/widgets/profile_icon.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:diacare/widgets/score_basis_panel.dart';

class Dashboard extends ConsumerStatefulWidget {
  final Map<String, dynamic> userData;
  const Dashboard({super.key, required this.userData});
  @override
  ConsumerState<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends ConsumerState<Dashboard> {
  int _selectedIndex = 0;
  bool _isIndicatorsLoading = true;
  ClinicalSummary? _summary;

  void _onTabTapped(int index) {
    setState(() => _selectedIndex = index);
    dashboardWidget(context, index);
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(_loadIndicators);
  }

  Future<void> _loadIndicators() async {
    final user = ref.read(authProvider);
    if (user == null || user.id == null) {
      if (mounted) setState(() => _isIndicatorsLoading = false);
      return;
    }

    try {
      final summary = await ClinicalScoringService.buildLocalSummary(user);
      if (!mounted) return;
      setState(() {
        _summary = summary;
        _isIndicatorsLoading = false;
      });
    } catch (e) {
      debugPrint('Dashboard load error: $e');
      if (mounted) setState(() => _isIndicatorsLoading = false);
    }
  }

  Color _colorForRiskLevel(String level) {
    switch (level.toLowerCase()) {
      case 'low':
        return const Color(0xFF2E7D32);
      case 'moderate':
        return Colors.orange[800]!;
      case 'high':
        return Colors.red[700]!;
      default:
        return Colors.blueGrey[700]!;
    }
  }

  Color _colorForControlScore(int? score, bool hasRedFlags) {
    if (score == null) return Colors.blueGrey[700]!;
    if (hasRedFlags || score < 46) return Colors.red[700]!;
    if (score < 70) return Colors.orange[800]!;
    if (score < 85) return Colors.green[700]!;
    return const Color(0xFF2E7D32);
  }

  bool get _isDesktopDevice {
    final width = MediaQuery.of(context).size.width;
    if (width >= 768) return true;
    if (kIsWeb) return false;
    try {
      return Platform.isWindows || Platform.isMacOS || Platform.isLinux;
    } catch (_) {
      return false;
    }
  }

  void _showSyncErrorSnackBar(String? errorMessage) {
    final reason = (errorMessage != null && errorMessage.trim().isNotEmpty)
        ? errorMessage
        : 'Server unreachable or network error';

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 5),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.only(bottom: 76, left: 16, right: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        backgroundColor: const Color(0xFFC62828),
        content: Row(
          children: [
            const Icon(Icons.cloud_off, color: Colors.white, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Sync Failed',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    reason,
                    style: const TextStyle(fontSize: 11, color: Colors.white70),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            TextButton(
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                backgroundColor: Colors.white.withValues(alpha: 0.2),
              ),
              onPressed: () {
                ScaffoldMessenger.of(context).hideCurrentSnackBar();
                _syncData();
              },
              child: const Text(
                'RETRY',
                style: TextStyle(
                  color: Colors.yellowAccent,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _syncData() async {
    final user = ref.read(authProvider);
    if (user == null || user.id == null) return;

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    await ref.read(syncProvider.notifier).syncNow(user.id!);
    if (!mounted) return;

    await _loadIndicators();
    if (!mounted) return;

    final currentSync = ref.read(syncProvider);
    if (currentSync.status == SyncStatus.error) {
      _showSyncErrorSnackBar(currentSync.errorMessage);
    } else if (currentSync.status == SyncStatus.success && _isDesktopDevice) {
      showErrorSnackBar(
        context,
        'Cloud backup & sync complete.',
        Icons.cloud_done,
        const Color(0xFF1B5E20),
      );
    }
  }

  String _formatLastSync(DateTime time) {
    final diff = DateTime.now().difference(time);
    if (diff.inSeconds < 60) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider);
    final syncState = ref.watch(syncProvider);

    ref.listen<SyncState>(syncProvider, (previous, next) {
      if (next.status == SyncStatus.error &&
          previous?.status != SyncStatus.error) {
        _showSyncErrorSnackBar(next.errorMessage);
      } else if (next.status == SyncStatus.success &&
          previous?.status != SyncStatus.success) {
        _loadIndicators();
      }
    });

    return Focus(
      autofocus: true,
      onFocusChange: (hasFocus) {
        if (hasFocus) _loadIndicators();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF5F5F5),
        body: Column(
          children: [
            Container(
              padding: const EdgeInsets.only(
                top: 40,
                left: 20,
                right: 20,
                bottom: 16,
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
                      const Flexible(
                        child: Text(
                          'DiaCare Dashboard',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          const ProfileIcon(),
                          IconButton(
                            tooltip: syncState.status == SyncStatus.syncing
                                ? 'Syncing...'
                                : syncState.status == SyncStatus.error
                                ? 'Sync failed: ${syncState.errorMessage ?? 'Offline'}. Tap to retry.'
                                : syncState.status == SyncStatus.success
                                ? 'Synced with cloud'
                                : 'Tap to sync with cloud',
                            icon: syncState.status == SyncStatus.syncing
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      color: Colors.yellowAccent,
                                      strokeWidth: 2.5,
                                    ),
                                  )
                                : syncState.status == SyncStatus.error
                                ? const Icon(
                                    Icons.cloud_off,
                                    color: Colors.redAccent,
                                    size: 22,
                                  )
                                : syncState.status == SyncStatus.success
                                ? Container(
                                    padding: const EdgeInsets.all(3),
                                    decoration: const BoxDecoration(
                                      color: Colors.white,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.cloud_done,
                                      color: Color(0xFF1B5E20),
                                      size: 18,
                                    ),
                                  )
                                : const Icon(
                                    Icons.cloud_sync,
                                    color: Colors.white,
                                    size: 22,
                                  ),
                            onPressed: _syncData,
                          ),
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
                  const SizedBox(height: 8),
                  Text(
                    'Hello, ${user?.nickname ?? 'User'}!',
                    style: const TextStyle(fontSize: 16, color: Colors.white),
                  ),
                ],
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _loadIndicators,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(20).copyWith(bottom: 80),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if ((_summary?.redFlags.isNotEmpty ?? false)) ...[
                        _buildSafetyAlertBanner(_summary!.redFlags),
                        const SizedBox(height: 16),
                      ],
                      _buildIndicatorsSummaryCard(),
                      const SizedBox(height: 16),
                      _buildQuickActions(),
                      const SizedBox(height: 24),
                      _buildSectionHeader(
                        'Vital Health Indicators',
                        '7-Day Readings',
                        Icons.favorite,
                      ),
                      const SizedBox(height: 12),
                      _buildHealthGrid(),
                      const SizedBox(height: 24),
                      _buildSectionHeader(
                        'Adherence & Compliance',
                        '7-Day Summary',
                        Icons.fact_check,
                      ),
                      const SizedBox(height: 12),
                      _buildMetricsGrid(),
                      const SizedBox(height: 24),
                      _buildWeeklyProgress(),
                      const SizedBox(height: 24),
                      _buildDailySummary(),
                      const SizedBox(height: 24),
                      _buildCDRIComponents(),
                    ],
                  ),
                ),
              ),
            ),
            _buildBottomNavigation(),
          ],
        ),
      ),
    );
  }

  Widget _buildSafetyAlertBanner(List<String> redFlags) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFEBEE),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFEF5350), width: 1.4),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.warning_rounded, color: Color(0xFFC62828), size: 26),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Clinical Safety Alert',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: Color(0xFFB71C1C),
                  ),
                ),
                const SizedBox(height: 4),
                ...redFlags.map(
                  (f) => Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(
                      '• $f',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF7F1D1D),
                        height: 1.35,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title, String subtitle, IconData icon) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: const Color(0xFF4CAF50).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 18, color: const Color(0xFF2E7D32)),
            ),
            const SizedBox(width: 8),
            Text(
              title,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
            ),
            const Spacer(),
            Text(
              subtitle,
              style: TextStyle(fontSize: 12, color: Colors.grey[600]),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Divider(color: Colors.grey[300], height: 1, thickness: 1),
      ],
    );
  }

  Widget _buildIndicatorsSummaryCard() {
    final s = _summary;
    final bool noData = s == null || s.insufficientData;
    final int? controlScore = noData ? null : s.controlScore;
    final double? cdri = noData ? null : s.cdriScore;
    final String ratingLabel = noData ? 'No Data Yet' : s.ratingLabel;
    final String riskLevel = noData ? 'Insufficient Data' : s.riskLevel;
    final String explanationText = noData
        ? 'Log at least one blood glucose, HbA1c, or blood pressure reading to compute your DiaCare Control Score.'
        : s.summaryExplanation;

    final badgeColor = _colorForControlScore(
      controlScore,
      s?.redFlags.isNotEmpty ?? false,
    );
    final double progressValue = controlScore == null
        ? 0.0
        : (controlScore / 100.0).clamp(0.0, 1.0);
    final lastUpdateLabel = s?.lastRecordedAt == null
        ? 'No recent logs'
        : _formatLastSync(s!.lastRecordedAt!);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withValues(alpha: 0.08),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Diabetes Control Summary',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Colors.black54,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: badgeColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            _isIndicatorsLoading ? 'Loading...' : ratingLabel,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: badgeColor,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.grey[100],
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            cdri == null
                                ? 'CDRI: --'
                                : 'CDRI: ${cdri.toStringAsFixed(2)} ($riskLevel)',
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.grey[800],
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 72,
                    height: 72,
                    child: CircularProgressIndicator(
                      value: progressValue,
                      strokeWidth: 8,
                      backgroundColor: Colors.grey[200],
                      valueColor: AlwaysStoppedAnimation(badgeColor),
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        (_isIndicatorsLoading || controlScore == null)
                            ? '--'
                            : '$controlScore',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: badgeColor,
                        ),
                      ),
                      const Text(
                        '/100',
                        style: TextStyle(fontSize: 11, color: Colors.grey),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            _isIndicatorsLoading
                ? 'Reading your latest logs...'
                : explanationText,
            style: TextStyle(
              fontSize: 13,
              color: Colors.grey[800],
              height: 1.35,
            ),
          ),
          if (!noData) ...[
            const SizedBox(height: 10),
            ScoreBasisPanel(basis: s.basis),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(Icons.schedule, color: Colors.grey[500], size: 14),
              const SizedBox(width: 4),
              Text(
                'Last entry: $lastUpdateLabel',
                style: TextStyle(fontSize: 11, color: Colors.grey[600]),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActions() {
    return Row(
      children: [
        Expanded(
          child: ElevatedButton.icon(
            onPressed: () => Navigator.pushNamed(context, '/AIRecommendations'),
            icon: const Icon(Icons.lightbulb_outline, color: Colors.white),
            label: const Text(
              'AI Coach',
              style: TextStyle(color: Colors.white),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF4CAF50),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              elevation: 0,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: ElevatedButton.icon(
            onPressed: () => Navigator.pushNamed(context, '/HealthAnalysis'),
            icon: const Icon(Icons.timeline, color: Colors.white),
            label: const Text(
              'Health Analysis',
              style: TextStyle(color: Colors.white),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2E7D32),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              elevation: 0,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHealthGrid() {
    final s = _summary;
    final pulse = s?.latestPulse;
    final pulseLabel = pulse == null ? '--' : '$pulse';
    final pulseStatus = pulse == null
        ? 'No log'
        : (pulse < 60
              ? 'Low (<60)'
              : (pulse <= 100 ? 'Normal (60-100)' : 'Elevated (>100)'));
    final pulseColor = pulse == null
        ? Colors.grey
        : (pulse >= 60 && pulse <= 100 ? Colors.green : Colors.orange);

    final sys = s?.latestSystolic;
    final dia = s?.latestDiastolic;
    final bpLabel = (sys != null && dia != null) ? '$sys/$dia' : '--';
    late String bpStatus;
    late Color bpColor;
    if (sys == null || dia == null) {
      bpStatus = 'No logs';
      bpColor = Colors.grey;
    } else if (sys < 90 || dia < 60) {
      bpStatus = 'Low (<90/60)';
      bpColor = Colors.red;
    } else if (sys >= 140 || dia >= 90) {
      bpStatus = 'High (Target <130/80)';
      bpColor = Colors.red;
    } else if (sys >= 130 || dia >= 80) {
      bpStatus = 'Elevated (<130/80)';
      bpColor = Colors.orange;
    } else {
      bpStatus = 'Target (<130/80)';
      bpColor = Colors.green;
    }

    final glucose = s?.avgFastingMgdl ?? s?.avgPostprandialMgdl;
    final isFasting = s?.avgFastingMgdl != null;
    final glucoseLabel = glucose == null ? '--' : glucose.toStringAsFixed(0);
    late String glucoseStatus;
    late Color glucoseColor;
    if (glucose == null) {
      glucoseStatus = 'No logs';
      glucoseColor = Colors.grey;
    } else if (glucose < 70) {
      glucoseStatus = 'Low (<70 mg/dL)';
      glucoseColor = Colors.red;
    } else if (isFasting) {
      if (glucose <= 130) {
        glucoseStatus = 'Target (80-130)';
        glucoseColor = Colors.green;
      } else if (glucose <= 180) {
        glucoseStatus = 'Elevated (80-130)';
        glucoseColor = Colors.orange;
      } else {
        glucoseStatus = 'High (80-130)';
        glucoseColor = Colors.red;
      }
    } else {
      if (glucose < 180) {
        glucoseStatus = 'Target (<180)';
        glucoseColor = Colors.green;
      } else {
        glucoseStatus = 'High (<180)';
        glucoseColor = Colors.red;
      }
    }

    final hba1c = s?.latestHba1c;
    final hba1cLabel = hba1c == null ? '--' : hba1c.toStringAsFixed(1);
    final hba1cStatus = hba1c == null
        ? 'No logs'
        : hba1c < 7.0
        ? 'On target (<7.0%)'
        : hba1c < 8.0
        ? 'Above target (<7.0%)'
        : 'High (Target <7.0%)';
    final hba1cColor = hba1c == null
        ? Colors.grey
        : hba1c < 7.0
        ? Colors.green
        : hba1c < 8.0
        ? Colors.orange
        : Colors.red;

    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      childAspectRatio: 1.35,
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      children: [
        _HealthMetricCard(
          title: 'Heart Rate',
          value: pulseLabel,
          unit: 'bpm',
          icon: Icons.favorite_border,
          color: pulseColor,
          trend: pulseStatus,
          trendColor: pulseColor,
        ),
        _HealthMetricCard(
          title: 'Blood Pressure',
          value: bpLabel,
          unit: 'mmHg',
          icon: Icons.water_drop,
          color: bpColor,
          trend: bpStatus,
          trendColor: bpColor,
        ),
        _HealthMetricCard(
          title: isFasting ? 'Fasting Glucose' : 'Blood Glucose',
          value: glucoseLabel,
          unit: 'mg/dL',
          icon: Icons.local_drink,
          color: glucoseColor,
          trend: glucoseStatus,
          trendColor: glucoseColor,
        ),
        _HealthMetricCard(
          title: 'HbA1c (90d)',
          value: hba1cLabel,
          unit: '%',
          icon: Icons.percent,
          color: hba1cColor,
          trend: hba1cStatus,
          trendColor: hba1cColor,
        ),
      ],
    );
  }

  /// Shown for a habit in place of a rating while it has too few days of records.
  String _learningLabel(String area) {
    final habit = _summary?.basis.learningHabit(area);
    return habit == null || habit.daysLogged == 0
        ? 'No logs yet'
        : 'Learning (${habit.daysLogged}/${habit.daysNeeded} days)';
  }

  Widget _buildMetricsGrid() {
    final s = _summary;
    final medApplicable = s?.medicationApplicable ?? false;
    final medRate = s?.medicationAdherence;
    final medValue = !medApplicable
        ? 'N/A'
        : (medRate == null ? '--' : '${(medRate * 100).round()}');
    final medUnit = medApplicable ? '%' : '';
    final medStatus = !medApplicable
        ? 'No Active Rx'
        : medRate == null
        ? _learningLabel('medicationAdherence')
        : medRate >= 0.85
        ? 'Good (>=85%)'
        : medRate >= 0.60
        ? 'Needs work'
        : 'Low';
    final medColor = !medApplicable || medRate == null
        ? Colors.blueGrey
        : medRate >= 0.85
        ? Colors.green
        : medRate >= 0.60
        ? Colors.orange
        : Colors.red;

    final dietComp = s?.dietCompliance;
    final dietValue = dietComp == null ? '--' : '${(dietComp * 100).round()}';
    final dietStatus = dietComp == null
        ? _learningLabel('diet')
        : dietComp >= 0.75
        ? 'Balanced'
        : dietComp >= 0.50
        ? 'Needs work'
        : 'Low';
    final dietColor = dietComp == null
        ? Colors.grey
        : dietComp >= 0.75
        ? Colors.green
        : dietComp >= 0.50
        ? Colors.orange
        : Colors.red;

    final actMins = s?.totalActivityMinutes ?? 0;
    final hasAct = (s?.activityCount ?? 0) > 0;
    final actValue = hasAct ? '$actMins' : '--';
    final actComp = s?.exerciseCompliance;
    final actTarget = '${s?.whoTargetMinutes.round() ?? 150}m';
    final actStatus = actComp == null
        ? _learningLabel('exercise')
        : actComp >= 1
        ? 'WHO Target Met'
        : actComp >= 0.4
        ? 'Moderate ($actTarget)'
        : 'Low (Target $actTarget)';
    final actColor = actComp == null
        ? Colors.grey
        : actComp >= 1
        ? Colors.green
        : actComp >= 0.4
        ? Colors.orange
        : Colors.red;

    final bmi = s?.latestBmi;
    final bmiCat = s?.bmiCategory;
    final bmiLabel = bmi == null ? '--' : bmi.toStringAsFixed(1);
    late String bmiStatus;
    late Color bmiColor;
    if (bmi == null) {
      bmiStatus = 'No logs';
      bmiColor = Colors.grey;
    } else if (bmi < 18.5) {
      bmiStatus = 'Underweight (<18.5)';
      bmiColor = bmi < 16.0 ? Colors.red : Colors.orange;
    } else if (bmi < 25.0) {
      bmiStatus = 'Healthy (18.5-24.9)';
      bmiColor = Colors.green;
    } else if (bmi < 30.0) {
      bmiStatus = 'Overweight (25-29.9)';
      bmiColor = Colors.orange;
    } else {
      bmiStatus = bmiCat ?? 'Obese (>=30)';
      bmiColor = Colors.red;
    }

    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      childAspectRatio: 1.35,
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      children: [
        _HealthMetricCard(
          title: 'Medication Adherence',
          value: medValue,
          unit: medUnit,
          icon: Icons.medication_liquid,
          color: medColor,
          trend: medStatus,
          trendColor: medColor,
        ),
        _HealthMetricCard(
          title: 'Diet Score',
          value: dietValue,
          unit: '%',
          icon: Icons.restaurant,
          color: dietColor,
          trend: dietStatus,
          trendColor: dietColor,
        ),
        _HealthMetricCard(
          title: 'Physical Activity',
          value: actValue,
          unit: 'min/wk',
          icon: Icons.directions_run,
          color: actColor,
          trend: actStatus,
          trendColor: actColor,
        ),
        _HealthMetricCard(
          title: 'BMI',
          value: bmiLabel,
          unit: 'kg/m²',
          icon: Icons.person,
          color: bmiColor,
          trend: bmiStatus,
          trendColor: bmiColor,
        ),
      ],
    );
  }

  Widget _buildWeeklyProgress() {
    final counts = _summary?.dailyCounts7d ?? const [0, 0, 0, 0, 0, 0, 0];
    final labels =
        _summary?.dailyLabels7d ??
        const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final bool hasWeeklyData = counts.any((val) => val > 0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Weekly Logging Activity',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
            ),
            Text(
              'Last 7 Days',
              style: TextStyle(fontSize: 12, color: Colors.grey[600]),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          height: 180,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.grey.withValues(alpha: 0.05),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: hasWeeklyData
                ? _WeeklyActivityChart(weeklyData: counts, labels: labels)
                : Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.bar_chart_outlined,
                          size: 36,
                          color: Colors.grey[400],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'No logs recorded in the last 7 days',
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.grey[600],
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildDailySummary() {
    final s = _summary;
    final actSessions = s?.activityCount ?? 0;
    final actMins = s?.totalActivityMinutes ?? 0;
    final activityText = actMins == 0
        ? '0m'
        : actMins >= 60
        ? '${actMins ~/ 60}h ${actMins % 60}m'
        : '${actMins}m';
    final logsText = '${s?.totalLogs ?? 0}';

    return Row(
      children: [
        Expanded(
          child: _DailySummaryCard(
            icon: Icons.directions_run,
            iconColor: Colors.green,
            value: '$actSessions',
            label: 'Exercise Sessions (7d)',
            bgColor: Colors.green[50]!,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _DailySummaryCard(
            icon: Icons.timer,
            iconColor: Colors.orange,
            value: activityText,
            label: 'Total Activity (7d)',
            bgColor: Colors.orange[50]!,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _DailySummaryCard(
            icon: Icons.fact_check_outlined,
            iconColor: Colors.purple,
            value: logsText,
            label: 'Total Logs (7d)',
            bgColor: Colors.purple[50]!,
          ),
        ),
      ],
    );
  }

  Widget _buildCDRIComponents() {
    final s = _summary;
    final sub = s?.subRisks ?? const <String, double>{};

    Color colorForPercent(double? p) {
      if (p == null) return Colors.grey;
      if (p >= 0.70) return Colors.green;
      if (p >= 0.45) return Colors.orange;
      return Colors.red;
    }

    double? healthPct(String key) =>
        sub.containsKey(key) ? (1.0 - sub[key]!).clamp(0.0, 1.0) : null;

    final gPct = healthPct('glucose');
    final bpPct = healthPct('blood_pressure');
    final medPct = healthPct('medication_adherence');
    final dietPct = healthPct('dietary_behaviour');
    final actPct = healthPct('physical_activity');
    final bmiPct = healthPct('bmi');
    final symPct = (s?.symptomCount ?? 0) == 0
        ? 1.0
        : healthPct('reported_symptoms');
    final overallPct = (s == null || s.controlScore == null)
        ? 0.0
        : (s.controlScore! / 100.0).clamp(0.0, 1.0);

    final items = [
      (
        Icons.bloodtype,
        'Glucose Control',
        s?.avgGlucoseMgdl == null
            ? 'No logs'
            : '${s!.avgGlucoseMgdl!.round()} mg/dL',
        colorForPercent(gPct),
        gPct ?? 0.0,
      ),
      (
        Icons.favorite,
        'Blood Pressure',
        (s?.avgSystolic == null || s?.avgDiastolic == null)
            ? 'No logs'
            : '${s!.avgSystolic!.round()}/${s.avgDiastolic!.round()} mmHg',
        colorForPercent(bpPct),
        bpPct ?? 0.0,
      ),
      (
        Icons.medication_liquid,
        'Medication Adherence',
        !(s?.medicationApplicable ?? false)
            ? 'N/A (No Rx)'
            : s!.medicationAdherence == null
            ? (s.dosesTaken == 0 ? 'No logs yet' : 'Learning')
            : '${(s.medicationAdherence! * 100).round()}%',
        (s?.medicationApplicable ?? false)
            ? colorForPercent(medPct)
            : Colors.blueGrey,
        medPct ?? 0.0,
      ),
      (
        Icons.apple,
        'Diet Compliance',
        s?.dietCompliance == null
            ? ((s?.foodCount ?? 0) == 0 ? 'No logs yet' : 'Learning')
            : '${(s!.dietCompliance! * 100).round()}%',
        colorForPercent(dietPct),
        dietPct ?? 0.0,
      ),
      (
        Icons.fitness_center,
        'Physical Activity',
        (s?.activityCount ?? 0) == 0
            ? 'No logs'
            : '${s!.totalActivityMinutes} min/wk',
        colorForPercent(actPct),
        actPct ?? 0.0,
      ),
      (
        Icons.person,
        'BMI',
        s?.latestBmi == null
            ? 'No logs'
            : '${s!.latestBmi!.toStringAsFixed(1)} (${s.bmiCategory})',
        colorForPercent(bmiPct),
        bmiPct ?? 0.0,
      ),
      (
        Icons.health_and_safety,
        'Symptoms',
        (s?.symptomCount ?? 0) == 0
            ? 'None reported'
            : '${s!.symptomCount} log(s)',
        colorForPercent(symPct),
        symPct ?? 1.0,
      ),
      (
        Icons.verified_outlined,
        'Overall Control Score',
        (s == null || s.controlScore == null)
            ? 'No data'
            : '${s.controlScore}/100',
        _colorForRiskLevel(s?.riskLevel ?? 'Insufficient Data'),
        overallPct,
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withValues(alpha: 0.05),
            blurRadius: 8,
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
              const Text(
                'Indicator Breakdown',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              TextButton(
                onPressed: () =>
                    Navigator.pushNamed(context, '/HealthAnalysis'),
                child: const Text(
                  'See Details',
                  style: TextStyle(color: Color(0xFF2E7D32)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...items.expand(
            (item) => [
              _CDRIComponent(
                icon: item.$1,
                label: item.$2,
                value: item.$3,
                color: item.$4,
                percent: item.$5,
              ),
              const SizedBox(height: 12),
            ],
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

class _HealthMetricCard extends StatelessWidget {
  final String title;
  final String value;
  final String unit;
  final IconData icon;
  final Color color;
  final String trend;
  final Color trendColor;

  const _HealthMetricCard({
    required this.title,
    required this.value,
    required this.unit,
    required this.icon,
    required this.color,
    required this.trend,
    required this.trendColor,
  });

  @override
  Widget build(BuildContext context) {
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
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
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
                child: Icon(icon, color: color, size: 18),
              ),
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: trendColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    trend,
                    style: TextStyle(
                      fontSize: 10,
                      color: trendColor,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
                if (unit.isNotEmpty) ...[
                  const SizedBox(width: 4),
                  Text(
                    unit,
                    style: const TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                ],
              ],
            ),
          ),
          Text(
            title,
            style: const TextStyle(
              fontSize: 11,
              color: Colors.black54,
              fontWeight: FontWeight.w500,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _WeeklyActivityChart extends StatelessWidget {
  final List<double> weeklyData;
  final List<String> labels;

  const _WeeklyActivityChart({required this.weeklyData, required this.labels});

  @override
  Widget build(BuildContext context) {
    final maxVal = weeklyData.fold<double>(
      5.0,
      (max, val) => val > max ? val : max,
    );

    return BarChart(
      BarChartData(
        alignment: BarChartAlignment.spaceAround,
        maxY: (maxVal * 1.25).ceilToDouble(),
        barTouchData: BarTouchData(enabled: true),
        titlesData: FlTitlesData(
          show: true,
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (double value, TitleMeta meta) {
                final idx = value.toInt();
                final text = (idx >= 0 && idx < labels.length)
                    ? labels[idx]
                    : '';
                return SideTitleWidget(
                  fitInside: SideTitleFitInsideData.fromTitleMeta(meta),
                  space: 8,
                  axisSide: meta.axisSide,
                  child: Text(
                    text,
                    style: const TextStyle(
                      color: Colors.grey,
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                    ),
                  ),
                );
              },
            ),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (double value, TitleMeta meta) {
                if (value == 0 ||
                    value == (maxVal * 0.5).roundToDouble() ||
                    value == maxVal.roundToDouble()) {
                  return SideTitleWidget(
                    fitInside: SideTitleFitInsideData.fromTitleMeta(meta),
                    space: 8,
                    axisSide: meta.axisSide,
                    child: Text(
                      '${value.toInt()}',
                      style: const TextStyle(color: Colors.grey, fontSize: 10),
                    ),
                  );
                }
                return const SizedBox.shrink();
              },
            ),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
        ),
        gridData: FlGridData(
          show: true,
          drawHorizontalLine: true,
          getDrawingHorizontalLine: (_) => FlLine(
            color: Colors.grey.withValues(alpha: 0.2),
            strokeWidth: 1,
            dashArray: [4, 4],
          ),
          drawVerticalLine: false,
        ),
        borderData: FlBorderData(show: false),
        barGroups: List.generate(7, (index) {
          final count = index < weeklyData.length ? weeklyData[index] : 0.0;
          return BarChartGroupData(
            x: index,
            barRods: [
              BarChartRodData(
                toY: count,
                color: count > 0 ? const Color(0xFF4CAF50) : Colors.grey[300]!,
                width: 12,
                borderRadius: BorderRadius.circular(3),
              ),
            ],
          );
        }),
      ),
    );
  }
}

class _DailySummaryCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String value;
  final String label;
  final Color bgColor;

  const _DailySummaryCard({
    required this.icon,
    required this.iconColor,
    required this.value,
    required this.label,
    required this.bgColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: iconColor, size: 22),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: iconColor,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  style: const TextStyle(fontSize: 10, color: Colors.black54),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CDRIComponent extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final double percent;

  const _CDRIComponent({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    required this.percent,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(width: 8),
        Expanded(
          flex: 2,
          child: Text(
            label,
            style: const TextStyle(fontSize: 12, color: Colors.black87),
          ),
        ),
        Expanded(
          flex: 3,
          child: Row(
            children: [
              Expanded(
                child: LinearProgressIndicator(
                  value: percent.clamp(0.0, 1.0),
                  backgroundColor: Colors.grey[200],
                  valueColor: AlwaysStoppedAnimation(color),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  value,
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
