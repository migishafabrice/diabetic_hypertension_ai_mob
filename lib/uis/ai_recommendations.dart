import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lottie/lottie.dart';
import 'package:shimmer/shimmer.dart';

import '../models/ai_analysis_models.dart';
import '../provider/ai_provider.dart';
import '../provider/auth_provider.dart';
import '../provider/sync_provider.dart';
import '../services/ai_exceptions.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/components.dart';
import '../widgets/profile_icon.dart';
import '../widgets/score_basis_panel.dart';

enum RecommendationCategory {
  all,
  bloodSugar,
  vitalSigns,
  diet,
  medication,
  exercise,
  symptoms,
  complications,
  behaviors,
  actionSteps,
}

enum DateRangePreset {
  last7,
  last30,
  last90,
  thisMonth,
  lastMonth,
  custom,
}

class AIRecommendationsScreen extends ConsumerStatefulWidget {
  const AIRecommendationsScreen({super.key});

  @override
  ConsumerState<AIRecommendationsScreen> createState() =>
      _AIRecommendationsScreenState();
}

class _AIRecommendationsScreenState
    extends ConsumerState<AIRecommendationsScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _fadeController;
  RecommendationCategory _selectedCategory = RecommendationCategory.all;
  int _selectedIndex = 8;
  DateRangePreset _selectedPreset = DateRangePreset.last7;
  DateTime? _customStartDate;
  DateTime? _customEndDate;
  bool _showConfidenceDetails = false;

  final DateFormat _dateFormat = DateFormat('MMM d, yyyy');
  final DateFormat _timeFormat = DateFormat('h:mm a');

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    Future.microtask(() {
      final dates = _resolvePresetDates(_selectedPreset);
      ref.read(aiRecommendationsProvider.notifier).loadRecommendations(
            startDate: dates.$1,
            endDate: dates.$2,
          );
    });
  }

  @override
  void dispose() {
    _fadeController.dispose();
    super.dispose();
  }

  (DateTime, DateTime) _resolvePresetDates(
    DateRangePreset preset, {
    DateTime? customStart,
    DateTime? customEnd,
  }) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    switch (preset) {
      case DateRangePreset.last7:
        return (today.subtract(const Duration(days: 6)), today);
      case DateRangePreset.last30:
        return (today.subtract(const Duration(days: 29)), today);
      case DateRangePreset.last90:
        return (today.subtract(const Duration(days: 89)), today);
      case DateRangePreset.thisMonth:
        return (DateTime(today.year, today.month, 1), today);
      case DateRangePreset.lastMonth:
        return (
          DateTime(today.year, today.month - 1, 1),
          DateTime(today.year, today.month, 0),
        );
      case DateRangePreset.custom:
        return (
          customStart ?? today.subtract(const Duration(days: 6)),
          customEnd ?? today,
        );
    }
  }

  String _getPresetLabel(DateRangePreset preset) {
    switch (preset) {
      case DateRangePreset.last7:
        return '7D';
      case DateRangePreset.last30:
        return '30D';
      case DateRangePreset.last90:
        return '90D';
      case DateRangePreset.thisMonth:
        return 'Month';
      case DateRangePreset.lastMonth:
        return 'Last';
      case DateRangePreset.custom:
        return 'Custom';
    }
  }

  IconData _getPresetIcon(DateRangePreset preset) {
    switch (preset) {
      case DateRangePreset.last7:
        return Icons.view_week_outlined;
      case DateRangePreset.last30:
        return Icons.calendar_month_outlined;
      case DateRangePreset.last90:
        return Icons.calendar_view_month_outlined;
      case DateRangePreset.thisMonth:
        return Icons.today_outlined;
      case DateRangePreset.lastMonth:
        return Icons.calendar_today_outlined;
      case DateRangePreset.custom:
        return Icons.edit_calendar_outlined;
    }
  }

  String get _currentRangeLabel {
    final dates = _resolvePresetDates(
      _selectedPreset,
      customStart: _customStartDate,
      customEnd: _customEndDate,
    );
    return '${_dateFormat.format(dates.$1)} — ${_dateFormat.format(dates.$2)}';
  }

  Future<void> _loadRecommendations({bool force = false}) async {
    final dates = _resolvePresetDates(
      _selectedPreset,
      customStart: _customStartDate,
      customEnd: _customEndDate,
    );
    await ref.read(aiRecommendationsProvider.notifier).loadRecommendations(
          force: force,
          startDate: dates.$1,
          endDate: dates.$2,
        );
    if (mounted) _fadeController.forward(from: 0);
  }

  Future<void> _handlePresetChange(DateRangePreset preset) async {
    if (preset == DateRangePreset.custom) {
      final result = await _showCustomDatePicker();
      if (result == null) return;
      setState(() {
        _customStartDate = result.$1;
        _customEndDate = result.$2;
        _selectedPreset = preset;
      });
      await _loadRecommendations(force: true);
    } else {
      setState(() => _selectedPreset = preset);
      await _loadRecommendations(force: true);
    }
  }

  Future<(DateTime, DateTime)?> _showCustomDatePicker() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final initialStart =
        _customStartDate ?? today.subtract(const Duration(days: 6));
    final initialEnd = _customEndDate ?? today;
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 5),
      lastDate: today,
      initialDateRange: DateTimeRange(start: initialStart, end: initialEnd),
      helpText: 'Select analysis range',
      confirmText: 'Analyze',
      cancelText: 'Cancel',
    );
    if (picked != null) return (picked.start, picked.end);
    return null;
  }

  void _onTabTapped(int index) {
    setState(() => _selectedIndex = index);
    dashboardWidget(context, index);
  }

  @override
  Widget build(BuildContext context) {
    final recommendationsState = ref.watch(aiRecommendationsProvider);
    final syncState = ref.watch(syncProvider);

    ref.listen<AsyncValue<AiAnalysisResult?>>(aiRecommendationsProvider,
        (prev, next) {
      if (next.hasValue && next.value != null) {
        _fadeController.forward(from: 0);
      }
    });

    // Back online: replace the offline analysis with a new one from the cloud
    ref.listen<SyncState>(syncProvider, (previous, next) {
      final shown = ref.read(aiRecommendationsProvider).valueOrNull;
      if (next.status == SyncStatus.success &&
          previous?.status != SyncStatus.success &&
          shown != null &&
          shown.source != AnalysisSource.cloud) {
        _loadRecommendations();
      }
    });

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      body: Stack(
        children: [
          Column(
            children: [
              Expanded(
                child: CustomScrollView(
                  slivers: [
                    _buildSliverAppBar(syncState),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
                        child: _buildDateRangeSelector(),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: recommendationsState.when(
                        loading: () => _buildLoadingState(),
                        error: (error, _) => _buildErrorState(error),
                        data: (result) {
                          if (result == null) return _buildLoadingState();
                          return _buildRecommendationsContent(result);
                        },
                      ),
                    ),
                    const SliverToBoxAdapter(child: SizedBox(height: 32)),
                  ],
                ),
              ),
              _buildBottomNavigation(),
            ],
          ),
          _buildSyncStatusIndicator(syncState),
        ],
      ),
    );
  }

  Widget _buildSyncStatusIndicator(SyncState sync) {
    if (sync.status == SyncStatus.idle) return const SizedBox.shrink();
    final color = switch (sync.status) {
      SyncStatus.syncing => const Color(0xFF3B82F6),
      SyncStatus.success => const Color(0xFF10B981),
      SyncStatus.error => const Color(0xFFEF4444),
      _ => Colors.grey,
    };
    final msg = switch (sync.status) {
      SyncStatus.syncing => 'Syncing...',
      SyncStatus.success => 'Synced ${sync.syncedRecordsCount} items',
      SyncStatus.error => 'Sync failed',
      _ => '',
    };
    return Positioned(
      top: MediaQuery.of(context).padding.top + 8,
      right: 16,
      child: SafeArea(
        child: Material(
          color: color,
          borderRadius: BorderRadius.circular(20),
          elevation: 4,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Text(
              msg,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBottomNavigation() => Container(
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 20,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: AppBottomNavigationBar(
          selectedIndex: _selectedIndex,
          onTap: _onTabTapped,
        ),
      );

  Widget _buildSliverAppBar(SyncState syncState) => SliverAppBar(
        expandedHeight: 200,
        pinned: true,
        stretch: true,
        elevation: 0,
        backgroundColor: const Color(0xFF4CAF50),
        foregroundColor: Colors.white,
        flexibleSpace: FlexibleSpaceBar(
          background: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [Color(0xFF4CAF50), Color(0xFF8BC34A)],
              ),
            ),
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: const Icon(
                            Icons.auto_awesome,
                            color: Colors.white,
                            size: 28,
                          ),
                        ),
                        const SizedBox(width: 14),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'DiaCare AI Coach',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'ADA/WHO-grounded diabetes insights',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                syncState.isOnline ? Icons.wifi : Icons.wifi_off,
                                size: 12,
                                color: Colors.white,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                syncState.isOnline ? 'Online' : 'Offline',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (syncState.lastSyncTime != null) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              'Synced ${_timeFormat.format(syncState.lastSyncTime!)}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        actions: [
          const ProfileIcon(),
          IconButton(
            icon: const Icon(Icons.sync_alt, size: 22),
            onPressed: () {
              final user = ref.read(authProvider);
              if (user?.id != null) {
                ref.read(syncProvider.notifier).manualSync(user!.id!);
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded, size: 22),
            onPressed: () => _loadRecommendations(force: true),
          ),
        ],
      );

  Widget _buildLoadingState() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
        child: Column(
          children: [
            _buildShimmerCard(height: 150, borderRadius: 20),
            const SizedBox(height: 16),
            _buildShimmerCard(height: 120, borderRadius: 18),
            const SizedBox(height: 24),
            Center(
              child: Lottie.asset(
                'assets/lotties/Happy_Face_Loading.json',
                width: 120,
                height: 120,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Analyzing your health data...',
              style: TextStyle(
                fontSize: 16,
                color: Color(0xFF334155),
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );

  Widget _buildShimmerCard({
    required double height,
    required double borderRadius,
  }) {
    return Shimmer.fromColors(
      baseColor: const Color(0xFFE2E8F0),
      highlightColor: const Color(0xFFF1F5F9),
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(borderRadius),
        ),
      ),
    );
  }

  Widget _buildErrorState(Object error) {
    final aiError = error is AiServiceException
        ? error
        : AiServiceException.fromError(error);
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          children: [
            const Icon(Icons.error_outline, size: 60, color: Color(0xFFEF4444)),
            const SizedBox(height: 16),
            const Text(
              'Unable to Load Insights',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              aiError.userMessage,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, color: Color(0xFF64748B)),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: () => _loadRecommendations(force: true),
              icon: const Icon(Icons.refresh),
              label: const Text('Retry Analysis'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2E7D32),
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRecommendationsContent(AiAnalysisResult result) {
    if (result.insufficientData) {
      return _buildNoDataState(result);
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (result.redFlags.isNotEmpty) ...[
            _buildRedFlagBanner(result.redFlags),
            const SizedBox(height: 16),
          ],
          _buildSourceNote(result),
          const SizedBox(height: 12),
          _buildCdriHeroCard(result),
          const SizedBox(height: 18),
          _buildCategoryTabs(),
          const SizedBox(height: 18),
          _buildCategorizedContent(result),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline, size: 18, color: Color(0xFF64748B)),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Informational self-management coaching only — not a medical diagnosis or substitute for professional clinical care. Consult your healthcare provider for medication or urgent health decisions.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Color(0xFF64748B),
                      height: 1.4,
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

  /// Tells the user where this analysis was made, and how recent it is.
  Widget _buildSourceNote(AiAnalysisResult result) {
    final when = result.analyzedAt == null
        ? ''
        : '${_dateFormat.format(result.analyzedAt!)}, ${_timeFormat.format(result.analyzedAt!)}';
    final (icon, text) = switch (result.source) {
      AnalysisSource.cloud => (
          Icons.cloud_done_outlined,
          result.missingReadings
              ? 'Cloud analysis, $when. Some readings on this phone are not in the cloud yet, '
                  'so they are not included.'
              : 'Cloud analysis, $when. Saved on this phone for offline use.',
        ),
      AnalysisSource.storedCloud => (
          Icons.cloud_download_outlined,
          'Saved cloud analysis from $when, for '
              '${_dateFormat.format(result.startDate!)} to ${_dateFormat.format(result.endDate!)}. '
              'It includes all your readings.',
        ),
      AnalysisSource.phone => (
          Icons.phone_android,
          'Worked out on this phone from all your readings. '
              'The cloud analysis will replace it when you are online.',
        ),
    };
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: const Color(0xFF64748B)),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(fontSize: 12, color: Color(0xFF64748B), height: 1.35),
          ),
        ),
      ],
    );
  }

  Widget _buildRedFlagBanner(List<String> redFlags) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFEBEE),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFEF5350), width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.warning_rounded, color: Color(0xFFC62828), size: 22),
              SizedBox(width: 8),
              Text(
                'Clinical Safety Alerts',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFFB71C1C),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ...redFlags.map(
            (f) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '• $f',
                style: const TextStyle(
                  fontSize: 13,
                  color: Color(0xFF7F1D1D),
                  height: 1.4,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNoDataState(AiAnalysisResult result) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: const Color(0xFF4CAF50).withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.folder_open_rounded,
                size: 56,
                color: Color(0xFF4CAF50),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'No Core Vitals in Selected Period',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Color(0xFF1E293B),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              result.summary ??
                  'Try selecting a wider date range above (30D or 90D) or log a new blood glucose or blood pressure reading.',
              style: const TextStyle(
                fontSize: 13,
                color: Color(0xFF64748B),
                height: 1.5,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () =>
                        Navigator.pushNamed(context, '/BloodSugarEntry'),
                    icon: const Icon(Icons.water_drop, size: 18),
                    label: const Text('Log Glucose'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF4CAF50),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        Navigator.pushNamed(context, '/BloodPressureEntry'),
                    icon: const Icon(Icons.monitor_heart, size: 18),
                    label: const Text('Log BP'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF2E7D32),
                      side: const BorderSide(color: Color(0xFF2E7D32)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDateRangeSelector() => Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981).withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.date_range,
                      color: Color(0xFF10B981),
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Analysis Period',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          _currentRangeLabel,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: DateRangePreset.values.map((preset) {
                    final isSelected = _selectedPreset == preset;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Material(
                        color: isSelected
                            ? const Color(0xFF10B981)
                            : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          onTap: () => _handlePresetChange(preset),
                          borderRadius: BorderRadius.circular(12),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _getPresetIcon(preset),
                                  size: 14,
                                  color: isSelected
                                      ? Colors.white
                                      : const Color(0xFF475569),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  _getPresetLabel(preset),
                                  style: TextStyle(
                                    color: isSelected
                                        ? Colors.white
                                        : const Color(0xFF334155),
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ),
      );

  Widget _buildCdriHeroCard(AiAnalysisResult result) {
    final controlScore = result.effectiveControlScore;
    final cdriScore = result.cdriScore;
    final risk = result.riskClassification ?? 'Moderate';
    final factors = result.contributingFactors;
    final confidence = result.confidence;
    final summary = result.summary;

    final Color riskColor;
    switch (risk.toLowerCase()) {
      case 'low':
        riskColor = const Color(0xFF10B981);
        break;
      case 'moderate':
        riskColor = const Color(0xFFF59E0B);
        break;
      case 'high':
        riskColor = const Color(0xFFEF4444);
        break;
      default:
        riskColor = const Color(0xFF64748B);
    }

    return FadeTransition(
      opacity: CurvedAnimation(parent: _fadeController, curve: Curves.easeOut),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [riskColor.withValues(alpha: 0.10), Colors.white],
          ),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: riskColor.withValues(alpha: 0.20), width: 1.2),
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (controlScore != null)
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            result.ratingLabel ?? 'Diabetes Control Score',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF64748B),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          RichText(
                            text: TextSpan(
                              children: [
                                TextSpan(
                                  text: '$controlScore',
                                  style: TextStyle(
                                    fontSize: 48,
                                    fontWeight: FontWeight.w900,
                                    color: riskColor,
                                    letterSpacing: -1.5,
                                    height: 1,
                                  ),
                                ),
                                const TextSpan(
                                  text: ' / 100',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF94A3B8),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          _buildProgressBar(controlScore.toDouble(), riskColor),
                          if (cdriScore != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              'CDRI Risk Index: ${cdriScore.toStringAsFixed(2)} (0.0 = low, 1.0 = high)',
                              style: const TextStyle(
                                fontSize: 11,
                                color: Color(0xFF64748B),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: riskColor.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: riskColor.withValues(alpha: 0.35)),
                        ),
                        child: Column(
                          children: [
                            Text(
                              'CLINICAL RISK',
                              style: TextStyle(
                                fontSize: 9,
                                color: riskColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              risk.toUpperCase(),
                              style: TextStyle(
                                fontSize: 14,
                                color: riskColor,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (result.advisoryMlRiskLevel != null) ...[
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            'ML Advisory: ${result.advisoryMlRiskLevel}',
                            style: const TextStyle(
                              fontSize: 10,
                              color: Color(0xFF475569),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
              if (summary != null && summary.isNotEmpty) ...[
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Text(
                    summary,
                    style: const TextStyle(
                      fontSize: 13.5,
                      height: 1.55,
                      color: Color(0xFF334155),
                    ),
                  ),
                ),
              ],
              if (result.basis != null) ...[
                const SizedBox(height: 12),
                ScoreBasisPanel(basis: result.basis!),
              ],
              if (factors.isNotEmpty) ...[
                const SizedBox(height: 14),
                const Text(
                  'Key Contributing Factors',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF334155),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: factors
                      .map(
                        (f) => Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: riskColor.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: riskColor.withValues(alpha: 0.2)),
                          ),
                          child: Text(
                            f,
                            style: TextStyle(
                              fontSize: 12,
                              color: riskColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ],
              if (confidence.hasContent) ...[
                const SizedBox(height: 14),
                GestureDetector(
                  onTap: () => setState(
                    () => _showConfidenceDetails = !_showConfidenceDetails,
                  ),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.verified_outlined,
                          size: 16,
                          color: Color(0xFF64748B),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Confidence: ${confidence.level ?? 'Moderate'} (${result.provider})',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF475569),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Icon(
                          _showConfidenceDetails
                              ? Icons.keyboard_arrow_up
                              : Icons.keyboard_arrow_down,
                          size: 18,
                          color: const Color(0xFF64748B),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_showConfidenceDetails) ...[
                  const SizedBox(height: 8),
                  if (confidence.reason != null)
                    Text(
                      '• ${confidence.reason!}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  if (confidence.dataGaps != null &&
                      confidence.dataGaps!.isNotEmpty)
                    ...confidence.dataGaps!.map(
                      (g) => Padding(
                        padding: const EdgeInsets.only(left: 8, top: 2),
                        child: Text(
                          '- Data gap: $g',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF92400E),
                          ),
                        ),
                      ),
                    ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProgressBar(double score, Color color) {
    final clamped = score.clamp(0.0, 100.0) / 100.0;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: LinearProgressIndicator(
        minHeight: 8,
        value: clamped,
        backgroundColor: const Color(0xFFE2E8F0),
        valueColor: AlwaysStoppedAnimation(color),
      ),
    );
  }

  Widget _buildCategoryTabs() {
    final cats = [
      (RecommendationCategory.all, 'All', Icons.stars_rounded, const Color(0xFF10B981)),
      (RecommendationCategory.vitalSigns, 'Vitals', Icons.monitor_heart_outlined, const Color(0xFFDC2626)),
      (RecommendationCategory.bloodSugar, 'Sugar', Icons.bloodtype_outlined, const Color(0xFF7C3AED)),
      (RecommendationCategory.diet, 'Diet', Icons.restaurant_outlined, const Color(0xFFF59E0B)),
      (RecommendationCategory.exercise, 'Fitness', Icons.fitness_center_outlined, const Color(0xFF8B5CF6)),
      (RecommendationCategory.medication, 'Meds', Icons.medication_outlined, const Color(0xFF2563EB)),
      (RecommendationCategory.symptoms, 'Symptoms', Icons.healing_outlined, const Color(0xFF0EA5E9)),
      (RecommendationCategory.complications, 'Risks', Icons.warning_amber_rounded, const Color(0xFFEF4444)),
      (RecommendationCategory.actionSteps, 'To Do', Icons.checklist_rtl, const Color(0xFF0891B2)),
    ];
    return SizedBox(
      height: 92,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: cats.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (ctx, i) {
          final cat = cats[i];
          final isSel = _selectedCategory == cat.$1;
          return GestureDetector(
            onTap: () => setState(() => _selectedCategory = cat.$1),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 80,
              decoration: BoxDecoration(
                color: isSel ? cat.$4 : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isSel ? cat.$4 : const Color(0xFFE2E8F0),
                ),
              ),
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(cat.$3, color: isSel ? Colors.white : cat.$4, size: 22),
                  const SizedBox(height: 6),
                  Text(
                    cat.$2,
                    style: TextStyle(
                      fontSize: 11,
                      color: isSel ? Colors.white : const Color(0xFF334155),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  bool _matchesCategory(String key, String title, String content) {
    final category = _selectedCategory;
    if (category == RecommendationCategory.all) return true;
    final text = '$title\n$content'.toLowerCase();
    switch (category) {
      case RecommendationCategory.bloodSugar:
        return key == 'vitals_bloodsugar' ||
            text.contains('glucose') ||
            text.contains('hba1c') ||
            text.contains('blood sugar');
      case RecommendationCategory.vitalSigns:
        return key.startsWith('vitals') ||
            text.contains('pressure') ||
            text.contains('bmi');
      case RecommendationCategory.diet:
        return key == 'diet' || text.contains('diet') || text.contains('meal');
      case RecommendationCategory.medication:
        return key == 'medication' ||
            text.contains('medication') ||
            text.contains('adherence');
      case RecommendationCategory.exercise:
        return key == 'exercise' ||
            text.contains('exercise') ||
            text.contains('activity');
      case RecommendationCategory.symptoms:
        return key == 'symptoms' || text.contains('symptom');
      case RecommendationCategory.complications:
        return key == 'complications' ||
            text.contains('complication') ||
            text.contains('cardio') ||
            text.contains('retinopathy');
      case RecommendationCategory.behaviors:
        return key == 'behaviors';
      case RecommendationCategory.actionSteps:
        return key == 'actions';
      default:
        return true;
    }
  }

  Color _colorForVitalStatus(String status) {
    switch (status.trim().toLowerCase()) {
      case 'good':
        return const Color(0xFF10B981);
      case 'elevated':
        return const Color(0xFFF59E0B);
      case 'low':
      case 'high':
      case 'poor':
      case 'critical':
        return const Color(0xFFEF4444);
      default:
        return const Color(0xFF64748B);
    }
  }

  Widget _buildCategorizedContent(AiAnalysisResult r) {
    final cards = <_RecCard>[];

    if (r.selfManagement != null) {
      for (final v in r.selfManagement!.vitalSigns) {
        final lowerMetric = v.metric.toLowerCase();
        final isSugar = lowerMetric.contains('sugar') ||
            lowerMetric.contains('glucose') ||
            lowerMetric.contains('hba1c');
        final key = isSugar ? 'vitals_bloodsugar' : 'vitals';
        final color = _colorForVitalStatus(v.status);
        final isUrgent =
            v.status.toLowerCase() == 'critical' || v.status.toLowerCase() == 'low';
        cards.add(_RecCard(
          key,
          v.metric,
          '${v.valueLabel}\n${v.guidance}'.trim(),
          Icons.monitor_heart,
          color,
          priority: isUrgent ? -1 : (color == const Color(0xFFEF4444) ? 0 : 1),
          alert: isUrgent,
          statusBadge: v.status,
        ));
      }

      for (final b in r.selfManagement!.behaviors) {
        final st = b.status.toLowerCase();
        final color = st == 'good'
            ? const Color(0xFF10B981)
            : st == 'notapplicable'
                ? const Color(0xFF64748B)
                : const Color(0xFFF59E0B);
        final icon = switch (b.area.toLowerCase()) {
          'diet' => Icons.restaurant,
          'exercise' => Icons.fitness_center,
          'medicationadherence' => Icons.medication,
          _ => Icons.auto_fix_high,
        };
        final catKey = switch (b.area.toLowerCase()) {
          'diet' => 'diet',
          'exercise' => 'exercise',
          'medicationadherence' => 'medication',
          _ => 'behaviors',
        };
        cards.add(_RecCard(
          catKey,
          _titleForArea(b.area),
          b.guidance,
          icon,
          color,
          priority: st == 'good' ? 2 : (st == 'notapplicable' ? 3 : 1),
          statusBadge: r.basis?.learningHabit(b.area) != null
              ? 'Learning'
              : (st == 'notapplicable' ? 'N/A' : b.status),
        ));
      }
    }

    if (r.symptomAnalysis != null) {
      for (final s in r.symptomAnalysis!.symptoms) {
        final st = s.status.toLowerCase();
        final color = st == 'urgent'
            ? const Color(0xFFEF4444)
            : st == 'concerning'
                ? const Color(0xFFF59E0B)
                : const Color(0xFF10B981);
        cards.add(_RecCard(
          'symptoms',
          s.symptom,
          s.guidance,
          Icons.healing,
          color,
          priority: st == 'urgent' ? -1 : 1,
          alert: st == 'urgent',
          linkedTo: s.linkedBehavior,
          statusBadge: s.status,
        ));
      }

      for (final c in r.symptomAnalysis!.complicationPredictions) {
        final color = switch (c.riskLevel.toLowerCase()) {
          'low' => const Color(0xFF10B981),
          'moderate' => const Color(0xFFF59E0B),
          'high' => const Color(0xFFEF4444),
          _ => const Color(0xFF64748B),
        };
        cards.add(_RecCard(
          'complications',
          '${c.area[0].toUpperCase()}${c.area.substring(1)} Risk',
          c.insight,
          Icons.warning_amber,
          color,
          priority: color == const Color(0xFFEF4444) ? 0 : 1,
          alert: c.requiresClinicianReview,
          statusBadge: c.riskLevel,
        ));
      }
    }

    if (r.recommendations.isNotEmpty) {
      cards.add(_RecCard(
        'actions',
        'Actionable Next Steps',
        r.recommendations.map((e) => '- $e').join('\n'),
        Icons.checklist_rtl,
        const Color(0xFF0891B2),
        priority: 2,
      ));
    }

    final filtered = cards
        .where((c) => _matchesCategory(c.key, c.title, c.content))
        .toList()
      ..sort((a, b) => a.priority.compareTo(b.priority));

    if (filtered.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            'No insights in this category for the selected period.',
            style: TextStyle(color: Colors.grey[600]),
          ),
        ),
      );
    }

    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: filtered.length,
      separatorBuilder: (_, _) => const SizedBox(height: 14),
      itemBuilder: (ctx, i) => _buildCard(filtered[i]),
    );
  }

  String _titleForArea(String area) {
    final a = area.toLowerCase();
    if (a.contains('diet')) return 'Diet & Nutrition';
    if (a.contains('exercise') || a.contains('physical')) {
      return 'Exercise & Activity';
    }
    if (a.contains('medication') || a.contains('adherence')) {
      return 'Medication Adherence';
    }
    return 'Lifestyle Habits';
  }

  Widget _buildCard(_RecCard card) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [card.color.withValues(alpha: 0.10), Colors.white],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: card.color.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(card.icon, color: card.color, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        card.title,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: card.color,
                        ),
                      ),
                      if (card.statusBadge != null) ...[
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: card.color.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            card.statusBadge!.toUpperCase(),
                            style: TextStyle(
                              fontSize: 10,
                              color: card.color,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (card.alert == true)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEE2E2),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.medical_services,
                          size: 13,
                          color: Color(0xFFB91C1C),
                        ),
                        SizedBox(width: 4),
                        Text(
                          'See Doctor',
                          style: TextStyle(
                            fontSize: 10,
                            color: Color(0xFFB91C1C),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                IconButton(
                  tooltip: 'Copy tip',
                  icon: const Icon(
                    Icons.copy_outlined,
                    size: 18,
                    color: Color(0xFF64748B),
                  ),
                  onPressed: () {
                    Clipboard.setData(
                      ClipboardData(text: '${card.title}\n${card.content}'),
                    );
                    showErrorSnackBar(
                      context,
                      'Copied "${card.title}" to clipboard.',
                      Icons.check_circle,
                      const Color(0xFF2E7D32),
                    );
                  },
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: _buildFormattedContent(card.content, card.color),
          ),
        ],
      ),
    );
  }

  Widget _buildFormattedContent(String text, Color color) {
    final lines =
        text.split('\n').where((line) => line.trim().isNotEmpty).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: lines.map((raw) {
        final line = raw.trim();
        if (line.startsWith('-') || line.startsWith('•')) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 7, right: 10),
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                Expanded(
                  child: Text(
                    line.substring(1).trim(),
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: Color(0xFF334155),
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(
            line,
            style: const TextStyle(
              fontSize: 13.5,
              color: Color(0xFF334155),
              height: 1.5,
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _RecCard {
  final String key;
  final String title;
  final String content;
  final IconData icon;
  final Color color;
  final int priority;
  final bool? alert;
  final String? statusBadge;
  final String? linkedTo;
  _RecCard(
    this.key,
    this.title,
    this.content,
    this.icon,
    this.color, {
    this.priority = 1,
    this.alert,
    this.statusBadge,
    this.linkedTo,
  });
}
