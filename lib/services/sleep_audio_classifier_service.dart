import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

class SleepAudioClassificationResult {
  const SleepAudioClassificationResult({
    required this.snoreEvents,
    required this.avgSnoreConfidence,
    required this.peakSnoreConfidence,
    required this.classifiedFrames,
    required this.dominantLabels,
  });

  final int snoreEvents;
  final double avgSnoreConfidence;
  final double peakSnoreConfidence;
  final int classifiedFrames;
  final List<String> dominantLabels;

  bool get hasReliableDetection => classifiedFrames >= 3;
}

class SleepAudioClassifierService {
  SleepAudioClassifierService._internal();
  static final SleepAudioClassifierService _instance = SleepAudioClassifierService._internal();
  factory SleepAudioClassifierService() => _instance;

  static const _modelAsset = 'assets/ml/audio/yamnet.tflite';
  static const _labelAsset = 'assets/ml/audio/yamnet_class_map.csv';
  static const _targetSampleRate = 16000;

  Interpreter? _interpreter;
  List<String> _labels = const [];
  int _inputLength = 15600;
  bool _initialized = false;

  Future<void> initialize() async {
    if (_initialized) return;

    final options = InterpreterOptions();
    _interpreter = await Interpreter.fromAsset(_modelAsset, options: options);

    final rawLabels = await rootBundle.loadString(_labelAsset);
    _labels = _parseLabelCsv(rawLabels);

    final inputShape = _interpreter!.getInputTensor(0).shape;
    if (inputShape.isNotEmpty) {
      _inputLength = inputShape.last;
    }

    _initialized = true;
  }

  Future<SleepAudioClassificationResult?> classifyWavFile(String wavPath) async {
    if (wavPath.isEmpty) return null;

    try {
      await initialize();
      final wavBytes = await _readFileBytes(wavPath);
      final wavData = _decodeWavPcm16(wavBytes);
      if (wavData == null || wavData.samples.isEmpty) return null;

      final monoSamples = wavData.sampleRate == _targetSampleRate
          ? wavData.samples
          : _resampleLinear(wavData.samples, wavData.sampleRate, _targetSampleRate);

      if (monoSamples.length < _inputLength) return null;

      final hopLength = math.max(4000, _inputLength ~/ 2);
      final snoreIndexCandidates = _findLabelIndices(const ['Snoring', 'Snort', 'Breathing', 'Wheeze']);
      if (snoreIndexCandidates.isEmpty) return null;

      var snoreEvents = 0;
      var scoreSum = 0.0;
      var peakScore = 0.0;
      var classifiedFrames = 0;
      final labelCount = <String, int>{};
      var lastSnoreFrame = -999;

      for (var start = 0; start + _inputLength <= monoSamples.length; start += hopLength) {
        final window = monoSamples.sublist(start, start + _inputLength);
        final scores = _runModel(window);
        if (scores.isEmpty) continue;

        classifiedFrames += 1;
        final snoreScore = snoreIndexCandidates
            .where((index) => index >= 0 && index < scores.length)
            .map((index) => scores[index])
            .fold<double>(0.0, math.max);
        scoreSum += snoreScore;
        peakScore = math.max(peakScore, snoreScore);

        final topIndex = _argMax(scores);
        if (topIndex >= 0 && topIndex < _labels.length) {
          final label = _labels[topIndex];
          labelCount[label] = (labelCount[label] ?? 0) + 1;
        }

        if (snoreScore >= 0.28 && classifiedFrames - lastSnoreFrame >= 2) {
          snoreEvents += 1;
          lastSnoreFrame = classifiedFrames;
        }
      }

      final dominantLabels = labelCount.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));

