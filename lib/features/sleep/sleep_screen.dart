import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:video_player/video_player.dart';
import 'package:flutter/material.dart';
import 'package:sleeplab_alarm/features/alarm/wake_up_summary_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../data/models/alarm_model.dart';
import '../../providers/alarm_list_provider.dart';
import '../../providers/bottom_nav_provider.dart';
import '../../providers/theme_provider.dart';
import '../../services/ad_service.dart';
import '../../services/sleep_lab_service.dart';
import '../fortune/fortune_pass_screen.dart';

const Duration _sleepDbRefreshInterval = Duration(milliseconds: 250);

Future<void> _configureSleepAudioPlayer(AudioPlayer player) async {
  try {
    if (Platform.isAndroid) {
      await player.setAudioContext(
        AudioContext(
          android: AudioContextAndroid(
            isSpeakerphoneOn: false,
            stayAwake: true,
            contentType: AndroidContentType.music,
            usageType: AndroidUsageType.media,
            audioFocus: AndroidAudioFocus.none, // 마이크 녹음과 충돌 방지를 위해 none 설정
          ),
        ),
      );
    } else if (Platform.isIOS) {
      await player.setAudioContext(
        AudioContext(
          iOS: AudioContextIOS(
            category: AVAudioSessionCategory.playAndRecord,
            options: {
              AVAudioSessionOptions.defaultToSpeaker,
              AVAudioSessionOptions.mixWithOthers,
            },
          ),
        ),
      );
    }
  } catch (e) {
    debugPrint('Error configuring sleep audio context: $e');
  }
}

double _mapRecorderDbToUiDb(double rawDb) {
  if (!rawDb.isFinite || rawDb <= -150) return 0.0;
  final normalized = ((rawDb + 60.0) / 45.0).clamp(0.0, 1.0);
  return 20.0 + (normalized * 75.0);
}

class SleepScreen extends ConsumerStatefulWidget {
  const SleepScreen({super.key});

  @override
  ConsumerState<SleepScreen> createState() => _SleepScreenState();
}

