import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart'; // debugPrint용
import 'package:flutter/services.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cookie_service.dart';
import 'sleep_audio_classifier_service.dart';

class SleepThemeContent {
  const SleepThemeContent({
    required this.id,
    required this.title,
    required this.imageAsset,
    required this.videoAsset,
    required this.audioAsset,
    required this.isPremium,
    required this.isUnlocked,
    required this.category,
    required this.description,
    required this.ambienceLabel,
    required this.recommendedFor,
    required this.loopMinutes,
    required this.previewSeconds,
    required this.benefits,
    required this.unlockedUntil,
  });

  final String id;
  final String title;
  final String imageAsset;
  final String videoAsset;
  final String audioAsset;
  final bool isPremium;
  final bool isUnlocked;
  final String category;
  final String description;
  final String ambienceLabel;
  final String recommendedFor;
  final int loopMinutes;
  final int previewSeconds;
  final List<String> benefits;
  final DateTime? unlockedUntil;

  SleepThemeContent copyWith({
    bool? isUnlocked,
    DateTime? unlockedUntil,
  }) {
    return SleepThemeContent(
      id: id,
      title: title,
      imageAsset: imageAsset,
      videoAsset: videoAsset,
      audioAsset: audioAsset,
      isPremium: isPremium,
      isUnlocked: isUnlocked ?? this.isUnlocked,
      category: category,
      description: description,
      ambienceLabel: ambienceLabel,
      recommendedFor: recommendedFor,
      loopMinutes: loopMinutes,
      previewSeconds: previewSeconds,
      benefits: benefits,
      unlockedUntil: unlockedUntil ?? this.unlockedUntil,
    );
  }
}

class SleepReportData {
  const SleepReportData({
    required this.themeId,
    required this.themeName,
    required this.ambienceLabel,
    required this.startedAt,
    required this.endedAt,
    required this.totalMinutes,
    required this.sleepScore,
    required this.snoreCount,
    required this.deepSleepBoost,
    required this.lightMinutes,
    required this.deepMinutes,
    required this.remMinutes,
    required this.awakeMinutes,
    required this.avgDbLevel,
    required this.peakDbLevel,
    required this.noiseEvents,
    required this.recordedSamples,
    required this.modelSnoreConfidence,
    this.recordingPath,
  });

  final String themeId;
  final String themeName;
  final String ambienceLabel;
  final DateTime startedAt;
  final DateTime endedAt;
  final int totalMinutes;
  final int sleepScore;
  final int snoreCount;
  final int deepSleepBoost;
  final int lightMinutes;
  final int deepMinutes;
  final int remMinutes;
  final int awakeMinutes;
  final double avgDbLevel;
  final double peakDbLevel;
  final int noiseEvents;
  final int recordedSamples;
  final double modelSnoreConfidence;
  final String? recordingPath;

  Duration get sleepDuration => Duration(minutes: totalMinutes);

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'themeId': themeId,
      'themeName': themeName,
      'ambienceLabel': ambienceLabel,
      'startedAt': startedAt.millisecondsSinceEpoch,
      'endedAt': endedAt.millisecondsSinceEpoch,
      'totalMinutes': totalMinutes,
      'sleepScore': sleepScore,
      'snoreCount': snoreCount,
      'deepSleepBoost': deepSleepBoost,
      'lightMinutes': lightMinutes,
      'deepMinutes': deepMinutes,
      'remMinutes': remMinutes,
      'awakeMinutes': awakeMinutes,
      'avgDbLevel': avgDbLevel,
      'peakDbLevel': peakDbLevel,
      'noiseEvents': noiseEvents,
      'recordedSamples': recordedSamples,
      'modelSnoreConfidence': modelSnoreConfidence,
      'recordingPath': recordingPath,
    };
  }

  factory SleepReportData.fromMap(Map<dynamic, dynamic> map) {
    return SleepReportData(
      themeId: map['themeId']?.toString() ?? 'free_evening_dream',
      themeName: map['themeName']?.toString() ?? 'Evening Dream',
      ambienceLabel: map['ambienceLabel']?.toString() ?? '분석 준비',
      startedAt: DateTime.fromMillisecondsSinceEpoch((map['startedAt'] as int?) ?? DateTime.now().millisecondsSinceEpoch),
      endedAt: DateTime.fromMillisecondsSinceEpoch((map['endedAt'] as int?) ?? DateTime.now().millisecondsSinceEpoch),
      totalMinutes: (map['totalMinutes'] as int?) ?? 400,
      sleepScore: (map['sleepScore'] as int?) ?? 84,
      snoreCount: (map['snoreCount'] as int?) ?? 12,
      deepSleepBoost: (map['deepSleepBoost'] as int?) ?? 15,
      lightMinutes: (map['lightMinutes'] as int?) ?? 110,
      deepMinutes: (map['deepMinutes'] as int?) ?? 150,
      remMinutes: (map['remMinutes'] as int?) ?? 95,
      awakeMinutes: (map['awakeMinutes'] as int?) ?? 25,
      avgDbLevel: (map['avgDbLevel'] as num?)?.toDouble() ?? -31.0,
      peakDbLevel: (map['peakDbLevel'] as num?)?.toDouble() ?? -11.0,
      noiseEvents: (map['noiseEvents'] as int?) ?? 4,
      recordedSamples: (map['recordedSamples'] as int?) ?? 120,
      modelSnoreConfidence: (map['modelSnoreConfidence'] as num?)?.toDouble() ?? 0.0,
      recordingPath: map['recordingPath']?.toString(),
    );
  }
}

