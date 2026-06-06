import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:audioplayers/audioplayers.dart';

import '../../providers/bottom_nav_provider.dart';
import '../../services/ad_service.dart';
import '../../services/sleep_lab_service.dart';
import '../../widgets/ad_widgets.dart';
import '../../l10n/app_localizations.dart';

class WakeUpSummaryScreen extends ConsumerStatefulWidget {
  const WakeUpSummaryScreen({super.key});

  @override
  ConsumerState<WakeUpSummaryScreen> createState() => _WakeUpSummaryScreenState();
}

class _WakeUpSummaryScreenState extends ConsumerState<WakeUpSummaryScreen> {
  final SleepLabService _sleepLabService = SleepLabService();

  void _closeToMain() {
    if (!mounted) return;
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.manual, overlays: SystemUiOverlay.values);
    ref.read(bottomNavProvider.notifier).state = 0;
    Navigator.of(context).pushNamedAndRemoveUntil(
      '/main', 
      (route) => false, 
      arguments: {'skipSplash': true},
    );
  }

  Widget _buildSleepStageBar(SleepReportData report) {
    final total = report.totalMinutes;
    if (total <= 0) return const SizedBox();
    
    return Container(
      height: 24,
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
      ),
      clipBehavior: Clip.hardEdge,
      child: Row(
        children: [
          _buildStageSegment(report.awakeMinutes / total, const Color(0xFFEF4444)),
          _buildStageSegment(report.remMinutes / total, const Color(0xFF3B82F6)),
          _buildStageSegment(report.lightMinutes / total, const Color(0xFF10B981)),
          _buildStageSegment(report.deepMinutes / total, const Color(0xFF8B5CF6)),
        ],
      ),
    );
  }

  Widget _buildStageSegment(double flex, Color color) {
    if (flex <= 0) return const SizedBox();
    return Expanded(
      flex: (flex * 1000).toInt(),
      child: Container(color: color),
    );
  }

  Widget _buildStageLegend(String label, Color color, int minutes) {
    return Column(
      children: [
        Row(
          children: [
            Container(width: 12, height: 12, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
            const SizedBox(width: 6),
            Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
          ],
        ),
        const SizedBox(height: 4),
        Text('${(minutes / 60).floor()}h ${minutes % 60}m', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
      ],
    );
  }

  Widget _buildStatCard({required String label, required String value, required String subValue, required Color accent}) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.05),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(color: Colors.white70, fontSize: 13)),
            const SizedBox(height: 8),
            Text(value, style: TextStyle(color: accent, fontSize: 22, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text(subValue, style: const TextStyle(color: Colors.white54, fontSize: 11)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: const Color(0xFF050816),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: FutureBuilder<SleepReportData>(
                  future: _sleepLabService.getLatestReport(),
                  builder: (context, snapshot) {
                    final report = snapshot.data;
                    
                    if (report != null && report.totalMinutes < 10) {
                      return ListView(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                        children: [
                          const Text('수면 분석 리포트', style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 32),
                          Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: const [
                                Icon(Icons.bedtime_off_rounded, size: 64, color: Colors.white38),
                                SizedBox(height: 16),
                                Text('수면 데이터가 부족합니다.', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
                                SizedBox(height: 8),
                                Text('최소 10분 이상 수면(녹음)을 진행해야\n정확한 분석 리포트가 생성됩니다.', textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: Colors.white54)),
                              ],
                            ),
                          ),
                          const SizedBox(height: 40),
                          ElevatedButton(
                            onPressed: _closeToMain,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.white24,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            ),
                            child: const Text('확인', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                          ),
                        ],
                      );
                    }

                    final totalText = report == null
                        ? '...'
                        : '${report.sleepDuration.inHours}시간 ${(report.sleepDuration.inMinutes % 60).toString().padLeft(2, '0')}분';

                    return ListView(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                      children: [
                        const Text('수면 분석 리포트', style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.8)),
                        const SizedBox(height: 8),
                        const Text('간밤의 수면 품질과 코골이, 환경 소음을 분석한 결과입니다.', style: TextStyle(color: Colors.white70, fontSize: 14, height: 1.6)),
                        const SizedBox(height: 18),
                        
                        // 총 수면 시간 카드
                        Container(
                          padding: const EdgeInsets.all(22),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(24),
                            gradient: const LinearGradient(colors: [Color(0xFF0F172A), Color(0xFF0B2942), Color(0xFF164E63)], begin: Alignment.topLeft, end: Alignment.bottomRight),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                decoration: BoxDecoration(color: Colors.white.withOpacity(0.12), borderRadius: BorderRadius.circular(999)),
                                child: const Text('수면 효율 분석', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
                              ),
                              const SizedBox(height: 18),
                              const Text('어젯밤 총 수면 시간', style: TextStyle(color: Colors.white70, fontSize: 13)),
                              const SizedBox(height: 8),
                              Text(totalText, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 40, letterSpacing: -1.2)),
                              const SizedBox(height: 10),
                              if (report != null && report.totalMinutes < 400 && report.totalMinutes > 0)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  margin: const EdgeInsets.only(bottom: 8),
                                  decoration: BoxDecoration(color: Colors.redAccent.withOpacity(0.2), borderRadius: BorderRadius.circular(8)),
                                  child: const Text('짧은 수면으로 인해 분석 정확도가 낮을 수 있습니다.', style: TextStyle(color: Colors.redAccent, fontSize: 12, fontWeight: FontWeight.bold)),
                                ),
                              Text(
                                report == null 
                                    ? '리포트 데이터를 불러오는 중입니다.' 
                                    : '${report.themeName} 테마 반영 · 수면 점수 ${report.sleepScore}점', 
                                style: const TextStyle(color: Colors.white70, fontSize: 14, height: 1.6)
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        
                        // 수면 단계 분석 바
                        if (report != null)
                          Container(
                            padding: const EdgeInsets.all(22),
                            decoration: BoxDecoration(color: Colors.white.withOpacity(0.06), borderRadius: BorderRadius.circular(24), border: Border.all(color: Colors.white10)),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('수면 단계 상세 분석', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                                const SizedBox(height: 16),
                                _buildSleepStageBar(report),
                                const SizedBox(height: 24),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    _buildStageLegend('깨어있음', const Color(0xFFEF4444), report.awakeMinutes),
                                    _buildStageLegend('램 수면', const Color(0xFF3B82F6), report.remMinutes),
                                    _buildStageLegend('얕은 수면', const Color(0xFF10B981), report.lightMinutes),
                                    _buildStageLegend('깊은 수면', const Color(0xFF8B5CF6), report.deepMinutes),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        const SizedBox(height: 16),
                        
                        // 코골이 및 환경 소음
                        if (report != null)
                          Row(
                            children: [
                              _buildStatCard(label: '코골이 감지', value: '${report.snoreCount}회', subValue: '신뢰도 ${(report.modelSnoreConfidence * 100).toStringAsFixed(0)}%', accent: const Color(0xFFF59E0B)),
                              const SizedBox(width: 16),
                              _buildStatCard(label: '평균 데시벨', value: '${report.avgDbLevel.toStringAsFixed(1)} dB', subValue: '최대 ${report.peakDbLevel.toStringAsFixed(1)} dB', accent: const Color(0xFF3B82F6)),
                            ],
                          ),
                        
                        // 녹음된 오디오 플레이어
                        if (report != null && report.recordingPath != null && report.snoreCount > 0)
                          _AudioPlayerWidget(audioPath: report.recordingPath!),
                          
                        const SizedBox(height: 24),
                        
                        // 배너형 광고 삽입
                        if (!AdService.isSubscriber)
                          ListAdWidget(
                            height: 70, // 얇은 배너 높이
                            factoryId: 'bannerAd',
                            margin: const EdgeInsets.only(bottom: 24),
                            backgroundColor: Colors.white.withOpacity(0.05),
                            borderRadius: 12,
                            showBorder: true,
                            border: Border.all(color: Colors.white.withOpacity(0.1)),
                            showShadow: false,
                          ),
                          
                        ElevatedButton(
                          onPressed: _closeToMain,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF4C58D2),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          ),
                          child: const Text('확인', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AudioPlayerWidget extends StatefulWidget {
  final String audioPath;
  const _AudioPlayerWidget({required this.audioPath});

  @override
  State<_AudioPlayerWidget> createState() => _AudioPlayerWidgetState();
}

class _AudioPlayerWidgetState extends State<_AudioPlayerWidget> {
  final AudioPlayer _player = AudioPlayer();
  bool _isPlaying = false;
  Duration _duration = Duration.zero;
  Duration _position = Duration.zero;

  @override
  void initState() {
    super.initState();
    _player.setSourceDeviceFile(widget.audioPath);
    _player.onPlayerStateChanged.listen((state) {
      if (mounted) setState(() => _isPlaying = state == PlayerState.playing);
    });
    _player.onDurationChanged.listen((d) {
      if (mounted) setState(() => _duration = d);
    });
    _player.onPositionChanged.listen((p) {
      if (mounted) setState(() => _position = p);
    });
    _player.onPlayerComplete.listen((_) {
      if (mounted) {
        setState(() {
          _isPlaying = false;
          _position = Duration.zero;
        });
      }
    });
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.06),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              Icon(Icons.mic, color: Color(0xFFF59E0B), size: 20),
              SizedBox(width: 8),
              Text('실제 코골이/수면 소음 분석 녹음', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              GestureDetector(
                onTap: () {
                  if (_isPlaying) {
                    _player.pause();
                  } else {
                    _player.play(DeviceFileSource(widget.audioPath));
                  }
                },
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: const BoxDecoration(color: Color(0xFFF59E0B), shape: BoxShape.circle),
                  child: Icon(_isPlaying ? Icons.pause : Icons.play_arrow, color: Colors.white, size: 28),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox(
                          height: 40,
                          width: double.infinity,
                          child: CustomPaint(
                            painter: _WaveformPainter(
                              _duration.inMilliseconds > 0 
                                  ? _position.inMilliseconds / _duration.inMilliseconds 
                                  : 0.0
                            ),
                          ),
                        ),
                        SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            activeTrackColor: Colors.transparent,
                            inactiveTrackColor: Colors.transparent,
                            thumbColor: const Color(0xFFF59E0B),
                            trackHeight: 40,
                            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                            overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                          ),
                          child: Slider(
                            value: _position.inMilliseconds.toDouble(),
                            min: 0.0,
                            max: _duration.inMilliseconds.toDouble() > 0 ? _duration.inMilliseconds.toDouble() : 1.0,
                            onChanged: (val) {
                              _player.seek(Duration(milliseconds: val.toInt()));
                            },
                          ),
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8.0),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('${_position.inMinutes}:${(_position.inSeconds % 60).toString().padLeft(2, '0')}', style: const TextStyle(color: Colors.white54, fontSize: 12)),
                          Text('${_duration.inMinutes}:${(_duration.inSeconds % 60).toString().padLeft(2, '0')}', style: const TextStyle(color: Colors.white54, fontSize: 12)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  final double progress;
  _WaveformPainter(this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white24
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;

    final activePaint = Paint()
      ..color = const Color(0xFFF59E0B)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;

    final barCount = 40;
    final spacing = size.width / barCount;
    
    final heights = [
      0.2, 0.4, 0.3, 0.7, 0.9, 0.6, 0.4, 0.8, 1.0, 0.7,
      0.5, 0.3, 0.6, 0.8, 0.4, 0.2, 0.5, 0.9, 0.7, 0.3,
      0.4, 0.8, 1.0, 0.6, 0.4, 0.2, 0.5, 0.7, 0.9, 0.8,
      0.5, 0.3, 0.4, 0.6, 0.8, 0.5, 0.3, 0.2, 0.4, 0.3,
    ];

    for (int i = 0; i < barCount; i++) {
      final x = i * spacing + (spacing / 2);
      final height = size.height * heights[i % heights.length];
      final yOffset = (size.height - height) / 2;
      
      final isProgress = (i / barCount) <= progress;
      
      canvas.drawLine(
        Offset(x, yOffset),
        Offset(x, yOffset + height),
        isProgress ? activePaint : paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WaveformPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}