class _SleepScreenState extends ConsumerState<SleepScreen>
    with SingleTickerProviderStateMixin {
  final SleepLabService _sleepLabService = SleepLabService();
  final AudioPlayer _previewPlayer = AudioPlayer();
  Future<List<SleepThemeContent>>? _themesFuture;
  String? _playingThemeId;
  Timer? _previewStopTimer;
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _themesFuture = _sleepLabService.loadThemes();
    _previewPlayer.onPlayerComplete.listen((_) {
      if (mounted) {
        setState(() {
          _playingThemeId = null;
        });
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _previewPlayer.dispose();
    _previewStopTimer?.cancel();
    super.dispose();
  }

  void _reloadThemes() {
    setState(() {
      _themesFuture = _sleepLabService.loadThemes();
    });
  }

  @override
  Widget build(BuildContext context) {
    final themeState = ref.watch(themeProvider);
    final isDark = themeState.themeMode == ThemeMode.dark;
    final session = ref.watch(sleepSessionProvider);
    final alarms = ref.watch(alarmListProvider);
    final nextAlarm = _getNextAlarm(alarms);
    final nextAlarmLabel = nextAlarm == null
        ? '알람 없음'
        : DateFormat('a h:mm', 'ko').format(nextAlarm.time);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: FutureBuilder<List<SleepThemeContent>>(
            future: _themesFuture,
            builder: (context, snapshot) {
              final themes = snapshot.data ?? const <SleepThemeContent>[];

              final soundThemes = themes
                  .where((t) =>
                      t.category == 'Sound' ||
                      t.category == 'Silent' ||
                      t.category.isEmpty)
                  .toList();
              final musicThemes =
                  themes.where((t) => t.category == 'Music').toList();
              final mixThemes =
                  themes.where((t) => t.category == 'Mix').toList();
              final storyThemes =
                  themes.where((t) => t.category == 'Story').toList();

              if (soundThemes.isEmpty && themes.isNotEmpty) {
                soundThemes.addAll(themes);
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    child: Text(
                      '수면',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                        letterSpacing: -0.5,
                      ),
                    ),
                  ),
                  TabBar(
                    controller: _tabController,
                    isScrollable: false,
                    labelColor: isDark ? Colors.white : Colors.black,
                    unselectedLabelColor:
                        isDark ? Colors.white54 : Colors.black54,
                    indicatorColor: const Color(0xFFFFD60A),
                    indicatorWeight: 3,
                    tabs: const [
                      Tab(text: '소리'),
                      Tab(text: '음악'),
                      Tab(text: '혼합'),
                      Tab(text: '스토리'),
                    ],
                  ),
                  Expanded(
                    child: TabBarView(
                      controller: _tabController,
                      children: [
                        _buildCategoryTab(
                            soundThemes,
                            isDark,
                            session,
                            nextAlarmLabel,
                            '수면을 위한 소리',
                            '100 종류 이상의 수면 보조 사운드와 화이트 노이즈를 즐기세요'),
                        _buildCategoryTab(
                            musicThemes,
                            isDark,
                            session,
                            nextAlarmLabel,
                            '음악',
                            '여러분을 위해 특별히 주의해서 설계한 치유의 곡입니다'),
                        _buildCategoryTab(mixThemes, isDark, session,
                            nextAlarmLabel, '혼합', '깊은 휴식을 위해 조합되었습니다'),
                        _buildCategoryTab(storyThemes, isDark, session,
                            nextAlarmLabel, '스토리', '편안한 밤을 위한 잠자리 이야기'),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildCategoryTab(
      List<SleepThemeContent> themes,
      bool isDark,
      SleepSessionState session,
      String nextAlarmLabel,
      String title,
      String subtitle) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 120),
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : Colors.black,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: TextStyle(
            fontSize: 14,
            color: isDark ? Colors.white70 : Colors.black54,
          ),
        ),
        const SizedBox(height: 16),
        if (themes.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(child: Text('해당 카테고리의 사운드가 없습니다.')),
          )
        else
          GridView.builder(
            itemCount: themes.length,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 14,
              mainAxisSpacing: 14,
              childAspectRatio: 0.78,
            ),
            itemBuilder: (context, index) {
              final theme = themes[index];
              return _SleepThemeCard(
                theme: theme,
                isDark: isDark,
                isSelected: session.themeName == theme.title,
                isPlaying: _playingThemeId == theme.id,
                onTap: () => _handleThemeTap(theme, nextAlarmLabel),
                onPreviewTap: () => _playPreview(theme),
              );
            },
          ),
      ],
    );
  }

  AlarmModel? _getNextAlarm(List<AlarmModel> alarms) {
    final now = DateTime.now();
    DateTime? nextAlarmTime;
    AlarmModel? nextAlarm;

    for (final alarm in alarms) {
      if (!alarm.isEnabled) continue;

      DateTime candidate;
      if (alarm.repeatDays.any((day) => day)) {
        candidate = DateTime(
            now.year, now.month, now.day, alarm.time.hour, alarm.time.minute);
        final currentWeekdayIndex = now.weekday - 1;
        var startOffset = 0;
        if (candidate.isBefore(now)) startOffset = 1;

        for (var i = 0; i < 7; i++) {
          final checkIndex = (currentWeekdayIndex + startOffset + i) % 7;
          if (alarm.repeatDays[checkIndex]) {
            candidate = candidate.add(Duration(days: startOffset + i));
            break;
          }
        }
      } else {
        candidate = alarm.time;
        if (candidate.isBefore(now.subtract(const Duration(minutes: 1)))) {
          continue;
        }
      }

      if (nextAlarmTime == null || candidate.isBefore(nextAlarmTime)) {
        nextAlarmTime = candidate;
        nextAlarm = alarm;
      }
    }

    return nextAlarm;
  }

  Future<void> _handleThemeTap(
      SleepThemeContent theme, String nextAlarmLabel) async {
    if (!theme.isUnlocked) {
      await _showUnlockSheet(theme);
      return;
    }
    await _playPreview(theme);
    if (!mounted) return;
    await _showThemeSheet(theme: theme, nextAlarmLabel: nextAlarmLabel);
  }

  Future<void> _playPreview(SleepThemeContent theme) async {
    if (theme.audioAsset.isEmpty) return;

    if (_playingThemeId == theme.id) {
      await _previewPlayer.stop();
      if (mounted) {
        setState(() {
          _playingThemeId = null;
        });
      }
      return;
    }

    await _previewPlayer.stop();
    _previewStopTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _playingThemeId = theme.id;
    });

    final assetPath = theme.audioAsset.replaceFirst('assets/', '');
    try {
      await _previewPlayer.play(AssetSource(assetPath), volume: 0.88);
      if (theme.previewSeconds > 0) {
        _previewStopTimer =
            Timer(Duration(seconds: theme.previewSeconds), () async {
          await _previewPlayer.stop();
          if (mounted) {
            setState(() {
              _playingThemeId = null;
            });
          }
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _playingThemeId = null;
        });
      }
    }
  }

  Future<void> _showUnlockSheet(SleepThemeContent theme) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) {
        return Container(
          padding: EdgeInsets.fromLTRB(
              20, 18, 20, 20 + MediaQuery.of(context).padding.bottom),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E40AF) : const Color(0xFF3157F2),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: Alignment.topRight,
                child: IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                ),
              ),
              const Text(
                '무료로 잠금 해제',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 18),
              ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: Image.asset(theme.imageAsset,
                    height: 180, width: 180, fit: BoxFit.cover),
              ),
              const SizedBox(height: 14),
              Text(
                theme.title,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              const Text(
                '광고를 보면 이 테마만 1일 동안 무료로 사용할 수 있고,\n구독 사용자는 모든 사운드 잠금이 즉시 해제됩니다.',
                textAlign: TextAlign.center,
                style:
                    TextStyle(color: Colors.white70, fontSize: 15, height: 1.6),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    AdService.showRewardedAd(
                      onRewardEarned: () async {
                        await _sleepLabService.unlockThemeForOneDay(theme.id);
                        if (!mounted) return;
                        _reloadThemes();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                              content: Text('${theme.title} 테마가 1일 동안 열렸습니다.')),
                        );
                      },
                    );
                  },
                  icon: const Icon(Icons.play_circle_fill_rounded),
                  label: const Text('광고 보고 오늘만 열기'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: BorderSide(color: Colors.white.withOpacity(0.32)),
                    minimumSize: const Size.fromHeight(56),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(22)),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () async {
                    Navigator.pop(context);
                    await Navigator.push(
                      this.context,
                      MaterialPageRoute(
                        builder: (_) =>
                            const FortunePassScreen(initialTabIndex: 1),
                      ),
                    );
                    if (!mounted) return;
                    _reloadThemes();
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFF5CA8),
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(58),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(22)),
                  ),
                  child: const Text(
                    '모든 사운드 잠금 해제',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _showThemeSheet({
    required SleepThemeContent theme,
    required String nextAlarmLabel,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) {
        return Container(
          padding: EdgeInsets.fromLTRB(
            20,
            16,
            20,
            20 + MediaQuery.of(context).padding.bottom,
          ),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF10192B) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white24 : Colors.black12,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: Image.asset(
                  theme.imageAsset,
                  height: 180,
                  width: double.infinity,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                theme.title,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                theme.description,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.5,
                  color: isDark ? Colors.white70 : const Color(0xFF475569),
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildPill(theme.category, isDark),
                  _buildPill(theme.ambienceLabel, isDark),
                  _buildPill('루프 ${theme.loopMinutes}분', isDark),
                  _buildPill('다음 알람 $nextAlarmLabel', isDark),
                ],
              ),
              if (theme.benefits.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  '추천 상황: ${theme.recommendedFor}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: theme.benefits
                      .map((benefit) => _buildPill(benefit, isDark))
                      .toList(),
                ),
              ],
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () async {
                    Navigator.pop(context);
                    await _startSleepSession(
                      context: this.context,
                      ref: ref,
                      theme: theme,
                      nextAlarmLabel: nextAlarmLabel,
                    );

                    if (mounted) {
                      setState(() {
                        _themesFuture = _sleepLabService.loadThemes();
                      });
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF5EEAD4),
                    foregroundColor: const Color(0xFF042F2E),
                    minimumSize: const Size.fromHeight(56),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18)),
                  ),
                  child: const Text(
                    '이 테마로 수면 시작',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () async {
                    Navigator.pop(context);

                    final result = await Navigator.push(
                      this.context,
                      MaterialPageRoute(
                        builder: (context) =>
                            ThemeMixDetailScreen(theme: theme),
                      ),
                    );

                    if (result != null && result is Map && mounted) {
                      final updatedTheme = result['theme'] as SleepThemeContent;
                      final mixes =
                          (result['mixes'] as List<dynamic>?)?.cast<String>() ??
                              [];

                      // 믹스를 저장했으므로, 탭의 내용을 새로고침
                      setState(() {
                        _themesFuture = _sleepLabService.loadThemes();
                      });

                      await _startSleepSession(
                        context: this.context,
                        ref: ref,
                        theme: updatedTheme,
                        nextAlarmLabel: nextAlarmLabel,
                        initialMixIds: mixes,
                      );

                      // 수면 세션에서 돌아왔을 때도 목록 새로고침
                      setState(() {
                        _themesFuture = _sleepLabService.loadThemes();
                      });
                    }
                  },
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(56),
                    backgroundColor: isDark
                        ? const Color(0xFF1E293B)
                        : const Color(0xFFF1F5F9),
                    side: BorderSide(
                        color:
                            isDark ? Colors.white24 : const Color(0xFFCBD5E1)),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18)),
                  ),
                  child: Text(
                    '이 테마에 효과음 섞기',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _startSleepSession({
    required BuildContext context,
    required WidgetRef ref,
    required SleepThemeContent theme,
    required String nextAlarmLabel,
    List<String> initialMixIds = const [],
  }) async {
    await _previewPlayer.stop();
    await _sleepLabService.saveSleepSessionStart(theme);
    ref.read(sleepSessionProvider.notifier).state = SleepSessionState(
      isActive: true,
      themeName: theme.title,
      imagePath: theme.imageAsset,
      soundPath: theme.audioAsset,
      category: theme.category,
      ambienceLabel: theme.ambienceLabel,
      snoreAnalysisEnabled: true,
      startedAt: DateTime.now(),
    );

    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SleepModeScreen(
          themeName: theme.title,
          imagePath: theme.imageAsset,
          videoPath: theme.videoAsset,
          ambienceLabel: theme.ambienceLabel,
          nextAlarmLabel: nextAlarmLabel,
          initialMixIds: initialMixIds,
        ),
      ),
    );
  }

  Widget _buildPill(String text, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? Colors.white10 : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: isDark ? Colors.white70 : const Color(0xFF334155),
        ),
      ),
    );
  }
}