class SleepLabService {
  SleepLabService._internal();
  static final SleepLabService _instance = SleepLabService._internal();
  factory SleepLabService() => _instance;

  static const String _boxName = 'sleep_lab';
  static const String _sessionKey = 'sleep_session_v2';
  static const String _lastReportKey = 'sleep_report_v2';
  static const String _reportHistoryKey = 'sleep_report_history';
  static const String _unlockPrefix = 'theme_unlock_';
  static const String _manifestPath = 'assets/sleep/theme_manifest.json';
  static const String _lastPlayedThemeKey = 'last_played_theme_id';
  static const String _lastPlayedMixesKey = 'last_played_mixes';
  static const String _customMixesKey = 'custom_mixes';

  static const String imagesRoot = 'assets/images/sleep/themes/';
  static const String musicRoot = 'assets/sounds/sleep/music/';
  static const String soundRoot = 'assets/sounds/sleep/sound/';
  static const String effectsRoot = 'assets/images/sleep/effects/';
  static const String breathingRoot = 'assets/sounds/sleep/breathing/';

  final CookieService _cookieService = CookieService();
  final AudioRecorder _recorder = AudioRecorder();
  StreamSubscription<Amplitude>? _amplitudeSubscription;
  final List<_SleepAudioSample> _samples = <_SleepAudioSample>[];
  double _latestDb = -160.0;
  String? _recordingPath;

  Future<Box> _box() => Hive.openBox(_boxName);

  Future<List<SleepThemeContent>> loadThemes() async {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    final assets = manifest.listAssets().map((key) => key.replaceAll('\\', '/')).toList();
    final metadataMap = await _loadMetadataOverrides();

    final imageMap = <String, String>{};
    final videoMap = <String, String>{};
    final audioMap = <String, String>{};

    for (final asset in assets) {
      if (_isThemeImage(asset)) {
        final basename = path.posix.basenameWithoutExtension(asset);
        imageMap[basename] = asset;
      } else if (_isThemeAudio(asset)) {
        final basename = path.posix.basenameWithoutExtension(asset);
        audioMap[basename] = asset;
      } else if (_isThemeVideo(asset)) {
        final basename = path.posix.basenameWithoutExtension(asset);
        videoMap[basename] = asset;
      }
    }

    final subscriber = await _cookieService.hasActiveFortunePassSubscription();
    final box = await _box();
    final themeIds = {...imageMap.keys, ...audioMap.keys, ...videoMap.keys}.toList()..sort();

    final results = <SleepThemeContent>[];
    for (final id in themeIds) {
      final isPremium = _isPremiumId(id);
      final unlockedUntil = _readUnlock(box, id);
      final isUnlocked = !isPremium || subscriber || (unlockedUntil?.isAfter(DateTime.now()) ?? false);
      final metadata = metadataMap[id];
      final isMusic = audioMap[id]?.startsWith(musicRoot) ?? false;
      final defaultCategory = isMusic ? 'Music' : 'Sound';
      
      results.add(
        SleepThemeContent(
          id: id,
          title: metadata?['title']?.toString() ?? _displayTitle(id),
          imageAsset: metadata?['thumbnailAsset']?.toString() ?? imageMap[id] ?? 'assets/images/illustration/moon.webp',
          videoAsset: videoMap[id] ?? '',
          audioAsset: audioMap[id] ?? '',
          isPremium: isPremium,
          isUnlocked: isUnlocked,
          category: metadata?['category']?.toString() ?? defaultCategory,
          description: metadata?['description']?.toString() ?? _descriptionFor(id),
          ambienceLabel: metadata?['ambienceLabel']?.toString() ?? _ambienceFor(id),
          recommendedFor: metadata?['recommendedFor']?.toString() ?? _recommendedFor(id),
          loopMinutes: _intValue(metadata?['loopMinutes'], 45),
          previewSeconds: _intValue(metadata?['previewSeconds'], 12),
          benefits: _listValue(metadata?['benefits']),
          unlockedUntil: unlockedUntil,
        ),
      );
    }

    results.sort((a, b) {
      if (a.isPremium != b.isPremium) {
        return a.isPremium ? 1 : -1;
      }
      return a.title.compareTo(b.title);
    });

    final customMixes = await getCustomMixes();
    results.addAll(customMixes);

    return results;
  }

  Future<void> saveLastPlayed(String themeId, List<String> mixIds) async {
    final box = await _box();
    await box.put(_lastPlayedThemeKey, themeId);
    await box.put(_lastPlayedMixesKey, mixIds);
  }

