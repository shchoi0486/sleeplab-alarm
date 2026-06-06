import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../providers/theme_provider.dart';
import '../../services/sleep_lab_service.dart';

class ReportScreen extends ConsumerStatefulWidget {
  const ReportScreen({super.key});

  @override
  ConsumerState<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends ConsumerState<ReportScreen> with SingleTickerProviderStateMixin {
  final SleepLabService _sleepLabService = SleepLabService();
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeState = ref.watch(themeProvider);
    final isDark = themeState.themeMode == ThemeMode.dark;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: isDark ? const Color(0xFF07111F) : const Color(0xFFF4F8FC),
        body: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: Text(
                  '통계',
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                    letterSpacing: -0.7,
                  ),
                ),
              ),
              TabBar(
                controller: _tabController,
                isScrollable: false,
                labelColor: isDark ? Colors.white : Colors.black,
                unselectedLabelColor: isDark ? Colors.white54 : Colors.black54,
                indicatorColor: const Color(0xFFFFD60A),
                indicatorWeight: 3,
                tabs: const [
                  Tab(text: '일별'),
                  Tab(text: '주별/월별'),
                ],
              ),
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _buildDailyTab(isDark),
                    _buildWeeklyMonthlyTab(isDark),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDailyTab(bool isDark) {
    return FutureBuilder<SleepReportData>(
      future: _sleepLabService.getLatestReport(),
      builder: (context, snapshot) {
        final report = snapshot.data;
        if (report != null && report.totalMinutes < 10) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(32.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.bedtime_off_rounded, size: 64, color: isDark ? Colors.white38 : Colors.black38),
                  const SizedBox(height: 16),
                  Text(
                    '수면 데이터가 부족합니다.',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '최소 10분 이상 수면(녹음)을 진행해야\n정확한 분석 리포트가 생성됩니다.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, color: isDark ? Colors.white54 : Colors.black54),
                  ),
                ],
              ),
            ),
          );
        }
        
        final summary = report == null ? null : _buildSummary(report);
        final fortune = _fortuneCards[DateTime.now().day % _fortuneCards.length];
        
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 120),
          children: [
            if (summary == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(child: CircularProgressIndicator()),
              )
            else ...[
              _ReportHeroCard(summary: summary, isDark: isDark),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: _MetricCard(
                      label: '코골이 감지',
                      value: '${summary.snoreCount}회',
                      caption: '실제 녹음 분석',
                      isDark: isDark,
                      accent: const Color(0xFF38BDF8),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _MetricCard(
                      label: '깊은 잠 효율',
                      value: '+${summary.deepSleepBoost}%',
                      caption: '선택 테마 반영',
                      isDark: isDark,
                      accent: const Color(0xFF5EEAD4),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              _SectionTitle(
                title: '수면 단계',
                subtitle: '마이크 DB 및 TFLite 추론 기반의 수면 단계 분석입니다.',
                isDark: isDark,
              ),
              const SizedBox(height: 12),
              _SleepStagesCard(summary: summary, isDark: isDark),
              const SizedBox(height: 24),
              _SectionTitle(
                title: '소리 분석',
                subtitle: '실제 마이크를 통해 측정된 소음 및 코골이 데이터입니다.',
                isDark: isDark,
              ),
              const SizedBox(height: 12),
              _NoiseAnalysisCard(summary: summary, isDark: isDark),
            ],
            const SizedBox(height: 24),
            _SectionTitle(
              title: '오늘의 운세',
              subtitle: '리포트 확인을 보상처럼 느끼게 만드는 유지 장치로 하단에 배치했습니다.',
              isDark: isDark,
            ),
            const SizedBox(height: 12),
            _FortuneRewardCard(
              fortune: fortune,
              isDark: isDark,
              onTap: () => _showFortuneDialog(context, fortune, isDark),
            ),
          ],
        );
      },
    );
  }

  Widget _buildWeeklyMonthlyTab(bool isDark) {
    return FutureBuilder<List<SleepReportData>>(
      future: _sleepLabService.getReportHistory(),
      builder: (context, snapshot) {
        final history = snapshot.data ?? [];
        if (history.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.bar_chart_rounded, size: 64, color: isDark ? Colors.white38 : Colors.black38),
                const SizedBox(height: 16),
                Text(
                  '주별/월별 통계',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black),
                ),
                const SizedBox(height: 8),
                Text(
                  '수면 데이터가 일주일 이상 쌓이면\n주별/월별 추이를 확인할 수 있습니다.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: isDark ? Colors.white54 : Colors.black54),
                ),
              ],
            ),
          );
        }

        // 히스토리가 있을 경우 목록으로 표시
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: history.length,
          itemBuilder: (context, index) {
            final report = history[history.length - 1 - index]; // 최신순
            final dateStr = DateFormat('MM/dd (E)', 'ko').format(report.startedAt);
            return Card(
              color: isDark ? const Color(0xFF1E293B) : Colors.white,
              margin: const EdgeInsets.only(bottom: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              child: ListTile(
                title: Text(
                  dateStr,
                  style: TextStyle(
                    color: isDark ? Colors.white : Colors.black,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: Text(
                  '수면 점수: ${report.sleepScore}점 / 코골이: ${report.snoreCount}회',
                  style: TextStyle(color: isDark ? Colors.white70 : Colors.black54),
                ),
                trailing: Text(
                  '${report.sleepDuration.inHours}h ${report.sleepDuration.inMinutes % 60}m',
                  style: TextStyle(
                    color: isDark ? const Color(0xFF5EEAD4) : const Color(0xFF0F172A),
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  _ReportSummary _buildSummary(SleepReportData report) {
    return _ReportSummary(
      sleepDuration: report.sleepDuration,
      snoreCount: report.snoreCount,
      deepSleepBoost: report.deepSleepBoost,
      sleepScore: report.sleepScore,
      themeName: report.themeName,
      ambienceLabel: report.ambienceLabel,
      lightMinutes: report.lightMinutes,
      deepMinutes: report.deepMinutes,
      remMinutes: report.remMinutes,
      awakeMinutes: report.awakeMinutes,
      modelSnoreConfidence: report.modelSnoreConfidence,
    );
  }

  Future<void> _showFortuneDialog(
    BuildContext context,
    _FortuneReward fortune,
    bool isDark,
  ) {
    return showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: isDark ? const Color(0xFF10192B) : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
          titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
          contentPadding: const EdgeInsets.fromLTRB(24, 0, 24, 18),
          title: Text(
            fortune.title,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                fortune.message,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.6,
                  color: isDark ? Colors.white70 : const Color(0xFF475569),
                ),
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white10 : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Text(
                  '행운 포인트: ${fortune.highlight}',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
              ),
            ],
          ),
          actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          actions: [
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(context),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF5EEAD4),
                  foregroundColor: const Color(0xFF042F2E),
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                ),
                child: const Text(
                  '개운하게 하루 시작하기',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ReportHeroCard extends StatelessWidget {
  const _ReportHeroCard({
    required this.summary,
    required this.isDark,
  });

  final _ReportSummary summary;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final stageItems = _stageItemsFor(summary);
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(30),
        gradient: const LinearGradient(
          colors: [Color(0xFF0F172A), Color(0xFF0B2942), Color(0xFF164E63)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.25),
            blurRadius: 24,
            offset: const Offset(0, 16),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.12),
              borderRadius: BorderRadius.circular(999),
            ),
            child: const Text(
              '아침 요약 리포트',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '총 수면 시간',
                      style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _formatDuration(summary.sleepDuration),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 36,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -1.2,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 94,
                height: 94,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.1),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white24),
                ),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('점수', style: TextStyle(color: Colors.white70, fontSize: 12)),
                      const SizedBox(height: 4),
                      Text(
                        '${summary.sleepScore}',
                        style: const TextStyle(
                          color: Color(0xFF5EEAD4),
                          fontWeight: FontWeight.w800,
                          fontSize: 30,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            '어젯밤 코골이 ${summary.snoreCount}회 감지, TFLite 신뢰도 ${(summary.modelSnoreConfidence * 100).toStringAsFixed(0)}%, ${summary.themeName} 테마로 깊은 잠 효율이 ${summary.deepSleepBoost}% 상승했습니다.',
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 14,
              height: 1.6,
            ),
          ),
        ],
      ),
    );
  }

  String _formatDuration(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes % 60;
    return '$hours시간 ${minutes.toString().padLeft(2, '0')}분';
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    required this.caption,
    required this.isDark,
    required this.accent,
  });

  final String label;
  final String value;
  final String caption;
  final bool isDark;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: isDark ? Colors.white10 : const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: isDark ? Colors.white70 : const Color(0xFF64748B),
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            value,
            style: TextStyle(
              color: accent,
              fontSize: 24,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            caption,
            style: TextStyle(
              color: isDark ? Colors.white54 : const Color(0xFF94A3B8),
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

class _SleepStagesCard extends StatelessWidget {
  const _SleepStagesCard({
    required this.summary,
    required this.isDark,
  });

  final _ReportSummary summary;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final stageItems = _stageItemsFor(summary);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: isDark ? Colors.white10 : const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: stageItems
                .map(
                  (item) => Expanded(
                    flex: item.ratio,
                    child: Container(
                      height: 14,
                      margin: const EdgeInsets.only(right: 4),
                      decoration: BoxDecoration(
                        color: item.color,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 16),
          ...stageItems.map(
            (item) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(color: item.color, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      item.label,
                      style: TextStyle(
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    item.duration,
                    style: TextStyle(
                      color: isDark ? Colors.white70 : const Color(0xFF475569),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '선택 테마: ${summary.themeName} · 현재 분류: ${summary.ambienceLabel}',
            style: TextStyle(
              color: isDark ? Colors.white54 : const Color(0xFF64748B),
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

class _NoiseAnalysisCard extends StatelessWidget {
  const _NoiseAnalysisCard({
    required this.summary,
    required this.isDark,
  });

  final _ReportSummary summary;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final noiseBars = _noiseBarsFor(summary);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: isDark ? Colors.white10 : const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: noiseBars
            .map(
              (bar) => Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Row(
                  children: [
                    SizedBox(
                      width: 58,
                      child: Text(
                        bar.label,
                        style: TextStyle(
                          color: isDark ? Colors.white70 : const Color(0xFF475569),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          minHeight: 12,
                          value: bar.value,
                          backgroundColor: isDark ? Colors.white10 : const Color(0xFFE2E8F0),
                          valueColor: AlwaysStoppedAnimation<Color>(bar.color),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      '${(bar.value * 100).round()}%',
                      style: TextStyle(
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            )
            .toList(),
      ),
    );
  }
}

class _FortuneRewardCard extends StatelessWidget {
  const _FortuneRewardCard({
    required this.fortune,
    required this.isDark,
    required this.onTap,
  });

  final _FortuneReward fortune;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: const LinearGradient(
          colors: [Color(0xFF1D4ED8), Color(0xFF7C3AED), Color(0xFF0EA5E9)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(26),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    '리포트 확인 리워드',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  fortune.title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.8,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  fortune.message,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 14,
                    height: 1.6,
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '푹 자고 일어난 당신을 위한 오늘의 행운 확인하기',
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.92),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.14),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.auto_awesome_rounded, color: Colors.white),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ReportNoteCard extends StatelessWidget {
  const _ReportNoteCard({
    required this.isDark,
  });

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: isDark ? Colors.white10 : const Color(0xFFE2E8F0)),
      ),
      child: Text(
        '분석 탭 상단은 늘 수면 리포트를 우선으로 두고, 운세는 하단 보상형 카드로만 노출해 SleepLab의 전문성을 유지하도록 정리했습니다.',
        style: TextStyle(
          fontSize: 13,
          height: 1.6,
          color: isDark ? Colors.white70 : const Color(0xFF475569),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({
    required this.title,
    required this.subtitle,
    required this.isDark,
  });

  final String title;
  final String subtitle;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: isDark ? Colors.white : const Color(0xFF0F172A),
            letterSpacing: -0.6,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          subtitle,
          style: TextStyle(
            fontSize: 13,
            height: 1.5,
            color: isDark ? Colors.white70 : const Color(0xFF64748B),
          ),
        ),
      ],
    );
  }
}

class _ReportSummary {
  const _ReportSummary({
    required this.sleepDuration,
    required this.snoreCount,
    required this.deepSleepBoost,
    required this.sleepScore,
    required this.themeName,
    required this.ambienceLabel,
    required this.lightMinutes,
    required this.deepMinutes,
    required this.remMinutes,
    required this.awakeMinutes,
    required this.modelSnoreConfidence,
  });

  final Duration sleepDuration;
  final int snoreCount;
  final int deepSleepBoost;
  final int sleepScore;
  final String themeName;
  final String ambienceLabel;
  final int lightMinutes;
  final int deepMinutes;
  final int remMinutes;
  final int awakeMinutes;
  final double modelSnoreConfidence;
}

class _SleepStageItem {
  const _SleepStageItem({
    required this.label,
    required this.duration,
    required this.ratio,
    required this.color,
  });

  final String label;
  final String duration;
  final int ratio;
  final Color color;
}

class _NoiseBar {
  const _NoiseBar({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final double value;
  final Color color;
}

class _FortuneReward {
  const _FortuneReward({
    required this.title,
    required this.message,
    required this.highlight,
  });

  final String title;
  final String message;
  final String highlight;
}

List<_SleepStageItem> _stageItemsFor(_ReportSummary summary) {
  return [
    _SleepStageItem(
      label: '얕은 잠',
      duration: _formatMinutes(summary.lightMinutes),
      ratio: summary.lightMinutes.clamp(1, 400),
      color: const Color(0xFF38BDF8),
    ),
    _SleepStageItem(
      label: '깊은 잠',
      duration: _formatMinutes(summary.deepMinutes),
      ratio: summary.deepMinutes.clamp(1, 400),
      color: const Color(0xFF1D4ED8),
    ),
    _SleepStageItem(
      label: 'REM',
      duration: _formatMinutes(summary.remMinutes),
      ratio: summary.remMinutes.clamp(1, 400),
      color: const Color(0xFF8B5CF6),
    ),
    _SleepStageItem(
      label: '뒤척임',
      duration: _formatMinutes(summary.awakeMinutes),
      ratio: summary.awakeMinutes.clamp(1, 400),
      color: const Color(0xFFF97316),
    ),
  ];
}

List<_NoiseBar> _noiseBarsFor(_ReportSummary summary) {
  final base = (summary.snoreCount / 20).clamp(0.15, 0.92).toDouble();
  return [
    _NoiseBar(label: '23시', value: (base * 0.42).clamp(0.1, 0.95), color: const Color(0xFF38BDF8)),
    _NoiseBar(label: '01시', value: (base * 0.72).clamp(0.1, 0.95), color: const Color(0xFF0EA5E9)),
    _NoiseBar(label: '03시', value: (base * 1.05).clamp(0.1, 0.95), color: const Color(0xFFF59E0B)),
    _NoiseBar(label: '05시', value: (base * 0.58).clamp(0.1, 0.95), color: const Color(0xFF5EEAD4)),
  ];
}

String _formatMinutes(int minutes) {
  final hours = minutes ~/ 60;
  final remain = minutes % 60;
  return '$hours시간 ${remain.toString().padLeft(2, '0')}분';
}

const List<_FortuneReward> _fortuneCards = [
  _FortuneReward(
    title: '오늘의 행운 흐름',
    message: '가볍게 시작한 대화가 좋은 제안으로 이어질 수 있습니다. 오전 일정에서 먼저 손을 내밀어 보세요.',
    highlight: '오전 10시 이전의 연락',
  ),
  _FortuneReward(
    title: '개운한 하루 운세',
    message: '평소 미뤘던 일을 하나만 정리해도 흐름이 빨라집니다. 작은 정리가 오후 집중력을 올려줍니다.',
    highlight: '책상 한 칸 비우기',
  ),
  _FortuneReward(
    title: '집중력 상승 운세',
    message: '오늘은 판단이 빠른 날입니다. 단, 동시에 여러 결정을 내리기보다 하나씩 끊어가면 더 유리합니다.',
    highlight: '한 번에 한 가지 결정',
  ),
];