const List<Map<String, dynamic>> _sharedMixOptions = [
  {
    'id': 'night_crickets',
    'label': '귀뚜라미',
    'icon': Icons.bug_report,
    'asset': 'assets/sounds/sleep/sound/free_night_crickets.mp3'
  },
  {
    'id': 'rain_thunder',
    'label': '비와 뇌우',
    'icon': Icons.thunderstorm,
    'asset': 'assets/sounds/sleep/sound/free_rain_and_thunder.mp3'
  },
  {
    'id': 'leaves',
    'label': '나뭇잎',
    'icon': Icons.eco,
    'asset': 'assets/sounds/sleep/sound/free_night_crickets.mp3'
  }, // 더미
  {
    'id': 'rain_drop',
    'label': '빗방울',
    'icon': Icons.water_drop,
    'asset': 'assets/sounds/sleep/sound/free_rain_and_thunder.mp3'
  },
  {
    'id': 'underwater',
    'label': '해저',
    'icon': Icons.scuba_diving,
    'asset': 'assets/sounds/sleep/sound/free_night_crickets.mp3'
  },
  {
    'id': 'river',
    'label': '강',
    'icon': Icons.water,
    'asset': 'assets/sounds/sleep/sound/free_rain_and_thunder.mp3'
  },
  {
    'id': 'wave',
    'label': '물결',
    'icon': Icons.waves,
    'asset': 'assets/sounds/sleep/sound/free_night_crickets.mp3'
  },
  {
    'id': 'bird',
    'label': '새소리',
    'icon': Icons.flutter_dash,
    'asset': 'assets/sounds/sleep/sound/free_rain_and_thunder.mp3'
  },
  {
    'id': 'fire',
    'label': '불',
    'icon': Icons.local_fire_department,
    'asset': 'assets/sounds/sleep/sound/free_night_crickets.mp3'
  },
  {
    'id': 'ocean',
    'label': '파도',
    'icon': Icons.tsunami,
    'asset': 'assets/sounds/sleep/sound/free_rain_and_thunder.mp3'
  },
  {
    'id': 'snow',
    'label': '눈',
    'icon': Icons.ac_unit,
    'asset': 'assets/sounds/sleep/sound/free_night_crickets.mp3'
  },
  {
    'id': 'bell',
    'label': '벨소리',
    'icon': Icons.notifications_active,
    'asset': 'assets/sounds/sleep/sound/free_rain_and_thunder.mp3'
  },
  {
    'id': 'piano',
    'label': '피아노',
    'icon': Icons.piano,
    'asset': 'assets/sounds/sleep/sound/free_night_crickets.mp3'
  },
  {
    'id': 'owl',
    'label': '부엉이',
    'icon': Icons.visibility,
    'asset': 'assets/sounds/sleep/sound/free_rain_and_thunder.mp3'
  },
  {
    'id': 'chat',
    'label': '수다',
    'icon': Icons.record_voice_over,
    'asset': 'assets/sounds/sleep/sound/free_night_crickets.mp3'
  },
  {
    'id': 'clock',
    'label': '초침',
    'icon': Icons.access_time,
    'asset': 'assets/sounds/sleep/sound/free_rain_and_thunder.mp3'
  },
  {
    'id': 'cafe',
    'label': '카페',
    'icon': Icons.local_cafe,
    'asset': 'assets/sounds/sleep/sound/free_night_crickets.mp3'
  },
  {
    'id': 'apple',
    'label': '사과',
    'icon': Icons.apple,
    'asset': 'assets/sounds/sleep/sound/free_rain_and_thunder.mp3'
  },
  {
    'id': 'keyboard',
    'label': '키보드',
    'icon': Icons.keyboard,
    'asset': 'assets/sounds/sleep/sound/free_night_crickets.mp3'
  },
  {
    'id': 'train',
    'label': '기차',
    'icon': Icons.train,
    'asset': 'assets/sounds/sleep/sound/free_rain_and_thunder.mp3'
  },
  {
    'id': 'grass_bug',
    'label': '풀벌레',
    'icon': Icons.grass,
    'asset': 'assets/sounds/sleep/sound/free_night_crickets.mp3'
  },
];

class ThemeMixDetailScreen extends StatefulWidget {
  final SleepThemeContent theme;
  const ThemeMixDetailScreen({super.key, required this.theme});

  @override
  State<ThemeMixDetailScreen> createState() => _ThemeMixDetailScreenState();
}

class _ThemeMixDetailScreenState extends State<ThemeMixDetailScreen> {
  bool _isPlaying = true;
  final AudioPlayer _audioPlayer = AudioPlayer();

  // 믹스 효과음을 위한 추가 오디오 플레이어들
  final Map<String, AudioPlayer> _mixPlayers = {};

  // 현재 선택된 믹스 효과음 상태
  final Set<String> _selectedMixes = {};

  // 개별 믹스 볼륨 상태
  final Map<String, double> _mixVolumes = {};

  final SleepLabService _sleepLabService = SleepLabService();

  final List<String> _categories = ['모두', '자연', '동물', '멜로디', 'ASMR', '명상'];

  late final Map<String, List<String>> _categoryMap = {
    '모두': _sharedMixOptions.map((e) => e['id'] as String).toList(),
    '자연': [
      'rain_thunder',
      'rain_drop',
      'river',
      'wave',
      'fire',
      'ocean',
      'snow',
      'underwater',
      'leaves'
    ],
    '동물': ['night_crickets', 'bird', 'owl', 'grass_bug'],
    '멜로디': ['bell'],
    'ASMR': ['piano', 'chat', 'clock', 'cafe', 'apple', 'keyboard', 'train'],
    '명상': ['bird', 'fire', 'ocean', 'piano'],
  };

  @override
  void initState() {
    super.initState();
    _playTheme();
  }

  Future<void> _playTheme() async {
    if (widget.theme.audioAsset.isNotEmpty) {
      try {
        final assetPath = widget.theme.audioAsset.replaceFirst('assets/', '');
        await _configureSleepAudioPlayer(_audioPlayer);
        await _audioPlayer.setReleaseMode(ReleaseMode.loop);
        await _audioPlayer.setVolume(0.8);
        await _audioPlayer.play(AssetSource(assetPath));
      } catch (e) {
        debugPrint('Error playing preview: $e');
      }
    }
  }

  Future<void> _toggleMix(String id, String assetPath) async {
    if (!_selectedMixes.contains(id) && _selectedMixes.length >= 8) return;
    setState(() {
      if (_selectedMixes.contains(id)) {
        _selectedMixes.remove(id);
        _mixPlayers[id]?.stop();
      } else {
        _selectedMixes.add(id);
        _playMix(id, assetPath);
      }
    });
  }

  Future<void> _playMix(String id, String assetPath) async {
    if (!_mixPlayers.containsKey(id)) {
      _mixPlayers[id] = AudioPlayer();
    }

    try {
      final path = assetPath.replaceFirst('assets/', '');
      await _configureSleepAudioPlayer(_mixPlayers[id]!);
      await _mixPlayers[id]!.setReleaseMode(ReleaseMode.loop);

      _mixVolumes[id] ??= 0.4;
      await _mixPlayers[id]!.setVolume(_mixVolumes[id]!);

      await _mixPlayers[id]!.play(AssetSource(path));
    } catch (e) {
      debugPrint('Error playing mix $id: $e');
    }
  }

