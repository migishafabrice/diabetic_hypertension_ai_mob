import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lottie/lottie.dart';
import 'package:intl/intl.dart';
import 'package:shimmer/shimmer.dart';
import '../models/ai_analysis_models.dart';
import '../provider/aiProvider.dart';
import '../provider/authProvider.dart';
import '../provider/syncProvider.dart';
import '../services/ai_exceptions.dart';
import '../widgets/profile_icon.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/components.dart';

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
      duration: const Duration(milliseconds: 900),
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

  (DateTime, DateTime) _resolvePresetDates(DateRangePreset preset,
      {DateTime? customStart, DateTime? customEnd}) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    switch (preset) {
      case DateRangePreset.last7:
        final start = today.subtract(const Duration(days: 6));
        return (start, today);
      case DateRangePreset.last30:
        final start = today.subtract(const Duration(days: 29));
        return (start, today);
      case DateRangePreset.last90:
        final start = today.subtract(const Duration(days: 89));
        return (start, today);
      case DateRangePreset.thisMonth:
        final start = DateTime(today.year, today.month, 1);
        return (start, today);
      case DateRangePreset.lastMonth:
        final start = DateTime(today.year, today.month - 1, 1);
        final end = DateTime(today.year, today.month, 0);
        return (start, end);
      case DateRangePreset.custom:
        final start =
            customStart ?? today.subtract(const Duration(days: 6));
        final end = customEnd ?? today;
        return (start, end);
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
    final dates = _resolvePresetDates(_selectedPreset,
        customStart: _customStartDate, customEnd: _customEndDate);
    return '${_dateFormat.format(dates.$1)} — ${_dateFormat.format(dates.$2)}';
  }

  Future<void> _loadRecommendations({bool force = false}) async {
    final dates = _resolvePresetDates(_selectedPreset,
        customStart: _customStartDate, customEnd: _customEndDate);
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
      await _loadRecommendations();
    } else {
      setState(() => _selectedPreset = preset);
      await _loadRecommendations();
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
      initialDateRange:
          DateTimeRange(start: initialStart, end: initialEnd),
      helpText: 'Select analysis range',
      confirmText: 'Analyze',
      cancelText: 'Cancel',
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.light(
            primary: Color(0xFF10B981),
            onPrimary: Colors.white,
            surface: Colors.white,
            onSurface: Colors.black87,
          ),
        ),
        child: child ?? const SizedBox.shrink(),
      ),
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
    final icon = switch (sync.status) {
      SyncStatus.syncing => Icons.sync_outlined,
      SyncStatus.success => Icons.check_circle_outline,
      SyncStatus.error => Icons.error_outline,
      _ => Icons.info_outline,
    };
    final msg = switch (sync.status) {
      SyncStatus.syncing =>
        'Syncing${sync.syncedRecordsCount > 0 ? ' (${sync.syncedRecordsCount})' : ''}...',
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
            padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 14, color: Colors.white),
                const SizedBox(width: 6),
                Text(msg,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w600)),
              ],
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
              color: Colors.black.withOpacity(0.04),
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
        expandedHeight: 220,
        pinned: true,
        stretch: true,
        elevation: 0,
        backgroundColor: const Color(0xFF4CAF50),
        flexibleSpace: FlexibleSpaceBar(
          stretchModes: const [
            StretchMode.zoomBackground,
            StretchMode.blurBackground
          ],
          background: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [
                  Color(0xFF4CAF50),
                  Color(0xFF8BC34A),
                ],
              ),
            ),
            child: Stack(
              children: [
                Positioned(
                  top: -60,
                  right: -40,
                  child: Container(
                    width: 220,
                    height: 220,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withOpacity(0.06),
                    ),
                  ),
                ),
                Positioned(
                  bottom: -50,
                  left: -30,
                  child: Container(
                    width: 180,
                    height: 180,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withOpacity(0.09),
                    ),
                  ),
                ),
                Positioned(
                  top: 80,
                  left: 80,
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withOpacity(0.08),
                    ),
                  ),
                ),
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.18),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: Colors.white.withOpacity(0.25),
                                ),
                              ),
                              child: const Icon(Icons.auto_awesome,
                                  color: Colors.white, size: 30),
                            ),
                            const SizedBox(width: 16),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'AI Health Coach',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 26,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.3,
                                    ),
                                  ),
                                  SizedBox(height: 4),
                                  Text(
                                    'Smart diabetes insights',
                                    style: TextStyle(
                                      color: Colors.white70,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Container(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.15),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                      syncState.isOnline
                                          ? Icons.wifi
                                          : Icons.wifi_off,
                                      size: 12,
                                      color: Colors.white),
                                  const SizedBox(width: 5),
                                  Text(
                                      syncState.isOnline
                                          ? 'Online'
                                          : 'Offline',
                                      style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600)),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (syncState.lastSyncTime != null)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.12),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  'Last sync ${_timeFormat.format(syncState.lastSyncTime!)}',
                                  style: const TextStyle(
                                      color: Colors.white, fontSize: 11),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          const ProfileIcon(),
          IconButton(
            style: IconButton.styleFrom(
                backgroundColor: Colors.white.withOpacity(0.12),
                foregroundColor: Colors.white),
            icon: const Icon(Icons.sync_alt, size: 22),
            onPressed: () {
              final user = ref.read(authProvider);
              if (user?.id != null) {
                ref.read(syncProvider.notifier).manualSync(user!.id!);
              }
            },
          ),
          IconButton(
            style: IconButton.styleFrom(
                backgroundColor: Colors.white.withOpacity(0.12),
                foregroundColor: Colors.white),
            icon: const Icon(Icons.refresh_rounded, size: 22),
            onPressed: () => _loadRecommendations(force: true),
          ),
          const SizedBox(width: 8),
        ],
      );

  Widget _buildLoadingState() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
        child: Column(
          children: [
            _buildShimmerCard(height: 140, borderRadius: 20),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                    child: _buildShimmerCard(
                        height: 48,
                        borderRadius: 14,
                        margin: const EdgeInsets.only(right: 8))),
                Expanded(
                    child: _buildShimmerCard(
                        height: 48,
                        borderRadius: 14,
                        margin: const EdgeInsets.symmetric(horizontal: 4))),
                Expanded(
                    child: _buildShimmerCard(
                        height: 48,
                        borderRadius: 14,
                        margin: const EdgeInsets.only(left: 8))),
              ],
            ),
            const SizedBox(height: 16),
            _buildShimmerCard(height: 110, borderRadius: 18),
            const SizedBox(height: 16),
            _buildShimmerCard(height: 220, borderRadius: 20),
            const SizedBox(height: 40),
            Center(
              child: Lottie.asset('assets/lotties/Happy_Face_Loading.json',
                  width: 140, height: 140),
            ),
            const SizedBox(height: 12),
            const Text(
              'Analyzing your health data...',
              style: TextStyle(
                  fontSize: 17,
                  color: Color(0xFF334155),
                  fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            const Text(
              'Generating personalized recommendations',
              style: TextStyle(fontSize: 13, color: Color(0xFF64748B)),
            ),
          ],
        ),
      );

  Widget _buildShimmerCard(
      {required double height,
      required double borderRadius,
      EdgeInsetsGeometry? margin}) {
    return Shimmer.fromColors(
      baseColor: const Color(0xFFE2E8F0),
      highlightColor: const Color(0xFFF1F5F9),
      child: Container(
        margin: margin,
        height: height,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(borderRadius),
        ),
      ),
    );
  }

  String _errorTitle(Object error) {
    final aiError = error is AiServiceException
        ? error
        : AiServiceException.fromError(error);
    switch (aiError.type) {
      case AiFailureType.quotaExceeded:
        return 'Rate Limit Reached';
      case AiFailureType.timeout:
        return 'Request Timed Out';
      case AiFailureType.authentication:
        return 'API Key Problem';
      case AiFailureType.network:
        return 'Connection Problem';
      case AiFailureType.invalidRequest:
        return 'Request Rejected';
      case AiFailureType.invalidResponse:
        return 'Could Not Read AI Response';
      case AiFailureType.modelNotFound:
        return 'Model Not Available';
      case AiFailureType.configuration:
        return 'AI Not Configured';
      case AiFailureType.unavailable:
        return 'AI Service Busy';
      case AiFailureType.unknown:
        return 'Unable to Generate Recommendations';
    }
  }

  String _resolveErrorMessage(Object error) {
    if (error is AiServiceException) return error.userMessage;
    return AiServiceException.fromError(error).userMessage;
  }

  bool _isRateLimitError(Object error) {
    if (error is AiServiceException) {
      return error.type == AiFailureType.quotaExceeded;
    }
    final lower = error.toString().toLowerCase();
    return lower.contains('429') ||
        lower.contains('rate limit') ||
        lower.contains('quota');
  }

  Widget _buildErrorState(Object error) {
    final errorMessage = _resolveErrorMessage(error);
    final title = _errorTitle(error);
    final isQuota = _isRateLimitError(error);
    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(height: 40),
          Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: (isQuota ? Colors.orange : const Color(0xFFF87171))
                  .withOpacity(0.08),
              shape: BoxShape.circle,
            ),
            child: Icon(
              isQuota ? Icons.hourglass_empty_rounded : Icons.error_outline,
              size: 72,
              color: isQuota ? Colors.orange : const Color(0xFFEF4444),
            ),
          ),
          const SizedBox(height: 28),
          Text(
            title,
            style: const TextStyle(
                fontSize: 20,
                color: Color(0xFF0F172A),
                fontWeight: FontWeight.w700),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 10),
          Text(
            errorMessage,
            style: const TextStyle(
                fontSize: 14,
                color: Color(0xFF64748B),
                height: 1.6),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 10),
          const Text(
            'All other app features remain available.',
            style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 32),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: isQuota ? null : () => _loadRecommendations(force: true),
              icon: Icon(isQuota ? Icons.hourglass_empty : Icons.refresh),
              label: Text(isQuota ? 'Wait and try later' : 'Retry Analysis'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                    horizontal: 32, vertical: 15),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
                elevation: 2,
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () {
                final user = ref.read(authProvider);
                if (user?.id != null) {
                  ref.read(syncProvider.notifier).manualSync(user!.id!);
                }
              },
              icon: const Icon(Icons.sync_alt),
              label: const Text('Sync Data First'),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF10B981),
                side: const BorderSide(color: Color(0xFF10B981)),
                padding: const EdgeInsets.symmetric(
                    horizontal: 32, vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecommendationsContent(AiAnalysisResult result) {
    final bool isEmptyData = (result.cdriScore == null &&
        result.riskClassification == null &&
        result.selfManagement == null &&
        result.symptomAnalysis == null &&
        (result.recommendations.isEmpty ||
            result.summary == null ||
            result.summary!.trim().isEmpty ||
            result.summary!.toLowerCase().contains('no health data') ||
            result.summary!.toLowerCase().contains('no health logs')));

    if (isEmptyData) {
      return _buildNoDataState();
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildDateRangeSelector(),
          const SizedBox(height: 18),
          if (result.cdriScore != null || result.riskClassification != null)
            _buildCdriHeroCard(result),
          const SizedBox(height: 18),
          _buildCategoryTabs(),
          const SizedBox(height: 18),
          _buildCategorizedContent(result),
        ],
      ),
    );
  }

  Widget _buildNoDataState() {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFF4CAF50).withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.folder_open_rounded,
                size: 64,
                color: Color(0xFF4CAF50),
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'No Data Available in Database',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Color(0xFF1E293B),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            const Text(
              'There are no health records logged in your database yet. Log your blood sugar, blood pressure, food intake, physical activity, or symptoms to generate AI recommendations.',
              style: TextStyle(
                fontSize: 14,
                color: Color(0xFF64748B),
                height: 1.5,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.pushNamed(context, '/DataEntry');
                },
                icon: const Icon(Icons.add_circle_outline, color: Colors.white),
                label: const Text(
                  'Add Health Record',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF4CAF50),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 2,
                ),
              ),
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
              color: Colors.black.withOpacity(0.03),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981).withOpacity(0.08),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.date_range,
                        color: Color(0xFF10B981), size: 22),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Analysis Period',
                          style: TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w700),
                        ),
                        SizedBox(height: 2),
                      ],
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => _loadRecommendations(force: true),
                    icon: const Icon(Icons.refresh,
                        size: 15, color: Color(0xFF10B981)),
                    label: const Text(
                      'Refresh',
                      style: TextStyle(
                          color: Color(0xFF10B981),
                          fontWeight: FontWeight.w700,
                          fontSize: 13),
                    ),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 8),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                        side: BorderSide(
                            color: const Color(0xFF10B981).withOpacity(0.3)),
                      ),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(left: 46, bottom: 14),
                child: Text(
                  _currentRangeLabel,
                  style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF64748B),
                      fontWeight: FontWeight.w600),
                ),
              ),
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
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          onTap: () => _handlePresetChange(preset),
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 12),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isSelected
                                    ? const Color(0xFF10B981)
                                    : const Color(0xFFE2E8F0),
                                width: 1.2,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(_getPresetIcon(preset),
                                    size: 15,
                                    color: isSelected
                                        ? Colors.white
                                        : const Color(0xFF475569)),
                                const SizedBox(width: 6),
                                Text(
                                  _getPresetLabel(preset),
                                  style: TextStyle(
                                    color: isSelected
                                        ? Colors.white
                                        : const Color(0xFF334155),
                                    fontWeight: isSelected
                                        ? FontWeight.w700
                                        : FontWeight.w600,
                                    fontSize: 13,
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
    final cdriScore = result.cdriScore;
    final risk = result.riskClassification;
    final factors = result.contributingFactors;
    final confidence = result.confidence;
    final summary = result.categorizedInsights.summary;

    Color riskColor;
    String riskEmoji;
    switch ((risk ?? 'low').toLowerCase()) {
      case 'low':
        riskColor = const Color(0xFF10B981);
        riskEmoji = '✅';
        break;
      case 'moderate':
        riskColor = const Color(0xFFF59E0B);
        riskEmoji = '⚠️';
        break;
      case 'high':
        riskColor = const Color(0xFFEF4444);
        riskEmoji = '🚨';
        break;
      default:
        riskColor = const Color(0xFF10B981);
        riskEmoji = '✅';
    }

    return FadeTransition(
      opacity: CurvedAnimation(parent: _fadeController, curve: Curves.easeOut),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              riskColor.withOpacity(0.10),
              Colors.white,
            ],
          ),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: riskColor.withOpacity(0.18), width: 1.2),
          boxShadow: [
            BoxShadow(
                color: riskColor.withOpacity(0.06),
                blurRadius: 24,
                offset: const Offset(0, 8)),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (cdriScore != null)
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(riskEmoji, style: const TextStyle(fontSize: 20)),
                              const SizedBox(width: 8),
                              const Text(
                                'Health Score',
                                style: TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF64748B),
                                    fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          RichText(
                            text: TextSpan(
                              children: [
                                TextSpan(
                                  text: cdriScore.toStringAsFixed(
                                      cdriScore.truncateToDouble() == cdriScore ? 0 : 1),
                                  style: TextStyle(
                                      fontSize: 52,
                                      fontWeight: FontWeight.w900,
                                      color: riskColor,
                                      letterSpacing: -1.5,
                                      height: 1),
                                ),
                                const TextSpan(
                                  text: ' / 100',
                                  style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF94A3B8)),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 6),
                          _buildProgressBar(cdriScore, riskColor),
                        ],
                      ),
                    ),
                  if (risk != null) ...[
                    const SizedBox(width: 16),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: riskColor.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                            color: riskColor.withOpacity(0.35)),
                      ),
                      child: Column(
                        children: [
                          Text(
                            'Risk',
                            style: TextStyle(
                                fontSize: 10,
                                color: riskColor,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.4),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            risk.toUpperCase(),
                            style: TextStyle(
                                fontSize: 15,
                                color: riskColor,
                                fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
              if (summary != null && summary.isNotEmpty) ...[
                const SizedBox(height: 18),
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
                        fontSize: 14,
                        height: 1.6,
                        color: Color(0xFF334155),
                        fontWeight: FontWeight.w500),
                  ),
                ),
              ],
              if (factors.isNotEmpty) ...[
                const SizedBox(height: 16),
                const Text(
                  'Key contributing factors',
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF334155)),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: factors
                      .map((f) => Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 7),
                            decoration: BoxDecoration(
                              color: riskColor.withOpacity(0.08),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                  color: riskColor.withOpacity(0.2)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.circle,
                                    size: 7, color: riskColor),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    f,
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: riskColor,
                                        fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ],
                            ),
                          ))
                      .toList(),
                ),
              ],
              if (confidence.hasContent) ...[
                const SizedBox(height: 14),
                GestureDetector(
                  onTap: () => setState(
                      () => _showConfidenceDetails = !_showConfidenceDetails),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.bolt_outlined,
                            size: 16, color: Color(0xFF64748B)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Confidence: ${confidence.level ?? "Moderate"}',
                            style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFF475569),
                                fontWeight: FontWeight.w600),
                          ),
                        ),
                        Icon(
                            _showConfidenceDetails
                                ? Icons.keyboard_arrow_up
                                : Icons.keyboard_arrow_down,
                            size: 18,
                            color: const Color(0xFF64748B)),
                      ],
                    ),
                  ),
                ),
                if (_showConfidenceDetails) ...[
                  const SizedBox(height: 10),
                  if (confidence.reason != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 8, bottom: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('• ',
                              style: TextStyle(
                                  color: Color(0xFF64748B), fontSize: 12)),
                          Expanded(
                            child: Text(
                              confidence.reason!,
                              style: const TextStyle(
                                  fontSize: 12, color: Color(0xFF64748B)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (confidence.dataGaps != null &&
                      confidence.dataGaps!.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('• ',
                              style: TextStyle(
                                  color: Color(0xFFF59E0B), fontSize: 12)),
                          const Expanded(
                            child: Text(
                              'Data gaps:',
                              style: TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFFB45309),
                                  fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ),
                    ...confidence.dataGaps!.map((g) => Padding(
                          padding: const EdgeInsets.only(left: 24, top: 2),
                          child: Text(
                            '- $g',
                            style: const TextStyle(
                                fontSize: 11, color: Color(0xFF92400E)),
                          ),
                        )),
                  ],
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
    return Stack(
      children: [
        Container(
          height: 8,
          decoration: BoxDecoration(
            color: const Color(0xFFE2E8F0),
            borderRadius: BorderRadius.circular(8),
          ),
        ),
        FractionallySizedBox(
          widthFactor: clamped,
          child: Container(
            height: 8,
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [color, color.withOpacity(0.7)]),
              borderRadius: BorderRadius.circular(8),
              boxShadow: [
                BoxShadow(color: color.withOpacity(0.4), blurRadius: 6)
              ],
            ),
          ),
        ),
      ],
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
      (RecommendationCategory.behaviors, 'Habits', Icons.auto_fix_high, const Color(0xFF059669)),
      (RecommendationCategory.actionSteps, 'To Do', Icons.checklist_rtl, const Color(0xFF0891B2)),
    ];
    return SizedBox(
      height: 110,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: cats.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (ctx, i) {
          final cat = cats[i];
          final isSel = _selectedCategory == cat.$1;
          return GestureDetector(
            onTap: () => setState(() => _selectedCategory = cat.$1),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut,
              width: 86,
              decoration: BoxDecoration(
                color: isSel ? cat.$4 : Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                    color: isSel ? cat.$4 : const Color(0xFFE2E8F0),
                    width: 1.2),
                boxShadow: isSel
                    ? [
                        BoxShadow(
                            color: cat.$4.withOpacity(0.25),
                            blurRadius: 14,
                            offset: const Offset(0, 6))
                      ]
                    : null,
              ),
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isSel
                          ? Colors.white.withOpacity(0.2)
                          : cat.$4.withOpacity(0.1),
                    ),
                    child: Icon(cat.$3,
                        color: isSel ? Colors.white : cat.$4, size: 22),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    cat.$2,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: isSel ? Colors.white : const Color(0xFF334155),
                      fontWeight: FontWeight.w700,
                    ),
                    textAlign: TextAlign.center,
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
            text.contains('blood sugar') ||
            text.contains('fasting');
      case RecommendationCategory.vitalSigns:
        return key.startsWith('vitals') ||
            text.contains('vital') ||
            text.contains('bmi') ||
            text.contains('pressure') ||
            text.contains('heart');
      case RecommendationCategory.diet:
        return key == 'diet' ||
            text.contains('diet') ||
            text.contains('nutrition') ||
            text.contains('food') ||
            text.contains('meal');
      case RecommendationCategory.medication:
        return key == 'medication' ||
            text.contains('medication') ||
            text.contains('adherence') ||
            text.contains('dosage');
      case RecommendationCategory.exercise:
        return key == 'exercise' ||
            text.contains('exercise') ||
            text.contains('activity') ||
            text.contains('physical') ||
            text.contains('walk');
      case RecommendationCategory.symptoms:
        return key == 'symptoms' ||
            text.contains('symptom') ||
            text.contains('fatigue') ||
            text.contains('thirst') ||
            text.contains('pain');
      case RecommendationCategory.complications:
        return key == 'complications' ||
            text.contains('complication') ||
            text.contains('kidney') ||
            text.contains('retinopathy') ||
            text.contains('cardio') ||
            text.contains('neuropathy');
      case RecommendationCategory.behaviors:
        return key == 'behaviors' ||
            text.contains('behavior') ||
            text.contains('habit') ||
            text.contains('lifestyle') ||
            text.contains('smoking') ||
            text.contains('alcohol');
      case RecommendationCategory.actionSteps:
        return key == 'actions' ||
            text.contains('actionable') ||
            text.contains('next step') ||
            text.contains('tip') ||
            text.contains('recommend');
      default:
        return true;
    }
  }

  Widget _buildCategorizedContent(AiAnalysisResult r) {
    final cards = <_RecCard>[];
    if (r.selfManagement != null) {
      for (var v in r.selfManagement!.vitalSigns) {
        final isSugar = (v.metric?.toLowerCase().contains('sugar') ?? false) ||
            (v.metric?.toLowerCase().contains('glucose') ?? false) ||
            (v.metric?.toLowerCase().contains('hba1c') ?? false);
        final key = isSugar ? 'vitals_bloodsugar' : 'vitals';
        final color = v.status == 'good' || v.status == 'low'
            ? const Color(0xFF10B981)
            : v.status == 'high' || v.status == 'poor'
                ? const Color(0xFFEF4444)
                : const Color(0xFFF59E0B);
        cards.add(_RecCard(
          key,
          v.metric ?? 'Vital Sign',
          '${v.valueLabel ?? ''}\n${v.guidance ?? ''}'.trim(),
          Icons.monitor_heart,
          color,
          priority: color == const Color(0xFFEF4444) ? 0 : 1,
          statusBadge: v.status,
        ));
      }
      for (var b in r.selfManagement!.behaviors) {
        final color = b.status == 'good'
            ? const Color(0xFF10B981)
            : const Color(0xFFF59E0B);
        final icon = switch ((b.area ?? '').toLowerCase()) {
          'diet' || 'nutrition' => Icons.restaurant,
          'exercise' || 'physical activity' => Icons.fitness_center,
          'medication' || 'medicationadherence' => Icons.medication,
          _ => Icons.auto_fix_high,
        };
        cards.add(_RecCard('behaviors', _titleForArea(b.area),
            b.guidance ?? '', icon, color,
            priority: color == const Color(0xFF10B981) ? 2 : 0,
            statusBadge: b.status));
      }
    }
    if (r.symptomAnalysis != null) {
      for (var s in r.symptomAnalysis!.symptoms) {
        cards.add(_RecCard(
          'symptoms',
          s.symptom ?? 'Symptom',
          s.guidance ?? '',
          Icons.healing,
          s.status == 'good' ? const Color(0xFF10B981) : const Color(0xFF0EA5E9),
          priority: s.status == 'good' ? 3 : 1,
          linkedTo: s.linkedBehavior,
          statusBadge: s.status,
        ));
      }
      for (var c in r.symptomAnalysis!.complicationPredictions) {
        final color = switch ((c.riskLevel ?? 'low').toLowerCase()) {
          'low' => const Color(0xFF10B981),
          'moderate' => const Color(0xFFF59E0B),
          'high' => const Color(0xFFEF4444),
          _ => const Color(0xFF64748B),
        };
        cards.add(_RecCard(
          'complications',
          c.area ?? 'Risk',
          c.insight ?? '',
          Icons.warning_amber,
          color,
          priority: color == const Color(0xFFEF4444) ? -1 : 1,
          alert: c.requiresClinicianReview,
          statusBadge: c.riskLevel,
        ));
      }
    }
    if (r.recommendations != null && r.recommendations!.isNotEmpty) {
      cards.add(_RecCard(
        'actions',
        'Actionable Steps',
        r.recommendations!.join('\n'),
        Icons.checklist_rtl,
        const Color(0xFF0891B2),
        priority: 2,
      ));
    }
    if (r.formattedText != null && r.formattedText!.isNotEmpty && cards.isEmpty) {
      cards.add(_RecCard('summary', 'Health Recommendations',
          r.formattedText!, Icons.lightbulb, const Color(0xFF10B981)));
    }
    final filtered = cards
        .where((c) =>
            _matchesCategory(c.key, c.title, c.content))
        .toList();
    filtered.sort((a, b) => a.priority.compareTo(b.priority));

    if (filtered.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: Column(
            children: [
              const Icon(Icons.inbox_outlined,
                  size: 60, color: Color(0xFFCBD5E1)),
              const SizedBox(height: 12),
              Text('No items in this category',
                  style: TextStyle(
                      fontSize: 15,
                      color: Colors.grey[600],
                      fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      );
    }
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: filtered.length,
      separatorBuilder: (_, __) => const SizedBox(height: 14),
      itemBuilder: (ctx, i) => _buildCard(filtered[i], i),
    );
  }

  String _titleForArea(String? area) {
    final a = (area ?? '').toLowerCase();
    if (a.contains('diet')) return 'Diet & Nutrition';
    if (a.contains('exercise') || a.contains('physical')) {
      return 'Exercise & Activity';
    }
    if (a.contains('medication') || a.contains('adherence')) {
      return 'Medication Adherence';
    }
    return 'Lifestyle Habits';
  }

  Widget _buildCard(_RecCard card, int index) {
    final delay = (index * 70).clamp(0, 600);
    final anim = Tween<double>(begin: 0, end: 1).animate(CurvedAnimation(
      parent: _fadeController,
      curve: Interval(delay / 900, 1.0, curve: Curves.easeOut),
    ));
    return AnimatedBuilder(
      animation: anim,
      builder: (ctx, child) => Transform.translate(
        offset: Offset(0, 20 * (1 - anim.value)),
        child: Opacity(opacity: anim.value, child: child),
      ),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [card.color.withOpacity(0.10), Colors.white],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: card.color.withOpacity(0.14),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(card.icon, color: card.color, size: 26),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          card.title,
                          style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: card.color,
                              letterSpacing: -0.2),
                        ),
                        const SizedBox(height: 4),
                        if (card.statusBadge != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 3),
                            decoration: BoxDecoration(
                              color: card.color.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              card.statusBadge!.toUpperCase(),
                              style: TextStyle(
                                  fontSize: 10,
                                  color: card.color,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.3),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (card.alert == true)
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEE2E2),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.medical_services,
                              size: 13, color: Color(0xFFB91C1C)),
                          SizedBox(width: 4),
                          Text(
                            'See Doctor',
                            style: TextStyle(
                                fontSize: 10,
                                color: Color(0xFFB91C1C),
                                fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
              child: _buildFormattedContent(card.content, card.color),
            ),
            if (card.linkedTo != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Related to: ${card.linkedTo}',
                    style: const TextStyle(
                        fontSize: 11, color: Color(0xFF64748B)),
                  ),
                ),
              ),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius:
                    const BorderRadius.vertical(bottom: Radius.circular(20)),
                border: const Border(
                  top: BorderSide(color: Color(0xFFF1F5F9)),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.bookmark_outline,
                        size: 18, color: Color(0xFF64748B)),
                    onPressed: () {},
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.share_outlined,
                        size: 18, color: Color(0xFF64748B)),
                    onPressed: () {},
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.check_circle_outline,
                        size: 18, color: Color(0xFF10B981)),
                    onPressed: () {},
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFormattedContent(String text, Color color) {
    final lines = text
        .split('\n')
        .where((line) => line.trim().isNotEmpty)
        .toList();
    if (lines.isEmpty) return const SizedBox.shrink();
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: lines.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, i) {
        final line = lines[i].trim();
        if (line.startsWith('-') ||
            line.startsWith('•') ||
            line.startsWith('*')) {
          final content = line.substring(1).trim();
          final isBoldAction = content.toLowerCase().startsWith('do:') ||
              content.toLowerCase().startsWith('action:');
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                margin: const EdgeInsets.only(top: 7, right: 12),
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(color: color.withOpacity(0.35), blurRadius: 3)
                  ],
                ),
              ),
              Expanded(
                child: Text(
                  content,
                  style: TextStyle(
                    fontSize: 14,
                    color: const Color(0xFF334155),
                    height: 1.55,
                    fontWeight:
                        isBoldAction ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          );
        }
        final isHeader = (line.endsWith(':') || line.endsWith('：')) &&
            line.length < 60;
        if (isHeader) {
          return Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              line,
              style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF0F172A)),
            ),
          );
        }
        if (line.length < 120 &&
            (line.contains('because') ||
                line.contains('✓') ||
                line.contains('✗'))) {
          final good = line.contains('good') ||
              line.toLowerCase().contains('maintain') ||
              line.contains('✓');
          final bad = line.contains('worse') ||
              line.toLowerCase().contains('improve') ||
              line.contains('✗');
          return Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: (good
                      ? const Color(0xFF10B981)
                      : bad
                          ? const Color(0xFFEF4444)
                          : color)
                  .withOpacity(0.07),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: (good
                        ? const Color(0xFF10B981)
                        : bad
                            ? const Color(0xFFEF4444)
                            : color)
                    .withOpacity(0.2),
              ),
            ),
            child: Text(
              line,
              style: const TextStyle(
                  fontSize: 13,
                  color: Color(0xFF334155),
                  height: 1.55,
                  fontWeight: FontWeight.w500),
            ),
          );
        }
        return Text(
          line,
          style: const TextStyle(
              fontSize: 14,
              color: Color(0xFF334155),
              height: 1.6,
              fontWeight: FontWeight.w500),
        );
      },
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