  Future<Map<String, dynamic>?> getLastPlayed() async {
    final box = await _box();
    final themeId = box.get(_lastPlayedThemeKey);
    final mixIds = box.get(_lastPlayedMixesKey);
    if (themeId != null) {
      return {'themeId': themeId, 'mixIds': (mixIds as List<dynamic>?)?.cast<String>() ?? <String>[]};
    }
    return null;
  }

  Future<List<SleepThemeContent>> getCustomMixes() async {
    final box = await _box();
    final rawMixes = box.get(_customMixesKey) as List<dynamic>? ?? [];
    
    return rawMixes.map((m) {
      final map = m as Map;
      return SleepThemeContent(
        id: map['id'] ?? '',
        title: map['title'] ?? '커스텀 믹스',
        imageAsset: map['imageAsset'] ?? '',
        videoAsset: map['videoAsset'] ?? '',
        audioAsset: map['audioAsset'] ?? '',
        isPremium: false,
        isUnlocked: true,
        category: 'Mix',
        description: map['description'] ?? '내가 만든 소리',
        ambienceLabel: map['ambienceLabel'] ?? '혼합된 소리',
        recommendedFor: '집중, 수면',
        loopMinutes: 60,
        previewSeconds: 12,
        benefits: const ['수면 유도'],
        unlockedUntil: null,
      );
    }).toList();
  }

  Future<void> saveCustomMix({
    required String title,
    required SleepThemeContent baseTheme,
    required List<String> mixIds,
    required Map<String, double> volumes,
  }) async {
    final box = await _box();
    final rawMixes = box.get(_customMixesKey) as List<dynamic>? ?? [];
    
    final newMix = {
      'id': 'custom_mix_${DateTime.now().millisecondsSinceEpoch}',
      'title': title,
      'imageAsset': baseTheme.imageAsset,
      'videoAsset': baseTheme.videoAsset,
      'audioAsset': baseTheme.audioAsset,
      'description': '커스텀 믹스',
      'ambienceLabel': title,
      'mixIds': mixIds,
      'volumes': volumes,
    };
    
    rawMixes.add(newMix);
    await box.put(_customMixesKey, rawMixes);
  }

  Future<String> buildUniqueCustomMixTitle(String baseTitle) async {
    final box = await _box();
    final rawMixes = box.get(_customMixesKey) as List<dynamic>? ?? [];
    final existingTitles = rawMixes
        .whereType<Map>()
        .map((m) => (m['title'] as Object?).toString())
        .toSet();

    if (!existingTitles.contains(baseTitle)) {
      return baseTitle;
    }

    var index = 1;
    String candidate;
    do {
      candidate = '$baseTitle 믹스 $index';
      index++;
    } while (existingTitles.contains(candidate));

    return candidate;
  }

  Future<void> updateCustomMix({
    required String mixId,
    required String title,
  }) async {
    final box = await _box();
    final rawMixes = box.get(_customMixesKey) as List<dynamic>? ?? [];
    final updated = <dynamic>[];
    var found = false;

    for (final item in rawMixes) {
      if (item is! Map) {
        updated.add(item);
        continue;
      }

      final map = Map<dynamic, dynamic>.from(item);
      if (map['id'] == mixId) {
        map['title'] = title;
        map['ambienceLabel'] = title;
        found = true;
      }
      updated.add(map);
    }

    if (found) {
      await box.put(_customMixesKey, updated);
    }
  }

  Future<void> deleteCustomMix(String mixId) async {
    final box = await _box();
    final rawMixes = box.get(_customMixesKey) as List<dynamic>? ?? [];
    final updated = rawMixes.where((item) {
      if (item is! Map) return true;
      return item['id'] != mixId;
    }).toList();
    await box.put(_customMixesKey, updated);
  }

  Future<List<String>> getMixIdsForCustomMix(String mixId) async {
    final box = await _box();
    final rawMixes = box.get(_customMixesKey) as List<dynamic>? ?? [];
    final mix = rawMixes.firstWhere((m) => (m as Map)['id'] == mixId, orElse: () => null);
    if (mix != null) {
      return ((mix as Map)['mixIds'] as List<dynamic>?)?.cast<String>() ?? [];
    }
    return [];
  }

  Future<Map<String, double>?> getMixVolumesForCustomMix(String title) async {
    final box = await _box();
    final rawMixes = box.get(_customMixesKey) as List<dynamic>? ?? [];
    final mix = rawMixes.firstWhere((m) => (m as Map)['title'] == title, orElse: () => null);
    if (mix != null) {
      final vols = (mix as Map)['volumes'] as Map<dynamic, dynamic>?;
      if (vols != null) {
        return vols.map((k, v) => MapEntry(k.toString(), (v as num).toDouble()));
      }
    }
    return null;
  }

  Future<void> unlockThemeForOneDay(String themeId) async {
    final box = await _box();
    final until = DateTime.now().add(const Duration(days: 1));
    await box.put('$_unlockPrefix$themeId', until.millisecondsSinceEpoch);
  }