  @override
  void dispose() {
    _audioPlayer.dispose();
    for (final player in _mixPlayers.values) {
      player.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 배경 이미지
          Positioned.fill(
            child: Image.asset(
              widget.theme.imageAsset,
              fit: BoxFit.cover,
            ),
          ),
          // 약간의 어두운 오버레이
          Positioned.fill(
            child: Container(
              color: Colors.black.withOpacity(0.4),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                // 상단 헤더 및 플레이어 컨트롤
                Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16.0, vertical: 16.0),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.keyboard_arrow_down,
                            color: Colors.white, size: 32),
                        onPressed: () => Navigator.pop(context),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.theme.title,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 24,
                                  fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              widget.theme.category.isNotEmpty
                                  ? widget.theme.category
                                  : '프리셋',
                              style: const TextStyle(
                                  color: Colors.white70, fontSize: 14),
                            ),
                          ],
                        ),
                      ),
                      // 재생 컨트롤
                      Row(
                        children: [
                          IconButton(
                            icon: Icon(
                                _isPlaying ? Icons.pause : Icons.play_arrow,
                                color: Colors.white,
                                size: 28),
                            onPressed: () {
                              setState(() => _isPlaying = !_isPlaying);
                              if (_isPlaying) {
                                _audioPlayer.resume();
                              } else {
                                _audioPlayer.pause();
                              }
                            },
                          ),
                          IconButton(
                            icon: const Icon(Icons.close,
                                color: Colors.white, size: 28),
                            onPressed: () => Navigator.pop(context),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                // 활성화된 믹스 바
                if (_selectedMixes.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16.0, vertical: 8.0),
                    child: GestureDetector(
                      onTap: _showVolumeControlSheet,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          children: [
                            Text(
                              '${_selectedMixes.length} 소리',
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: _selectedMixes.map((id) {
                                    final option = _sharedMixOptions.firstWhere(
                                        (opt) => opt['id'] == id,
                                        orElse: () => {});
                                    if (option.isEmpty)
                                      return const SizedBox.shrink();
                                    return Padding(
                                      padding: const EdgeInsets.only(right: 12),
                                      child: Icon(option['icon'] as IconData,
                                          color: Colors.white, size: 20),
                                    );
                                  }).toList(),
                                ),
                              ),
                            ),
                            const Icon(Icons.chevron_right,
                                color: Colors.white54),
                          ],
                        ),
                      ),
                    ),
                  ),
                Expanded(
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF10192B).withOpacity(0.95),
                      borderRadius:
                          const BorderRadius.vertical(top: Radius.circular(32)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DefaultTabController(
                          length: _categories.length,
                          child: Expanded(
                            child: Column(
                              children: [
                                TabBar(
                                  isScrollable: true,
                                  indicatorColor: const Color(0xFF5EEAD4),
                                  indicatorWeight: 3,
                                  labelColor: Colors.white,
                                  unselectedLabelColor: Colors.white54,
                                  labelStyle: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800),
                                  unselectedLabelStyle: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600),
                                  dividerColor: Colors.transparent,
                                  tabAlignment: TabAlignment.start,
                                  tabs: _categories
                                      .map((cat) => Tab(text: cat))
                                      .toList(),
                                ),
                                const SizedBox(height: 16),
                                Expanded(
                                  child: TabBarView(
                                    children: _categories.map((cat) {
                                      final items = _categoryMap[cat] ?? [];
                                      if (items.isEmpty) {
                                        return const Center(
                                            child: Text('해당 카테고리의 사운드가 없습니다.',
                                                style: TextStyle(
                                                    color: Colors.white54)));
                                      }
                                      return GridView.builder(
                                        padding:
                                            const EdgeInsets.only(bottom: 16),
                                        gridDelegate:
                                            const SliverGridDelegateWithFixedCrossAxisCount(
                                          crossAxisCount: 4,
                                          mainAxisSpacing: 24,
                                          crossAxisSpacing: 12,
                                          childAspectRatio: 0.7,
                                        ),
                                        itemCount: items.length,
                                        itemBuilder: (context, index) {
                                          final id = items[index];
                                          final option =
                                              _sharedMixOptions.firstWhere(
                                                  (opt) => opt['id'] == id,
                                                  orElse: () => {});
                                          if (option.isEmpty)
                                            return const SizedBox.shrink();

                                          final isSelected =
                                              _selectedMixes.contains(id);

                                          return GestureDetector(
                                            onTap: () => _toggleMix(
                                                id, option['asset'] as String),
                                            child: _buildMixIconItem(
                                              option['icon'] as IconData,
                                              option['label'] as String,
                                              isSelected,
                                            ),
                                          );
                                        },
                                      );
                                    }).toList(),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        // 하단 버튼
                        SafeArea(
                          top: false,
                          child: Row(
                            children: [
                              Expanded(
                                child: ElevatedButton(
                                  onPressed: () {
                                    _showSaveAsDialog();
                                  },
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.white,
                                    foregroundColor: Colors.black,
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 16),
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(24)),
                                  ),
                                  child: const Text('다른 이름으로 저장',
                                      style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15)),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: ElevatedButton(
                                  onPressed: () async {
                                    final mixName = await _sleepLabService
                                        .buildUniqueCustomMixTitle(
                                            '${widget.theme.title} 믹스');
                                    await _sleepLabService.saveCustomMix(
                                      title: mixName,
                                      baseTheme: widget.theme,
                                      mixIds: _selectedMixes.toList(),
                                      volumes: _mixVolumes,
                                    );
                                    if (mounted) {
                                      final customTheme =
                                          _buildCustomTheme(mixName);
                                      Navigator.pop(context, {
                                        'theme': customTheme,
                                        'mixes': _selectedMixes.toList(),
                                        'volumes': _mixVolumes,
                                      });
                                    }
                                  },
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF4C58D2),
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 16),
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(24)),
                                  ),
                                  child: const Text('저장',
                                      style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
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

  Future<void> _showSaveAsDialog() async {
    final controller = TextEditingController(text: '${widget.theme.title} 믹스');
    final title = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1C2236),
          title:
              const Text('다른 이름으로 저장', style: TextStyle(color: Colors.white)),
          content: TextField(
            controller: controller,
            style: const TextStyle(color: Colors.white),
            decoration: const InputDecoration(
              hintText: '믹스 이름을 입력하세요',
              hintStyle: TextStyle(color: Colors.white54),
              enabledBorder: UnderlineInputBorder(
                  borderSide: BorderSide(color: Colors.white24)),
              focusedBorder: UnderlineInputBorder(
                  borderSide: BorderSide(color: Colors.white)),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('취소', style: TextStyle(color: Colors.white54)),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, controller.text),
              child: const Text('저장',
                  style: TextStyle(
                      color: Color(0xFF4C58D2), fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );

    if (title != null && title.trim().isNotEmpty) {
      final customMixTitle = title.trim();
      await _sleepLabService.saveCustomMix(
        title: customMixTitle,
        baseTheme: widget.theme,
        mixIds: _selectedMixes.toList(),
        volumes: _mixVolumes,
      );
      if (mounted) {
        final customTheme = _buildCustomTheme(customMixTitle);
        Navigator.pop(context, {
          'theme': customTheme,
          'mixes': _selectedMixes.toList(),
          'volumes': _mixVolumes,
        });
      }
    }
  }

  SleepThemeContent _buildCustomTheme(String title) {
    return SleepThemeContent(
      id: 'custom_mix_${DateTime.now().millisecondsSinceEpoch}',
      title: title,
      imageAsset: widget.theme.imageAsset,
      videoAsset: widget.theme.videoAsset,
      audioAsset: widget.theme.audioAsset,
      isPremium: false,
      isUnlocked: true,
      category: 'Mix',
      description: '커스텀 믹스',
      ambienceLabel: title,
      recommendedFor: '집중, 수면',
      loopMinutes: 60,
      previewSeconds: 12,
      benefits: const ['수면 유도'],
      unlockedUntil: null,
    );
  }

  Future<void> _showVolumeControlSheet() async {
    if (_selectedMixes.isEmpty) return;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1C2236),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('수정',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.bold)),
                        Row(
                          children: [
                            TextButton(
                              onPressed: () {
                                setSheetState(() {
                                  for (final id in _selectedMixes) {
                                    _mixVolumes[id] = 0.4;
                                    _mixPlayers[id]?.setVolume(0.4);
                                  }
                                });
                              },
                              child: const Text('다시 설정하기',
                                  style: TextStyle(
                                      color: Colors.white70,
                                      decoration: TextDecoration.underline)),
                            ),
                            IconButton(
                              icon: const Icon(Icons.close,
                                  color: Colors.white70),
                              onPressed: () => Navigator.pop(context),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: _selectedMixes.length,
                        itemBuilder: (context, index) {
                          final mixId = _selectedMixes.elementAt(index);
                          final option = _sharedMixOptions.firstWhere(
                              (opt) => opt['id'] == mixId,
                              orElse: () => {});
                          if (option.isEmpty) return const SizedBox.shrink();

                          final currentVolume = _mixVolumes[mixId] ?? 0.4;

                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(option['icon'] as IconData,
                                            color: Colors.white70, size: 20),
                                        const SizedBox(width: 12),
                                        Text(option['label'] as String,
                                            style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 16)),
                                      ],
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline,
                                          color: Colors.white54),
                                      onPressed: () {
                                        setSheetState(() {
                                          _toggleMix(
                                              mixId, option['asset'] as String);
                                        });
                                        setState(() {}); // 배경 화면도 갱신
                                      },
                                    ),
                                  ],
                                ),
                                Row(
                                  children: [
                                    const Icon(Icons.volume_down,
                                        color: Colors.white54, size: 20),
                                    Expanded(
                                      child: SliderTheme(
                                        data: SliderTheme.of(context).copyWith(
                                          activeTrackColor:
                                              const Color(0xFFF59E0B),
                                          inactiveTrackColor: Colors.white24,
                                          thumbColor: Colors.white,
                                          trackHeight: 4,
                                        ),
                                        child: Slider(
                                          value: currentVolume,
                                          min: 0.0,
                                          max: 1.0,
                                          onChanged: (val) {
                                            setSheetState(() {
                                              _mixVolumes[mixId] = val;
                                            });
                                            _mixPlayers[mixId]?.setVolume(val);
                                          },
                                        ),
                                      ),
                                    ),
                                    const Icon(Icons.volume_up,
                                        color: Colors.white54, size: 20),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () => Navigator.pop(context),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24)),
                        ),
                        child: const Text('저장',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 18)),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildMixIconItem(IconData icon, String label, bool isSelected) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: isSelected
                    ? const Color(0xFF3157F2)
                    : Colors.white.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: Colors.white, size: 22),
            ),
            if (isSelected)
              Positioned(
                top: 0,
                right: -2,
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: const BoxDecoration(
                    color: Colors.orange,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.check, color: Colors.white, size: 10),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white70, fontSize: 12),
          maxLines: 2,
        ),
      ],
    );
  }
}

