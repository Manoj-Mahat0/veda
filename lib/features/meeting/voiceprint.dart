import 'dart:math' as math;

class Voiceprint {
  Voiceprint(this.vector, {this.stats = const {}});

  final List<double> vector;
  final Map<String, dynamic> stats;

  factory Voiceprint.fromLevels(List<double> levels, {int size = 64}) {
    final resampled = _resample(levels, size);
    final mean = resampled.isEmpty
        ? 0.0
        : resampled.reduce((a, b) => a + b) / resampled.length;
    final variance = resampled.isEmpty
        ? 0.0
        : resampled.map((v) => (v - mean) * (v - mean)).reduce((a, b) => a + b) /
            resampled.length;
    var peaks = 0;
    for (var i = 1; i < resampled.length - 1; i++) {
      if (resampled[i] > resampled[i - 1] && resampled[i] > resampled[i + 1]) {
        peaks++;
      }
    }
    return Voiceprint(
      _normalize(resampled),
      stats: {
        'mean': mean,
        'variance': variance,
        'peaks': peaks,
        'samples': levels.length,
      },
    );
  }

  static List<double> _resample(List<double> src, int size) {
    if (src.isEmpty) return List.filled(size, 0);
    if (src.length == size) return List<double>.from(src);
    final out = <double>[];
    for (var i = 0; i < size; i++) {
      final t = i / (size - 1);
      final idx = t * (src.length - 1);
      final lo = idx.floor();
      final hi = math.min(src.length - 1, lo + 1);
      final f = idx - lo;
      out.add(src[lo] * (1 - f) + src[hi] * f);
    }
    return out;
  }

  static List<double> _normalize(List<double> src) {
    if (src.isEmpty) return src;
    final mean = src.reduce((a, b) => a + b) / src.length;
    final centered = src.map((v) => v - mean).toList();
    final norm = math.sqrt(centered.fold<double>(0, (a, b) => a + b * b));
    if (norm == 0) return centered;
    return centered.map((v) => v / norm).toList();
  }

  static double cosine(List<double> a, List<double> b) {
    final n = math.min(a.length, b.length);
    if (n == 0) return 0;
    var dot = 0.0, na = 0.0, nb = 0.0;
    for (var i = 0; i < n; i++) {
      dot += a[i] * b[i];
      na += a[i] * a[i];
      nb += b[i] * b[i];
    }
    final denom = math.sqrt(na) * math.sqrt(nb);
    return denom == 0 ? 0 : dot / denom;
  }
}

class EnrolledSpeaker {
  EnrolledSpeaker({
    required this.id,
    required this.name,
    required this.voiceprint,
  });

  final String id;
  final String name;
  final Voiceprint voiceprint;
}

class MatchResult {
  const MatchResult({
    required this.matched,
    required this.speaker,
    this.participantId,
    this.score = 0,
  });

  final bool matched;
  final String speaker;
  final String? participantId;
  final double score;
}

MatchResult matchSpeaker(
  List<double> liveLevels,
  List<EnrolledSpeaker> speakers, {
  double threshold = 0.35,
}) {
  final probe = Voiceprint.fromLevels(liveLevels);
  MatchResult? best;
  for (final s in speakers) {
    final score = Voiceprint.cosine(probe.vector, s.voiceprint.vector);
    if (best == null || score > best.score) {
      best = MatchResult(
        matched: score >= threshold,
        speaker: s.name,
        participantId: s.id,
        score: score,
      );
    }
  }
  return best ?? const MatchResult(matched: false, speaker: 'Unknown');
}