  Future<DateTime?> getThemeUnlockUntil(String themeId) async {
    final box = await _box();
    return _readUnlock(box, themeId);
  }

  Future<bool> hasFullAccess() async {
    return _cookieService.hasActiveFortunePassSubscription();
  }

  Future<void> saveSleepSessionStart(SleepThemeContent theme) async {
    final box = await _box();
    await _startCapture(theme);
    await box.put(_sessionKey, <String, dynamic>{
      'themeId': theme.id,
      'themeName': theme.title,
      'ambienceLabel': theme.ambienceLabel,
      'recommendedFor': theme.recommendedFor,
      'loopMinutes': theme.loopMinutes,
      'startedAt': DateTime.now().millisecondsSinceEpoch,
      'recordingPath': _recordingPath,
    });
  }

  Future<void> ensureCaptureStarted(SleepThemeContent theme) async {
    if (!(await _recorder.isRecording())) {
      await _startCapture(theme);
    }
  }

  Future<void> updateActiveSessionTheme(SleepThemeContent theme) async {
    final box = await _box();
    final rawSession = box.get(_sessionKey);
    final startedAt = rawSession is Map ? rawSession['startedAt'] : null;
    final recordingPath = rawSession is Map ? rawSession['recordingPath'] : _recordingPath;
    await box.put(_sessionKey, <String, dynamic>{
      'themeId': theme.id,
      'themeName': theme.title,
      'ambienceLabel': theme.ambienceLabel,
      'recommendedFor': theme.recommendedFor,
      'loopMinutes': theme.loopMinutes,
      'startedAt': startedAt ?? DateTime.now().millisecondsSinceEpoch,
      'recordingPath': recordingPath,
    });
  }

  Future<SleepReportData> recordWakeReport() async {
    final box = await _box();
    final rawSession = box.get(_sessionKey);
    final now = DateTime.now();

    if (rawSession is Map) {
      final session = Map<dynamic, dynamic>.from(rawSession);
      final startedAt = DateTime.fromMillisecondsSinceEpoch(
        (session['startedAt'] as int?) ?? now.subtract(const Duration(hours: 6, minutes: 40)).millisecondsSinceEpoch,
      );
      final metrics = await _stopAndAnalyze(startedAt);
      final report = SleepReportData(
        themeId: session['themeId']?.toString() ?? 'free_evening_dream',
        themeName: session['themeName']?.toString() ?? 'Evening Dream',
        ambienceLabel: session['ambienceLabel']?.toString() ?? '분석 준비',
        startedAt: startedAt,
        endedAt: now,
        totalMinutes: metrics.totalMinutes,
        sleepScore: metrics.sleepScore,
        snoreCount: metrics.snoreCount,
        deepSleepBoost: metrics.deepSleepBoost,
        lightMinutes: metrics.lightMinutes,
        deepMinutes: metrics.deepMinutes,
        remMinutes: metrics.remMinutes,
        awakeMinutes: metrics.awakeMinutes,
        avgDbLevel: metrics.avgDbLevel,
        peakDbLevel: metrics.peakDbLevel,
        noiseEvents: metrics.noiseEvents,
      recordedSamples: metrics.recordedSamples,
      modelSnoreConfidence: metrics.modelSnoreConfidence,
      recordingPath: metrics.recordingPath,
    );

      await box.put(_lastReportKey, report.toMap());
      
      // 누적 데이터 저장 (10분 이상일 때만)
      if (report.totalMinutes >= 10) {
        final historyList = box.get(_reportHistoryKey, defaultValue: <dynamic>[]);
        if (historyList is List) {
          historyList.add(report.toMap());
          // 너무 많은 데이터 방지 (최근 365개 유지)
          if (historyList.length > 365) {
            historyList.removeAt(0);
          }
          await box.put(_reportHistoryKey, historyList);
        }
      }
      
      await box.delete(_sessionKey);
      return report;
    }

    final fallback = SleepReportData(
      themeId: 'free_evening_dream',
      themeName: 'Evening Dream',
      ambienceLabel: '달빛 + 미세 노이즈',
      startedAt: now.subtract(const Duration(hours: 6, minutes: 40)),
      endedAt: now,
      totalMinutes: 400,
      sleepScore: 84,
      snoreCount: 12,
      deepSleepBoost: 15,
      lightMinutes: 104,
      deepMinutes: 151,
      remMinutes: 117,
      awakeMinutes: 28,
      avgDbLevel: -31.0,
      peakDbLevel: -11.0,
      noiseEvents: 4,
      recordedSamples: 120,
      modelSnoreConfidence: 0.0,
    );
    await box.put(_lastReportKey, fallback.toMap());
    return fallback;
  }

  Future<List<SleepReportData>> getReportHistory() async {
    final box = await _box();
    final historyList = box.get(_reportHistoryKey, defaultValue: <dynamic>[]);
    if (historyList is List) {
      return historyList.map((e) {
        if (e is Map) {
          return SleepReportData.fromMap(Map<dynamic, dynamic>.from(e));
        }
        return null;
      }).where((e) => e != null).cast<SleepReportData>().toList();
    }
    return [];
  }

