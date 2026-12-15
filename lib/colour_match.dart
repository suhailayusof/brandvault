import 'dart:math' as math;

/// How close two colours must be to count as "a similar shade" when
/// filtering the library. Smaller = stricter, bigger = looser.
/// (It is a perceptual colour distance: 0 = identical, about 2 = barely
/// noticeable, about 18 = same family of shade.)
const double colourTolerance = 18;

/// Cleans up a colour code. Accepts "#C4DEE6" or "c4dee6" and returns
/// "#C4DEE6". Returns null if it is not a valid 6-digit code.
String? normaliseHex(String input) {
  var s = input.trim();
  if (s.startsWith('#')) s = s.substring(1);
  if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(s)) return null;
  return '#${s.toUpperCase()}';
}

double _linear(double c) {
  return c <= 0.04045
      ? c / 12.92
      : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
}

double _labCurve(double t) {
  return t > 0.008856
      ? math.pow(t, 1 / 3).toDouble()
      : (7.787 * t + 16 / 116);
}

// Converts a colour code to Lab values, a colour space where distance
// matches how different two colours look to the human eye.
List<double>? _toLab(String hex) {
  final h = normaliseHex(hex);
  if (h == null) return null;

  final r = _linear(int.parse(h.substring(1, 3), radix: 16) / 255);
  final g = _linear(int.parse(h.substring(3, 5), radix: 16) / 255);
  final b = _linear(int.parse(h.substring(5, 7), radix: 16) / 255);

  final x = (0.4124564 * r + 0.3575761 * g + 0.1804375 * b) / 0.95047;
  final y = 0.2126729 * r + 0.7151522 * g + 0.0721750 * b;
  final z = (0.0193339 * r + 0.1191920 * g + 0.9503041 * b) / 1.08883;

  final fx = _labCurve(x);
  final fy = _labCurve(y);
  final fz = _labCurve(z);

  return [116 * fy - 16, 500 * (fx - fy), 200 * (fy - fz)];
}

/// How different two colours look. 0 means identical.
double colourDistance(String a, String b) {
  final la = _toLab(a);
  final lb = _toLab(b);
  if (la == null || lb == null) return double.infinity;

  final dl = la[0] - lb[0];
  final da = la[1] - lb[1];
  final db = la[2] - lb[2];
  return math.sqrt(dl * dl + da * da + db * db);
}

/// True if any colour in [palette] is a similar shade to [hex].
bool paletteMatches(
  List<String> palette,
  String hex, {
  double tolerance = colourTolerance,
}) {
  return palette.any((p) => colourDistance(p, hex) <= tolerance);
}

/// Takes every colour found in the library and merges near-identical shades
/// into one, so the filter shows a tidy list instead of hundreds of dots.
/// The most common colours come first.
List<String> clusterColours(
  List<String> all, {
  double tolerance = 10,
  int max = 24,
}) {
  final counts = <String, int>{};
  for (final raw in all) {
    final hex = normaliseHex(raw);
    if (hex != null) counts[hex] = (counts[hex] ?? 0) + 1;
  }

  final sorted = counts.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));

  final reps = <String>[]; // the colour that stands for each group
  final repCounts = <int>[]; // how many assets use each group

  for (final e in sorted) {
    var placed = false;
    for (var i = 0; i < reps.length; i++) {
      if (colourDistance(reps[i], e.key) <= tolerance) {
        repCounts[i] += e.value;
        placed = true;
        break;
      }
    }
    if (!placed) {
      reps.add(e.key);
      repCounts.add(e.value);
    }
  }

  final order = List<int>.generate(reps.length, (i) => i)
    ..sort((a, b) => repCounts[b].compareTo(repCounts[a]));

  return [for (final i in order.take(max)) reps[i]];
}