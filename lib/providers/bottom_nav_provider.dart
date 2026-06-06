import 'package:flutter_riverpod/flutter_riverpod.dart';

final bottomNavProvider = StateProvider<int>((ref) => 0);

class SleepSessionState {
  final bool isActive;
  final String themeName;
  final String imagePath;
  final String soundPath;
  final String category;
  final String ambienceLabel;
  final bool snoreAnalysisEnabled;
  final DateTime? startedAt;

  const SleepSessionState({
    required this.isActive,
    required this.themeName,
    required this.imagePath,
    required this.soundPath,
    required this.category,
    required this.ambienceLabel,
    required this.snoreAnalysisEnabled,
    required this.startedAt,
  });

  const SleepSessionState.initial()
      : isActive = false,
        themeName = '선택된 테마 없음',
        imagePath = 'assets/images/illustration/moon.webp',
        soundPath = '',
        category = '대기',
        ambienceLabel = '분석 준비 중',
        snoreAnalysisEnabled = true,
        startedAt = null;

  SleepSessionState copyWith({
    bool? isActive,
    String? themeName,
    String? imagePath,
    String? soundPath,
    String? category,
    String? ambienceLabel,
    bool? snoreAnalysisEnabled,
    DateTime? startedAt,
    bool clearStartedAt = false,
  }) {
    return SleepSessionState(
      isActive: isActive ?? this.isActive,
      themeName: themeName ?? this.themeName,
      imagePath: imagePath ?? this.imagePath,
      soundPath: soundPath ?? this.soundPath,
      category: category ?? this.category,
      ambienceLabel: ambienceLabel ?? this.ambienceLabel,
      snoreAnalysisEnabled: snoreAnalysisEnabled ?? this.snoreAnalysisEnabled,
      startedAt: clearStartedAt ? null : (startedAt ?? this.startedAt),
    );
  }
}

final sleepSessionProvider =
    StateProvider<SleepSessionState>((ref) => const SleepSessionState.initial());