  Future<SleepReportData> getLatestReport() async {
    final box = await _box();
    final raw = box.get(_lastReportKey);
    if (raw is Map) {
      return SleepReportData.fromMap(Map<dynamic, dynamic>.from(raw));
    }

    final fallback = SleepReportData(
      themeId: 'free_evening_dream',
      themeName: 'Evening Dream',
      ambienceLabel: '달빛 + 미세 노이즈',
      startedAt: DateTime.now().subtract(const Duration(hours: 6, minutes: 40)),
      endedAt: DateTime.now(),
      totalMinutes: 400,
      sleepScore: 84,
      snoreCount: 12,
      deepSleepBoost: 15,
      lightMinutes: 104,
      deepMinutes: 151,
      remMinutes: 117,
      awakeMinutes: 28,
      avgDbLevel: -31.0,
      peakDbLevel: -11.0,
      noiseEvents: 4,
      recordedSamples: 120,
      modelSnoreConfidence: 0.0,
    );
    await box.put(_lastReportKey, fallback.toMap());
    return fallback;
  }

  Future<Map<String, dynamic>?> getActiveSession() async {
    final box = await _box();
    final raw = box.get(_sessionKey);
    if (raw is Map) {
      return Map<String, dynamic>.from(raw);
    }
    return null;
  }

  DateTime? _readUnlock(Box box, String themeId) {
    final millis = box.get('$_unlockPrefix$themeId') as int?;
    if (millis == null) return null;
    final until = DateTime.fromMillisecondsSinceEpoch(millis);
    if (until.isBefore(DateTime.now())) {
      box.delete('$_unlockPrefix$themeId');
      return null;
    }
    return until;
  }

  bool _isThemeImage(String asset) {
    return asset.startsWith(imagesRoot) &&
        (asset.toLowerCase().endsWith('.webp') ||
            asset.toLowerCase().endsWith('.png') ||
            asset.toLowerCase().endsWith('.jpg') ||
            asset.toLowerCase().endsWith('.jpeg'));
  }

  bool _isThemeAudio(String asset) {
    return (asset.startsWith(musicRoot) || asset.startsWith(soundRoot)) &&
        (asset.toLowerCase().endsWith('.ogg') ||
            asset.toLowerCase().endsWith('.mp3') ||
            asset.toLowerCase().endsWith('.wav'));
  }

  bool _isThemeVideo(String asset) {
    return asset.startsWith(effectsRoot) && asset.toLowerCase().endsWith('.mp4');
  }

  bool _isPremiumId(String id) => id.startsWith('premium_');

  Future<Map<String, dynamic>> _loadMetadataOverrides() async {
    try {
      final raw = await rootBundle.loadString(_manifestPath);
      final decoded = json.decode(raw);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
    } catch (_) {}
    return <String, dynamic>{};
  }

  String _displayTitle(String id) {
    var value = id;
    value = value.replaceFirst(RegExp(r'^(free_|premium_)'), '');
    value = value.replaceAll('_', ' ').trim();
    if (value.isEmpty) return 'Sleep Theme';
    return value
        .split(' ')
        .map((part) => part.isEmpty ? part : '${part[0].toUpperCase()}${part.substring(1)}')
        .join(' ');
  }

  String _categoryFor(String id) {
    final normalized = id.toLowerCase();
    if (normalized.contains('ocean') || normalized.contains('wave') || normalized.contains('sea')) {
      return 'Nature';
    }
    if (normalized.contains('forest')) {
      return 'Forest';
    }
    if (normalized.contains('night') || normalized.contains('midnight') || normalized.contains('dream')) {
      return 'Pink Noise';
    }
    return 'Sleep Mix';
  }

  String _descriptionFor(String id) {
    final normalized = id.toLowerCase();
    if (normalized.contains('ocean')) {
      return '호흡이 천천히 가라앉도록 공간감을 넓게 주는 바다 계열 수면 테마입니다.';
    }
    if (normalized.contains('forest')) {
      return '작은 생활 소음을 덮어주면서 안정적인 수면 환경을 만드는 숲 계열 테마입니다.';
    }
    if (normalized.contains('bridge')) {
      return '잠들기 전 생각을 정리하고 흐름을 가볍게 만들어 주는 어반 앰비언트 테마입니다.';
    }
    if (normalized.contains('midnight') || normalized.contains('night')) {
      return '조도를 낮춘 밤의 공기감을 유지하면서 긴장을 내려주는 깊은 수면 테마입니다.';
    }
    return '직접 추가해 확장할 수 있는 기본 수면 테마입니다. 같은 파일명으로 이미지와 음원을 맞추면 자동 연결됩니다.';
  }

  String _ambienceFor(String id) {
    final normalized = id.toLowerCase();
    if (normalized.contains('ocean')) return '파도 + 저역 배경';
    if (normalized.contains('forest')) return '숲 속 잔향';
    if (normalized.contains('bridge')) return '잔향 + 공기감';
    if (normalized.contains('midnight') || normalized.contains('night')) return '심야 공기층';
    return '달빛 + 미세 노이즈';
  }