class _SleepThemeCard extends StatelessWidget {
  const _SleepThemeCard({
    required this.theme,
    required this.isDark,
    required this.isSelected,
    required this.isPlaying,
    required this.onTap,
    required this.onPreviewTap,
  });

  final SleepThemeContent theme;
  final bool isDark;
  final bool isSelected;
  final bool isPlaying;
  final VoidCallback onTap;
  final VoidCallback onPreviewTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: AspectRatio(
              aspectRatio: 1,
              child: Stack(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      image: DecorationImage(
                        image: AssetImage(theme.imageAsset),
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            Colors.black.withOpacity(0.4),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 10,
                    left: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.38),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        theme.isPremium ? 'PREMIUM' : 'FREE',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 10,
                    right: 10,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (theme.isPremium && !theme.isUnlocked)
                          const Padding(
                            padding: EdgeInsets.only(right: 6),
                            child: Icon(Icons.lock_rounded,
                                color: Color(0xFFFACC15), size: 18),
                          ),
                        if (isSelected)
                          const Icon(Icons.check_circle_rounded,
                              color: Color(0xFF5EEAD4), size: 20),
                      ],
                    ),
                  ),
                  Positioned(
                    bottom: 10,
                    right: 10,
                    child: GestureDetector(
                      onTap: onPreviewTap,
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.5),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          isPlaying
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            theme.title,
            style: TextStyle(
              color: isDark ? Colors.white : Colors.black,
              fontSize: 16,
              fontWeight: FontWeight.bold,
              letterSpacing: -0.5,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Text(
            theme.category,
            style: TextStyle(
              color: isDark ? Colors.white54 : Colors.black54,
              fontSize: 13,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class SleepModeScreen extends StatefulWidget {
  const SleepModeScreen({
    super.key,
    required this.themeName,
    required this.imagePath,
    required this.videoPath,
    required this.ambienceLabel,
    required this.nextAlarmLabel,
    this.initialMixIds = const [],
  });

  final String themeName;
  final String imagePath;
  final String videoPath;
  final String ambienceLabel;
  final String nextAlarmLabel;
  final List<String> initialMixIds;

  @override
  State<SleepModeScreen> createState() => _SleepModeScreenState();
}

class _SleepModeScreenState extends State<SleepModeScreen>
    with TickerProviderStateMixin {
  late Timer _timer;
  DateTime _now = DateTime.now();
  bool _isLongPressing = false;
  double _currentDb = -160.0;
  final SleepLabService _sleepLabService = SleepLabService();

  late String _themeName;
  late String _imagePath;
  late String _ambienceLabel;
  late String _audioAsset;
  late String _videoAsset = '';
  final AudioPlayer _audioPlayer = AudioPlayer();
  final Map<String, AudioPlayer> _mixPlayers = {};
  List<String> _activeMixIds = [];
  VideoPlayerController? _videoPlayerController;

  late AnimationController _breathController;
  late Animation<double> _breathAnimation;

  late AnimationController _wakeUpController;

  double get _displayDb => _mapRecorderDbToUiDb(_currentDb);

  @override
  void initState() {
    super.initState();
    _themeName = widget.themeName;
    _imagePath = widget.imagePath;
    _videoAsset = widget.videoPath;
    _ambienceLabel = widget.ambienceLabel;
    _activeMixIds = List.from(widget.initialMixIds);

    _breathController = AnimationController(
      duration: const Duration(seconds: 4),
      vsync: this,
    )..repeat(reverse: true);
    _breathAnimation = Tween<double>(begin: 0.98, end: 1.01).animate(
      CurvedAnimation(parent: _breathController, curve: Curves.easeInOut),
    );

    _wakeUpController = AnimationController(
      duration: const Duration(seconds: 2),
      vsync: this,
    );

    _wakeUpController.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _handleWakeUp();
      }
    });

    _initAudio();

    _timer = Timer.periodic(_sleepDbRefreshInterval, (_) async {
      final db = await _sleepLabService.getCurrentDb();
      if (mounted) {
        setState(() {
          _now = DateTime.now();
          _currentDb = db;
        });
      }
    });
  }

  Future<void> _initAudio() async {
    final themes = await _sleepLabService.loadThemes();
    if (themes.isEmpty) return;
    final theme = themes.firstWhere((t) => t.title == _themeName,
        orElse: () => themes.first);
    _audioAsset = theme.audioAsset;
    _videoAsset = theme.videoAsset;

    await _configureSleepAudioPlayer(_audioPlayer);
    final activeSession = await _sleepLabService.getActiveSession();
    if (activeSession == null) {
      await _sleepLabService.saveSleepSessionStart(theme);
    } else {
      if (activeSession['themeId']?.toString() != theme.id) {
        await _sleepLabService.updateActiveSessionTheme(theme);
      }
      await _sleepLabService.ensureCaptureStarted(theme);
    }

    await _playCurrentTheme();
    await _playCurrentVideo();
    await _playMixes();
    final db = await _sleepLabService.getCurrentDb();
    if (mounted) {
      setState(() {
        _currentDb = db;
      });
    }
  }

  Future<void> _playCurrentVideo() async {
    if (_videoPlayerController != null) {
      await _videoPlayerController!.dispose();
      _videoPlayerController = null;
    }

    if (_videoAsset.isNotEmpty) {
      _videoPlayerController = VideoPlayerController.asset(
        _videoAsset,
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      )
        ..setLooping(true)
        ..setVolume(0.0); // 배경 영상은 소리 없음

      try {
        await _videoPlayerController!.initialize();
        await _videoPlayerController!.play();
        if (mounted) {
          setState(() {});
        }
      } catch (e) {
        debugPrint('Error playing video: $e');
      }
    }
  }

  Future<void> _playCurrentTheme() async {
    await _audioPlayer.stop();
    if (_audioAsset.isNotEmpty) {
      try {
        final assetPath = _audioAsset.replaceFirst('assets/', '');
        await _configureSleepAudioPlayer(_audioPlayer);
        await _audioPlayer.setReleaseMode(ReleaseMode.loop);
        await _audioPlayer.setVolume(0.65);
        await _audioPlayer.play(AssetSource(assetPath));
      } catch (e) {
        debugPrint('Error playing audio: $e');
      }
    }
  }

  Future<void> _playMixes() async {
    // 기존 재생 중인 믹스 정지 및 해제
    for (final player in _mixPlayers.values) {
      await player.stop();
      await player.dispose();
    }
    _mixPlayers.clear();

    final customVolumes =
        await _sleepLabService.getMixVolumesForCustomMix(_themeName) ?? {};

    for (final mixId in _activeMixIds) {
      final option = _sharedMixOptions.firstWhere((opt) => opt['id'] == mixId,
          orElse: () => {});
      if (option.isNotEmpty) {
        final asset = option['asset'] as String;
        final player = AudioPlayer();
        _mixPlayers[mixId] = player;

        try {
          final assetPath = asset.replaceFirst('assets/', '');
          await _configureSleepAudioPlayer(player);
          await player.setReleaseMode(ReleaseMode.loop);

          final volume = customVolumes[mixId] ?? 0.4;
          await player.setVolume(volume);

          await player.play(AssetSource(assetPath));
        } catch (e) {
          debugPrint('Error playing mix $mixId: $e');
        }
      }
    }
  }

  @override
  void dispose() {
    _timer.cancel();
    _breathController.dispose();
    _wakeUpController.dispose();
    _audioPlayer.dispose();
    for (final player in _mixPlayers.values) {
      player.dispose();
    }
    _videoPlayerController?.dispose();
    super.dispose();
  }

  bool _isDialogShowing = false;

  void _resetWakeUpGesture() {
    if (mounted) {
      setState(() => _isLongPressing = false);
    }
    if (_wakeUpController.value > 0) {
      _wakeUpController.reverse();
    }
  }

  Future<void> _handleWakeUp() async {
    if (_isDialogShowing) return;

    final activeSession = await _sleepLabService.getActiveSession();
    final startedAtMillis = activeSession?['startedAt'] as int?;
    final startedAt = startedAtMillis == null
        ? DateTime.now()
        : DateTime.fromMillisecondsSinceEpoch(startedAtMillis);
    final elapsedMinutes = DateTime.now().difference(startedAt).inMinutes;

    if (elapsedMinutes < 10 && mounted) {
      _isDialogShowing = true;
      _resetWakeUpGesture();

      final shouldExit = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text(
            '분석하기엔 너무 짧음',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
          content: const Text(
            '완전한 수면 분석에는 최소 10분이 필요합니다.\n지금 종료하거나 계속 수면 분석을 이어갈 수 있습니다.',
            style: TextStyle(color: Colors.white70),
            textAlign: TextAlign.center,
          ),
          actions: [
            Column(
              children: [
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFF59E0B),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16)),
                    ),
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text(
                      '계속 수면 분석',
                      style: TextStyle(
                          color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: TextButton(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: const BorderSide(color: Colors.white24),
                      ),
                    ),
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('지금 종료',
                        style: TextStyle(color: Colors.white)),
                  ),
                ),
              ],
            ),
          ],
        ),
      );

      _isDialogShowing = false;

      if (shouldExit != true) {
        return;
      }
    }

    final report = await _sleepLabService.recordWakeReport();
    if (!mounted) return;

    if (report.totalMinutes < 10) {
      Navigator.pop(context);
    } else {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => const WakeUpSummaryScreen(),
        ),
      );
    }
  }

  void _showSoundMusicSheet(BuildContext context) async {
    if (!context.mounted) return;

    // 기존 오디오/비디오 일시정지 (미리듣기 시 혼선 방지)
    await _audioPlayer.pause();
    if (_videoPlayerController != null) {
      await _videoPlayerController!.pause();
    }
    for (final player in _mixPlayers.values) {
      await player.pause();
    }

    // 전체화면 사운드 선택기로 이동
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => const FullScreenThemePicker(),
        fullscreenDialog: true,
      ),
    );

    if (result != null && mounted) {
      SleepThemeContent? selectedTheme;
      List<String> selectedMixes = [];

      if (result is Map) {
        selectedTheme = result['theme'] as SleepThemeContent?;
        selectedMixes =
            (result['mixes'] as List<dynamic>?)?.cast<String>() ?? [];
      } else if (result is SleepThemeContent) {
        selectedTheme = result;
        if (selectedTheme.id.startsWith('custom_mix_')) {
          selectedMixes =
              await _sleepLabService.getMixIdsForCustomMix(selectedTheme.id);
        }
      }

      if (selectedTheme != null) {
        final theme = selectedTheme;
        setState(() {
          _themeName = theme.title;
          _imagePath = theme.imageAsset;
          _videoAsset = theme.videoAsset;
          _ambienceLabel = theme.ambienceLabel;
          _audioAsset = theme.audioAsset;
          _activeMixIds = selectedMixes;
        });

        final activeSession = await _sleepLabService.getActiveSession();
        if (activeSession == null) {
          await _sleepLabService.saveSleepSessionStart(theme);
        } else {
          await _sleepLabService.updateActiveSessionTheme(theme);
          await _sleepLabService.ensureCaptureStarted(theme);
        }
        await _sleepLabService.saveLastPlayed(theme.id, selectedMixes);
        await _playCurrentTheme();
        await _playCurrentVideo();
        await _playMixes();
      }
    } else if (mounted) {
      // 선택하지 않고 취소(뒤로가기)한 경우 기존 재생 재개
      await _audioPlayer.resume();
      if (_videoPlayerController != null) {
        await _videoPlayerController!.play();
      }
      for (final player in _mixPlayers.values) {
        await player.resume();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // 시스템바를 투명하고 흰색 아이콘으로 설정
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ));

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
      ),
      child: PopScope(
        canPop: false, // 시스템 뒤로가기 방지
        child: Scaffold(
          backgroundColor: Colors.black,
          body: Stack(
            fit: StackFit.expand,
            children: [
              // 배경 이미지 또는 비디오
              if (_videoPlayerController != null &&
                  _videoPlayerController!.value.isInitialized)
                Positioned.fill(
                  child: FittedBox(
                    fit: BoxFit.cover,
                    child: SizedBox(
                      width: _videoPlayerController!.value.size.width,
                      height: _videoPlayerController!.value.size.height,
                      child: VideoPlayer(_videoPlayerController!),
                    ),
                  ),
                )
              else
                Positioned.fill(
                  child: Image.asset(
                    _imagePath,
                    fit: BoxFit.cover,
                  ),
                ),
              // 이미지/비디오 어둡게 처리 (명확하게 보이도록 블러 제거)
              Positioned.fill(
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withOpacity(0.3),
                        Colors.black.withOpacity(0.6),
                      ],
                    ),
                  ),
                ),
              ),
              // 전체 화면 음파 애니메이션 배경
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: _breathController,
                  builder: (context, child) {
                    return CustomPaint(
                      painter: WavePainter(isFullScreen: true),
                    );
                  },
                ),
              ),
              // 전경 UI
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 32, 24, 18),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.mic_rounded,
                                  color: Colors.green, size: 20),
                              const SizedBox(width: 8),
                              Text(
                                '${_displayDb.toStringAsFixed(1)} dB',
                                style: const TextStyle(
                                    color: Colors.green,
                                    fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                          IconButton(
                            onPressed: () {
                              _showSoundMusicSheet(context);
                            },
                            icon: const Icon(Icons.more_vert,
                                color: Colors.white),
                          ),
                        ],
                      ),
                      const Spacer(flex: 1), // 위쪽 여백은 작게
                      AnimatedBuilder(
                        animation: _breathAnimation,
                        builder: (context, child) {
                          return Transform.scale(
                            scale: _breathAnimation.value,
                            child: Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    DateFormat('hh:mm').format(_now),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 80,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -2.0,
                                    ),
                                  ),
                                  Text(
                                    DateFormat('a', 'ko').format(_now),
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 24,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                      const Spacer(flex: 3), // 아래쪽 여백은 크게 (시간을 위로 올림)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 18, vertical: 14),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.alarm, color: Colors.white54, size: 20),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    '다음 알람',
                                    style: TextStyle(
                                        color: Colors.white70, fontSize: 14),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    widget.nextAlarmLabel,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      GestureDetector(
                        onTap: () {
                          _showSoundMusicSheet(context);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 18, vertical: 14),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.08),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.music_note_rounded,
                                      color: Colors.white54, size: 20),
                                  const SizedBox(width: 12),
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        '사운드 & 음악',
                                        style: TextStyle(
                                            color: Colors.white70,
                                            fontSize: 14),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        _themeName,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              const Icon(Icons.chevron_right_rounded,
                                  color: Colors.white54),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 32),
                      GestureDetector(
                        onTapDown: (_) {
                          if (!_isDialogShowing) {
                            setState(() => _isLongPressing = true);
                            _wakeUpController.forward();
                          }
                        },
                        onTapUp: (_) {
                          if (!_isDialogShowing) {
                            _resetWakeUpGesture();
                          }
                        },
                        onTapCancel: () {
                          if (!_isDialogShowing) {
                            _resetWakeUpGesture();
                          }
                        },
                        child: AnimatedBuilder(
                          animation: _wakeUpController,
                          builder: (context, child) {
                            return LayoutBuilder(
                              builder: (context, constraints) {
                                return Container(
                                  width: double.infinity,
                                  height: 64,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(32),
                                    border: Border.all(color: Colors.white24),
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(32),
                                    child: Stack(
                                      children: [
                                        Align(
                                          alignment: Alignment.centerLeft,
                                          child: FractionallySizedBox(
                                            widthFactor:
                                                _wakeUpController.value,
                                            child: Container(
                                              decoration: BoxDecoration(
                                                color: const Color(0xFF5EEAD4)
                                                    .withOpacity(0.4),
                                                borderRadius:
                                                    BorderRadius.circular(32),
                                              ),
                                            ),
                                          ),
                                        ),
                                        Center(
                                          child: Text(
                                            _wakeUpController.value > 0
                                                ? '일어나는 중...'
                                                : '기상',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 18,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        '길게 눌러서 일어나기',
                        style: TextStyle(color: Colors.white54, fontSize: 12),
                      ),
                      SizedBox(
                          height: MediaQuery.of(context).padding.bottom +
                              10), // 하단 여백 추가
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class WavePainter extends CustomPainter {
  final bool isFullScreen;

  WavePainter({this.isFullScreen = false});

  @override
  void paint(Canvas canvas, Size size) {
    if (isFullScreen) {
      // 몽환적인 전체 배경 음파 (수면 보조 효과) - 위로 올림
      _drawWave(canvas, size, const Color(0xFF5EEAD4).withOpacity(0.15), 3.0,
          1.2, 40, 600, -80);
      _drawWave(canvas, size, const Color(0xFFFFD60A).withOpacity(0.10), 2.5,
          0.8, 60, 800, -50);
      _drawWave(canvas, size, const Color(0xFF8B5CF6).withOpacity(0.15), 4.0,
          1.5, 30, 500, -20);
    } else {
      // 기존 작은 음파
      _drawWave(canvas, size, const Color(0xFFFFD60A).withOpacity(0.8), 2.0,
          2.0, 20, 500, 0);
      _drawWave(canvas, size, const Color(0xFF5EEAD4).withOpacity(0.4), 1.5,
          2.0, 15, 700, 0);
    }
  }

  void _drawWave(Canvas canvas, Size size, Color color, double strokeWidth,
      double frequency, double amplitude, int speedMs, double yOffset) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..isAntiAlias = true;

    final path = Path();
    final centerY = (size.height / 2) + yOffset;
    path.moveTo(0, centerY);

    final time = DateTime.now().millisecondsSinceEpoch / speedMs;

    for (double i = 0; i <= size.width; i += 2) {
      final x = i / size.width * frequency * math.pi * 2;
      path.lineTo(i, centerY + math.sin(x + time) * amplitude);
    }

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

class FullScreenThemePicker extends ConsumerStatefulWidget {
  const FullScreenThemePicker({super.key});

  @override
  ConsumerState<FullScreenThemePicker> createState() =>
      _FullScreenThemePickerState();
}

class _FullScreenThemePickerState extends ConsumerState<FullScreenThemePicker>
    with SingleTickerProviderStateMixin {
  final SleepLabService _sleepLabService = SleepLabService();
  final AudioPlayer _previewPlayer = AudioPlayer();
  Future<List<SleepThemeContent>>? _themesFuture;
  String? _playingThemeId;
  Timer? _previewStopTimer;
  late TabController _tabController;

  String _selectedCategory = '모두';
  int _currentTabIndex = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _tabController.addListener(() {
      if (mounted) {
        setState(() {
          _currentTabIndex = _tabController.index;
        });
      }
    });
    _themesFuture = _sleepLabService.loadThemes();
    _previewPlayer.onPlayerComplete.listen((_) {
      if (mounted) {
        setState(() {
          _playingThemeId = null;
        });
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _previewPlayer.dispose();
    _previewStopTimer?.cancel();
    super.dispose();
  }

  void _reloadThemes() {
    setState(() {
      _themesFuture = _sleepLabService.loadThemes();
    });
  }

  void _showCustomMixOptions(SleepThemeContent theme) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1C2236),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                theme.title,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 18),
              ListTile(
                leading: const Icon(Icons.edit_rounded, color: Colors.white),
                title: const Text('믹스 이름 수정',
                    style: TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.pop(context);
                  _showEditCustomMixDialog(theme);
                },
              ),
              ListTile(
                leading:
                    const Icon(Icons.delete_outline_rounded, color: Colors.red),
                title: const Text('삭제하기', style: TextStyle(color: Colors.red)),
                onTap: () async {
                  Navigator.pop(context);
                  await _deleteCustomMix(theme);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showEditCustomMixDialog(SleepThemeContent theme) async {
    final controller = TextEditingController(text: theme.title);
    final title = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1C2236),
        title: const Text('믹스 이름 수정', style: TextStyle(color: Colors.white)),
        content: TextField(
          controller: controller,
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            hintText: '새 믹스 이름',
            hintStyle: TextStyle(color: Colors.white54),
            enabledBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: Colors.white24)),
            focusedBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: Colors.white)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('취소', style: TextStyle(color: Colors.white54)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('저장',
                style: TextStyle(
                    color: Color(0xFF4C58D2), fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (!mounted) return;
    final trimmed = title?.trim();
    if (trimmed != null && trimmed.isNotEmpty && trimmed != theme.title) {
      await _sleepLabService.updateCustomMix(mixId: theme.id, title: trimmed);
      _reloadThemes();
    }
  }

  Future<void> _deleteCustomMix(SleepThemeContent theme) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1C2236),
        title: const Text('믹스 삭제', style: TextStyle(color: Colors.white)),
        content: Text('${theme.title} 믹스를 삭제하시겠습니까?',
            style: const TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('취소', style: TextStyle(color: Colors.white54)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('삭제',
                style:
                    TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await _sleepLabService.deleteCustomMix(theme.id);
      _reloadThemes();
    }
  }

  Future<void> _playPreview(SleepThemeContent theme) async {
    if (theme.audioAsset.isEmpty) return;

    if (_playingThemeId == theme.id) {
      await _previewPlayer.stop();
      if (mounted) {
        setState(() {
          _playingThemeId = null;
        });
      }
      return;
    }

    await _previewPlayer.stop();
    _previewStopTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _playingThemeId = theme.id;
    });

    final assetPath = theme.audioAsset.replaceFirst('assets/', '');
    try {
      await _previewPlayer.play(AssetSource(assetPath), volume: 0.88);
      if (theme.previewSeconds > 0) {
        _previewStopTimer =
            Timer(Duration(seconds: theme.previewSeconds), () async {
          await _previewPlayer.stop();
          if (mounted) {
            setState(() {
              _playingThemeId = null;
            });
          }
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _playingThemeId = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xFF10192B), // 어두운 테마 배경
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back, color: Colors.white),
            onPressed: () => Navigator.pop(context),
          ),
          title: TabBar(
            controller: _tabController,
            isScrollable: true,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white54,
            indicatorColor: Colors.transparent,
            dividerColor: Colors.transparent,
            tabAlignment: TabAlignment.start,
            labelStyle:
                const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            unselectedLabelStyle:
                const TextStyle(fontSize: 16, fontWeight: FontWeight.normal),
            tabs: const [
              Tab(text: '소리'),
              Tab(text: '음악'),
              Tab(text: '혼합'),
              Tab(text: '스토리'),
            ],
          ),
        ),
        body: FutureBuilder<List<SleepThemeContent>>(
          future: _themesFuture,
          builder: (context, snapshot) {
            if (!snapshot.hasData)
              return const Center(child: CircularProgressIndicator());
            final themes = snapshot.data!;

            final soundThemes = themes
                .where((t) =>
                    t.category == 'Sound' ||
                    t.category == 'Silent' ||
                    t.category.isEmpty)
                .toList();
            final musicThemes =
                themes.where((t) => t.category == 'Music').toList();
            final mixThemes = themes.where((t) => t.category == 'Mix').toList();
            final storyThemes =
                themes.where((t) => t.category == 'Story').toList();

            if (soundThemes.isEmpty && themes.isNotEmpty)
              soundThemes.addAll(themes);

            return Column(
              children: [
                // 서브 카테고리 필터 (소리 탭일 때만 표시)
                AnimatedSize(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeInOut,
                  alignment: Alignment.topCenter,
                  child: _currentTabIndex == 0
                      ? SizedBox(
                          height: 56.0,
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16.0, vertical: 4.0),
                            child: Row(
                              children: ['최근', '모두', '비', '자연', '생활', 'ASMR']
                                  .map((cat) {
                                final isSelected = cat == _selectedCategory;
                                return GestureDetector(
                                  onTap: () =>
                                      setState(() => _selectedCategory = cat),
                                  child: Padding(
                                    padding: const EdgeInsets.only(right: 24),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          cat,
                                          style: TextStyle(
                                            color: isSelected
                                                ? Colors.white
                                                : Colors.white54,
                                            fontSize: 16,
                                            fontWeight: isSelected
                                                ? FontWeight.bold
                                                : FontWeight.normal,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        if (isSelected)
                                          Container(
                                            width: 16,
                                            height: 2,
                                            color: Colors.white,
                                          ),
                                      ],
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                        )
                      : const SizedBox(width: double.infinity, height: 0.0),
                ),
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      _buildGrid(soundThemes),
                      _buildGrid(musicThemes),
                      _buildGrid(mixThemes),
                      _buildGrid(storyThemes),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildGrid(List<SleepThemeContent> themes) {
    // 실제 앱에서는 _selectedCategory 에 따라 themes 를 필터링해야 함

    return GridView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 16,
        mainAxisSpacing: 24,
        childAspectRatio: 0.78,
      ),
      itemCount: themes.length,
      itemBuilder: (context, index) {
        final theme = themes[index];
        final isPlaying = _playingThemeId == theme.id;

        return GestureDetector(
          onTap: () async {
            // 선택 시 상세 믹스 화면으로 이동
            final result = await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => ThemeMixDetailScreen(theme: theme),
              ),
            );
            if (result != null && mounted) {
              Navigator.pop(context, result);
            }
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AspectRatio(
                  aspectRatio: 1,
                  child: Stack(
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          image: DecorationImage(
                            image: AssetImage(theme.imageAsset),
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(20),
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.transparent,
                                Colors.black.withOpacity(0.4),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (theme.id.startsWith('custom_mix_'))
                        Positioned(
                          top: 8,
                          right: 8,
                          child: GestureDetector(
                            onTap: () => _showCustomMixOptions(theme),
                            child: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: Colors.black.withOpacity(0.55),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.more_vert_rounded,
                                  color: Colors.white, size: 20),
                            ),
                          ),
                        ),
                      // 미리듣기 버튼
                      Positioned(
                        bottom: 10,
                        right: 10,
                        child: GestureDetector(
                          onTap: () => _playPreview(theme),
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.5),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                theme.title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              Text(
                theme.category.isNotEmpty ? theme.category : '소리',
                style: const TextStyle(
                  color: Colors.white54,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
