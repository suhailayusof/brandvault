import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

/// Colour families used to filter the catalogue.
const List<String> colourFamilies = [
  'red',
  'orange',
  'yellow',
  'green',
  'teal',
  'blue',
  'purple',
  'pink',
  'brown',
  'black',
  'white',
  'grey',
];

/// The colour shown for each family in the filter row.
const Map<String, int> familySwatch = {
  'red': 0xFFD32F2F,
  'orange': 0xFFF57C00,
  'yellow': 0xFFFBC02D,
  'green': 0xFF388E3C,
  'teal': 0xFF00897B,
  'blue': 0xFF1976D2,
  'purple': 0xFF7B1FA2,
  'pink': 0xFFEC407A,
  'brown': 0xFF795548,
  'black': 0xFF212121,
  'white': 0xFFFFFFFF,
  'grey': 0xFF9E9E9E,
};

/// The result of analysing an image.
class PaletteResult {
  /// Main colours as hex codes, most common first, e.g. #6E0D1F
  final List<String> hexColors;

  /// Colour families found in the image, e.g. [red, white]
  final List<String> tags;

  const PaletteResult(this.hexColors, this.tags);
}

/// Turns '#6E0D1F' into a Color.
ui.Color hexToColor(String hex) {
  final clean = hex.replaceAll('#', '');
  return ui.Color(int.parse('FF$clean', radix: 16));
}

String _hex(List<int> c) {
  String two(int v) => v.toRadixString(16).padLeft(2, '0');
  return '#${two(c[0])}${two(c[1])}${two(c[2])}'.toUpperCase();
}

/// Decides which colour family an RGB colour belongs to.
String colourFamily(int r, int g, int b) {
  final rf = r / 255;
  final gf = g / 255;
  final bf = b / 255;
  final maxC = math.max(rf, math.max(gf, bf));
  final minC = math.min(rf, math.min(gf, bf));
  final delta = maxC - minC;

  double h = 0;
  if (delta != 0) {
    if (maxC == rf) {
      h = 60 * (((gf - bf) / delta) % 6);
    } else if (maxC == gf) {
      h = 60 * (((bf - rf) / delta) + 2);
    } else {
      h = 60 * (((rf - gf) / delta) + 4);
    }
  }
  if (h < 0) h += 360;

  final s = maxC == 0 ? 0.0 : delta / maxC;
  final v = maxC;

  if (v < 0.18) return 'black';
  if (s < 0.10 && v > 0.88) return 'white';
  if (s < 0.16) return 'grey';
  if (h >= 15 && h < 50 && v < 0.62) return 'brown';
  if (h < 15 || h >= 345) return 'red';
  if (h < 45) return 'orange';
  if (h < 70) return 'yellow';
  if (h < 165) return 'green';
  if (h < 200) return 'teal';
  if (h < 260) return 'blue';
  if (h < 300) return 'purple';
  return 'pink';
}

/// Finds the main colours of an image (JPG, PNG, WebP, GIF).
/// Returns null if the image cannot be read.
Future<PaletteResult?> extractPalette(
  Uint8List bytes, {
  int maxColors = 5,
}) async {
  try {
    // Shrink the picture first so the analysis is fast.
    final codec = await ui.instantiateImageCodec(bytes, targetWidth: 96);
    final frame = await codec.getNextFrame();
    final image = frame.image;
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    codec.dispose();
    if (data == null) return null;

    final pixels =
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);

    // Sort every pixel into one of 4096 colour "buckets".
    final counts = List<int>.filled(4096, 0);
    final sumR = List<int>.filled(4096, 0);
    final sumG = List<int>.filled(4096, 0);
    final sumB = List<int>.filled(4096, 0);
    var total = 0;

    for (var i = 0; i + 3 < pixels.length; i += 4) {
      if (pixels[i + 3] < 128) continue; // skip transparent pixels
      final r = pixels[i];
      final g = pixels[i + 1];
      final b = pixels[i + 2];
      final key = ((r >> 4) << 8) | ((g >> 4) << 4) | (b >> 4);
      counts[key]++;
      sumR[key] += r;
      sumG[key] += g;
      sumB[key] += b;
      total++;
    }
    if (total == 0) return null;

    // Most common buckets first.
    final order = <int>[];
    for (var k = 0; k < 4096; k++) {
      if (counts[k] > 0) order.add(k);
    }
    order.sort((a, b) => counts[b].compareTo(counts[a]));

    // Pick the main colours, skipping ones too similar to a colour we have.
    final picked = <List<int>>[];
    for (final k in order) {
      if (picked.length >= maxColors) break;
      if (picked.isNotEmpty && counts[k] < total * 0.01) break;

      final r = (sumR[k] / counts[k]).round();
      final g = (sumG[k] / counts[k]).round();
      final b = (sumB[k] / counts[k]).round();

      var tooClose = false;
      for (final p in picked) {
        final dr = p[0] - r;
        final dg = p[1] - g;
        final db = p[2] - b;
        if (math.sqrt(dr * dr + dg * dg + db * db) < 48) {
          tooClose = true;
          break;
        }
      }
      if (!tooClose) picked.add([r, g, b]);
    }
    if (picked.isEmpty) return null;

    final hexes = picked.map(_hex).toList();
    final tags = <String>{};
    for (final p in picked) {
      tags.add(colourFamily(p[0], p[1], p[2]));
    }
    return PaletteResult(hexes, tags.toList());
  } catch (_) {
    // Unsupported format (for example HEIC) or damaged file.
    return null;
  }
}