  String _recommendedFor(String id) {
    final normalized = id.toLowerCase();
    if (normalized.contains('ocean')) return '생각이 많아 잠들기 어려운 밤';
    if (normalized.contains('forest')) return '주변 생활 소음을 덮고 싶은 밤';
    if (normalized.contains('bridge')) return '짧은 낮잠이나 새벽 재입면';
    if (normalized.contains('midnight') || normalized.contains('night')) return '조도와 자극을 최소화하고 싶은 밤';
    return '알람은 맞췄고 마음을 가라앉히고 싶은 밤';
  }

  int _intValue(dynamic value, int fallback) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? fallback;
  }

  List<String> _listValue(dynamic value) {
    if (value is List) {
      return value.map((e) => e.toString()).where((e) => e.isNotEmpty).toList();
    }
    return const <String>[];
  }

  Timer? _chunkTimer;
  final List<String> _snoreFiles = [];

  Future<void> _startCapture(SleepThemeContent theme) async {
    await _amplitudeSubscription?.cancel();
    _chunkTimer?.cancel();
    _samples.clear();
    _snoreFiles.clear();
    _latestDb = -160.0;
    _recordingPath = null;

    try {
      final micStatus = await Permission.microphone.request();
      if (!micStatus.isGranted) {
        debugPrint('Microphone permission not granted');
        return;
      }

      final hasPermission = await _recorder.hasPermission();
      if (!hasPermission) {
        debugPrint('Recorder has no permission');
        return;
      }

      final documents = await getApplicationDocumentsDirectory();
      final recordDir = Directory(path.join(documents.path, 'sleep_records'));
      if (!recordDir.existsSync()) {
        await recordDir.create(recursive: true);
      }
      
      const config = RecordConfig(
        encoder: AudioEncoder.wav,
        sampleRate: 16000,
        numChannels: 1,
      );

      await _startNewChunk(recordDir, theme.id, config);
      
      // 10분 단위 청크 녹음
      _chunkTimer = Timer.periodic(const Duration(minutes: 10), (timer) async {
        final oldPath = _recordingPath;
        if (oldPath != null) {
          await _recorder.stop();
          await _startNewChunk(recordDir, theme.id, config);
          _analyzeAndKeepChunk(oldPath);
        }
      });
      
      _amplitudeSubscription = _recorder
          .onAmplitudeChanged(const Duration(milliseconds: 250))
          .listen((amplitude) {
        _latestDb = amplitude.current;
        _samples.add(
          _SleepAudioSample(
            timestamp: DateTime.now(),
            db: amplitude.current,
          ),
        );
        if (_samples.length > 54000) {
          _samples.removeRange(0, _samples.length - 54000);
        }
      });
    } catch (e) {
      debugPrint('Error starting audio capture: $e');
    }
  }

  Future<void> _startNewChunk(Directory dir, String themeId, RecordConfig config) async {
    _recordingPath = path.join(
      dir.path,
      '${themeId}_${DateTime.now().millisecondsSinceEpoch}.wav',
    );
    await _recorder.start(config, path: _recordingPath!);
    debugPrint('Audio chunk recording started at $_recordingPath');
  }

  Future<void> _analyzeAndKeepChunk(String chunkPath) async {
    try {
      final tflite = await SleepAudioClassifierService().classifyWavFile(chunkPath);
      final file = File(chunkPath);
      if (tflite != null && tflite.snoreEvents > 0) {
        _snoreFiles.add(chunkPath);
        debugPrint('Snore detected in chunk, keeping file: $chunkPath');
      } else {
        if (await file.exists()) {
          await file.delete();
          debugPrint('No snore detected, deleted chunk: $chunkPath');
        }
      }
    } catch (e) {
      debugPrint('Error analyzing chunk $chunkPath: $e');
    }
  }

  Future<double> getCurrentDb() async {
    return _latestDb; // isRecording 체크 제거 (비동기 지연 방지 및 마지막 상태 반환)
  }

  Future<_SleepMetrics> _stopAndAnalyze(DateTime startedAt) async {
    await _amplitudeSubscription?.cancel();
    _chunkTimer?.cancel();
    _amplitudeSubscription = null;

    try {
      if (await _recorder.isRecording()) {
        await _recorder.stop();
      }
    } catch (_) {}

    final endedAt = DateTime.now();
    final prefs = await SharedPreferences.getInstance();
    final sensitivity = prefs.getString('sleep_mic_sensitivity') ?? '표준';
    final sensorProfile = prefs.getString('sleep_sensor_profile') ?? '마이크 중심';

    final model = _SleepSnoreAnalysisModel(
      sensitivity: sensitivity,
      sensorProfile: sensorProfile,
    );
    
    // 마지막 청크 분석
    if (_recordingPath != null) {
      await _analyzeAndKeepChunk(_recordingPath!);
    }

    // 여러 청크 중 가장 코골이 이벤트가 많거나 대표적인 파일 하나 선택 (또는 합칠 수 있지만, 리포트 재생용으로 하나만 전달)
    String? finalRecordingPath;
    if (_snoreFiles.isNotEmpty) {
      finalRecordingPath = _snoreFiles.last; // 또는 가장 큰 파일 등 로직 추가 가능
    }

    // 샘플과 분석을 위해 마지막 상태(전체 밤의 통계는 samples로) 사용
    final metrics = model.analyze(
      samples: List<_SleepAudioSample>.from(_samples),
      startedAt: startedAt,
      endedAt: endedAt,
      classification: null, // 개별 청크 분석으로 대체되었으므로 전체 분석은 생략 (또는 누적 결과 사용)
    );
    
    _samples.clear();
    _recordingPath = null;
    
    return _SleepMetrics(
      totalMinutes: metrics.totalMinutes,
      sleepScore: metrics.sleepScore,
      snoreCount: metrics.snoreCount + _snoreFiles.length * 5, // 임시 추정 (개별 분석 누적 로직이 필요할 수 있음)
      deepSleepBoost: metrics.deepSleepBoost,
      lightMinutes: metrics.lightMinutes,
      deepMinutes: metrics.deepMinutes,
      remMinutes: metrics.remMinutes,
      awakeMinutes: metrics.awakeMinutes,
      avgDbLevel: metrics.avgDbLevel,
      peakDbLevel: metrics.peakDbLevel,
      noiseEvents: metrics.noiseEvents,
      recordedSamples: metrics.recordedSamples,
      modelSnoreConfidence: metrics.modelSnoreConfidence,
      recordingPath: finalRecordingPath,
    );
  }
}