      return SleepAudioClassificationResult(
        snoreEvents: snoreEvents,
        avgSnoreConfidence: classifiedFrames == 0 ? 0.0 : scoreSum / classifiedFrames,
        peakSnoreConfidence: peakScore,
        classifiedFrames: classifiedFrames,
        dominantLabels: dominantLabels.take(3).map((entry) => entry.key).toList(),
      );
    } catch (e) {
      debugPrint('SleepAudioClassifierService.classifyWavFile error: $e');
      return null;
    }
  }

  List<double> _runModel(List<double> samples) {
    final interpreter = _interpreter;
    if (interpreter == null) return const <double>[];

    final inputShape = interpreter.getInputTensor(0).shape;
    final input = inputShape.length == 1 ? samples : <List<double>>[samples];

    final outputTensor = interpreter.getOutputTensor(0);
    final outputShape = outputTensor.shape;
    final output = _createZeroTensor(outputShape.isEmpty ? <int>[_labels.length] : outputShape);
    interpreter.run(input, output);
    return _flatten(output);
  }

  Future<Uint8List> _readFileBytes(String wavPath) async {
    final file = File(wavPath);
    return file.readAsBytes();
  }

  _DecodedWavData? _decodeWavPcm16(Uint8List bytes) {
    if (bytes.length < 44) return null;
    final data = ByteData.sublistView(bytes);

    if (_ascii(bytes, 0, 4) != 'RIFF' || _ascii(bytes, 8, 12) != 'WAVE') {
      return null;
    }

    var offset = 12;
    var channels = 1;
    var sampleRate = _targetSampleRate;
    var bitsPerSample = 16;
    Uint8List? pcmBytes;

    while (offset + 8 <= bytes.length) {
      final chunkId = _ascii(bytes, offset, offset + 4);
      final chunkSize = data.getUint32(offset + 4, Endian.little);
      final chunkDataStart = offset + 8;
      final chunkDataEnd = math.min(chunkDataStart + chunkSize, bytes.length);

      if (chunkId == 'fmt ') {
        channels = data.getUint16(chunkDataStart + 2, Endian.little);
        sampleRate = data.getUint32(chunkDataStart + 4, Endian.little);
        bitsPerSample = data.getUint16(chunkDataStart + 14, Endian.little);
      } else if (chunkId == 'data') {
        pcmBytes = bytes.sublist(chunkDataStart, chunkDataEnd);
        break;
      }

      offset = chunkDataStart + chunkSize + (chunkSize.isOdd ? 1 : 0);
    }

    if (pcmBytes == null || bitsPerSample != 16) return null;

    final pcmData = ByteData.sublistView(pcmBytes);
    final totalSamples = pcmBytes.length ~/ 2;
    if (totalSamples == 0) return null;

    final mono = <double>[];
    if (channels <= 1) {
      for (var i = 0; i < totalSamples; i++) {
        mono.add((pcmData.getInt16(i * 2, Endian.little) / 32768.0).clamp(-1.0, 1.0));
      }
    } else {
      for (var i = 0; i < totalSamples; i += channels) {
        var sum = 0.0;
        for (var c = 0; c < channels; c++) {
          sum += pcmData.getInt16((i + c) * 2, Endian.little) / 32768.0;
        }
        mono.add((sum / channels).clamp(-1.0, 1.0));
      }
    }

    return _DecodedWavData(samples: mono, sampleRate: sampleRate);
  }

  List<double> _resampleLinear(List<double> input, int sourceRate, int targetRate) {
    if (sourceRate == targetRate || input.isEmpty) return input;
    final outputLength = (input.length * targetRate / sourceRate).round();
    if (outputLength <= 1) return input;

    final output = List<double>.filled(outputLength, 0.0);
    for (var i = 0; i < outputLength; i++) {
      final position = i * (input.length - 1) / (outputLength - 1);
      final left = position.floor();
      final right = math.min(left + 1, input.length - 1);
      final t = position - left;
      output[i] = input[left] * (1.0 - t) + input[right] * t;
    }
    return output;
  }

  List<int> _findLabelIndices(List<String> candidates) {
    final normalizedCandidates = candidates.map((e) => e.toLowerCase()).toList();
    final indices = <int>[];
    for (var i = 0; i < _labels.length; i++) {
      final value = _labels[i].toLowerCase();
      if (normalizedCandidates.any((candidate) => value.contains(candidate))) {
        indices.add(i);
      }
    }
    return indices;
  }

  List<String> _parseLabelCsv(String raw) {
    final labels = <String>[];
    for (final line in raw.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.isEmpty || trimmed.startsWith('index,')) continue;
      final firstComma = trimmed.indexOf(',');
      final secondComma = trimmed.indexOf(',', firstComma + 1);
      if (firstComma == -1 || secondComma == -1) continue;
      final displayName = trimmed.substring(secondComma + 1).replaceAll('"', '').trim();
      labels.add(displayName);
    }
    return labels;
  }

  int _argMax(List<double> values) {
    if (values.isEmpty) return -1;
    var bestIndex = 0;
    var bestValue = values.first;
    for (var i = 1; i < values.length; i++) {
      if (values[i] > bestValue) {
        bestValue = values[i];
        bestIndex = i;
      }
    }
    return bestIndex;
  }

  List<double> _flatten(dynamic value) {
    if (value is num) return <double>[value.toDouble()];
    if (value is List) {
      final result = <double>[];
      for (final item in value) {
        result.addAll(_flatten(item));
      }
      return result;
    }
    return const <double>[];
  }

  dynamic _createZeroTensor(List<int> shape, [int depth = 0]) {
    if (shape.isEmpty) return 0.0;
    if (shape.length == 1) {
      return List<double>.filled(shape.first, 0.0);
    }
    return List.generate(
      shape.first,
      (_) => _createZeroTensor(shape.sublist(1), depth + 1),
      growable: false,
    );
  }

  String _ascii(Uint8List bytes, int start, int end) {
    return String.fromCharCodes(bytes.sublist(start, end));
  }
}

class _DecodedWavData {
  const _DecodedWavData({
    required this.samples,
    required this.sampleRate,
  });

  final List<double> samples;
  final int sampleRate;
}