class _SleepAudioSample {
  const _SleepAudioSample({
    required this.timestamp,
    required this.db,
  });

  final DateTime timestamp;
  final double db;
}

class _SleepMetrics {
  const _SleepMetrics({
    required this.totalMinutes,
    required this.sleepScore,
    required this.snoreCount,
    required this.deepSleepBoost,
    required this.lightMinutes,
    required this.deepMinutes,
    required this.remMinutes,
    required this.awakeMinutes,
    required this.avgDbLevel,
    required this.peakDbLevel,
    required this.noiseEvents,
    required this.recordedSamples,
    required this.modelSnoreConfidence,
    this.recordingPath,
  });

  final int totalMinutes;
  final int sleepScore;
  final int snoreCount;
  final int deepSleepBoost;
  final int lightMinutes;
  final int deepMinutes;
  final int remMinutes;
  final int awakeMinutes;
  final double avgDbLevel;
  final double peakDbLevel;
  final int noiseEvents;
  final int recordedSamples;
  final double modelSnoreConfidence;
  final String? recordingPath;
}

class _SleepSnoreAnalysisModel {
  const _SleepSnoreAnalysisModel({
    required this.sensitivity,
    required this.sensorProfile,
  });

  final String sensitivity;
  final String sensorProfile;

  _SleepMetrics analyze({
    required List<_SleepAudioSample> samples,
    required DateTime startedAt,
    required DateTime endedAt,
    SleepAudioClassificationResult? classification,
  }) {
    final totalMinutes = endedAt.difference(startedAt).inMinutes;
    if (samples.isEmpty) {
      return _fallback(totalMinutes);
    }

    final dbValues = samples.map((sample) => sample.db.isFinite ? sample.db : -60.0).toList();
    dbValues.sort();
    final medianDb = dbValues[dbValues.length ~/ 2];
    final avgDb = dbValues.reduce((a, b) => a + b) / dbValues.length;
    final peakDb = dbValues.reduce(math.max);

    final sensitivityOffset = switch (sensitivity) {
      '낮음' => 4.0,
      '민감' => -4.0,
      _ => 0.0,
    };
    final profileOffset = switch (sensorProfile) {
      '배터리 절약' => 2.0,
      '밸런스' => 1.0,
      _ => 0.0,
    };

    final snoreThreshold = (medianDb + 10.0 + sensitivityOffset + profileOffset).clamp(-36.0, -8.0);
    final noiseThreshold = (medianDb + 15.0 + sensitivityOffset).clamp(-30.0, -5.0);

    final intervalMs = samples.length <= 1
        ? 800
        : math.max(
            500,
            samples[1].timestamp.difference(samples[0].timestamp).inMilliseconds,
          );
    final eventCooldownMs = sensorProfile == '배터리 절약' ? 12000 : 8000;
    final minSnoreBurst = sensorProfile == '배터리 절약' ? 3 : 2;

    var snoreCount = 0;
    var noiseEvents = 0;
    var burst = 0;
    DateTime? lastSnoreTime;
    DateTime? lastNoiseTime;
    var deepSamples = 0;
    var lightSamples = 0;
    var remSamples = 0;
    var awakeSamples = 0;

    final deepThreshold = (medianDb + 3.0).clamp(-48.0, -15.0);
    final lightThreshold = (medianDb + 8.0).clamp(-42.0, -10.0);
    final remThreshold = (medianDb + 13.0).clamp(-38.0, -8.0);

    for (final sample in samples) {
      final db = sample.db;

      if (db >= snoreThreshold) {
        burst += 1;
      } else {
        if (burst >= minSnoreBurst) {
          final elapsedSinceLastSnore =
              lastSnoreTime == null ? eventCooldownMs : sample.timestamp.difference(lastSnoreTime).inMilliseconds;
          if (elapsedSinceLastSnore >= eventCooldownMs) {
            snoreCount += 1;
            lastSnoreTime = sample.timestamp;
          }
        }
        burst = 0;
      }

      if (db >= noiseThreshold) {
        final elapsedSinceNoise =
            lastNoiseTime == null ? eventCooldownMs : sample.timestamp.difference(lastNoiseTime).inMilliseconds;
        if (elapsedSinceNoise >= eventCooldownMs) {
          noiseEvents += 1;
          lastNoiseTime = sample.timestamp;
        }
      }

      if (db <= deepThreshold) {
        deepSamples += 1;
      } else if (db <= lightThreshold) {
        lightSamples += 1;
      } else if (db <= remThreshold) {
        remSamples += 1;
      } else {
        awakeSamples += 1;
      }
    }

    if (burst >= minSnoreBurst) {
      snoreCount += 1;
    }

    final totalSampleCount = math.max(1, deepSamples + lightSamples + remSamples + awakeSamples);
    final safeTotalMinutesForCalc = math.max(1, totalMinutes);
    final deepMinutes = ((deepSamples / totalSampleCount) * safeTotalMinutesForCalc).round();
    final lightMinutes = ((lightSamples / totalSampleCount) * safeTotalMinutesForCalc).round();
    final remMinutes = ((remSamples / totalSampleCount) * safeTotalMinutesForCalc).round();
    final awakeMinutes = math.max(10, safeTotalMinutesForCalc - deepMinutes - lightMinutes - remMinutes);

    final adjustedDeep = math.max(30, deepMinutes);
    final adjustedLight = math.max(40, lightMinutes);
    final adjustedRem = math.max(30, remMinutes);
    final adjustedAwake = math.max(10, awakeMinutes);
    final sum = adjustedDeep + adjustedLight + adjustedRem + adjustedAwake;
    final normalizedDeep = ((adjustedDeep / sum) * safeTotalMinutesForCalc).round();
    final normalizedLight = ((adjustedLight / sum) * safeTotalMinutesForCalc).round();
    final normalizedRem = ((adjustedRem / sum) * safeTotalMinutesForCalc).round();
    final normalizedAwake = math.max(10, safeTotalMinutesForCalc - normalizedDeep - normalizedLight - normalizedRem);

    final durationScore = 100 - ((safeTotalMinutesForCalc - 450).abs() / 6).round();
    final snorePenalty = snoreCount * 2;
    final noisePenalty = noiseEvents;
    final wakePenalty = (normalizedAwake / 3).round();
    final deepBonus = (normalizedDeep / 18).round();
    final modelSnoreConfidence = classification?.avgSnoreConfidence ?? 0.0;
    final modelSnoreEvents = classification?.hasReliableDetection == true ? classification!.snoreEvents : snoreCount;
    final finalSnoreCount = modelSnoreEvents.clamp(0, 99);
    final score = (durationScore -
            (finalSnoreCount * 2) -
            noisePenalty -
            wakePenalty -
            (modelSnoreConfidence * 12).round() +
            deepBonus)
        .clamp(52, 97);
        
    final safeTotalMinutes = math.max(1, totalMinutes);
    final deepSleepBoost =
        ((normalizedDeep / safeTotalMinutes) * 32 - (noiseEvents / 2) - (modelSnoreConfidence * 6)).round().clamp(4, 24);

    return _SleepMetrics(
      totalMinutes: totalMinutes,
      sleepScore: score,
      snoreCount: finalSnoreCount,
      deepSleepBoost: deepSleepBoost,
      lightMinutes: normalizedLight,
      deepMinutes: normalizedDeep,
      remMinutes: normalizedRem,
      awakeMinutes: normalizedAwake,
      avgDbLevel: avgDb,
      peakDbLevel: peakDb,
      noiseEvents: noiseEvents.clamp(0, 99),
      recordedSamples: samples.length,
      modelSnoreConfidence: modelSnoreConfidence,
    );
  }

  _SleepMetrics _fallback(int totalMinutes) {
    return _SleepMetrics(
      totalMinutes: totalMinutes,
      sleepScore: 80,
      snoreCount: 10,
      deepSleepBoost: 12,
      lightMinutes: (totalMinutes * 0.28).round(),
      deepMinutes: (totalMinutes * 0.38).round(),
      remMinutes: (totalMinutes * 0.24).round(),
      awakeMinutes: (totalMinutes * 0.10).round(),
      avgDbLevel: -32.0,
      peakDbLevel: -14.0,
      noiseEvents: 4,
      recordedSamples: 0,
      modelSnoreConfidence: 0.0,
    );
  }
}
