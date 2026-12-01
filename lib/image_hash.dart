import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

/// A fingerprint has 128 bits (stored as 32 hex characters).
const int hashBits = 128;

/// Up to this many different bits = "likely duplicate" (about 92% similar).
const int duplicateDistance = 10;

/// Up to this many different bits = "similar" (about 84% similar).
const int similarDistance = 20;

/// Creates a visual fingerprint of an image (a "difference hash").
///
/// The picture is shrunk to a 9 x 9 grid of brightness values, then every
/// square is compared with its right-hand and lower neighbour. Pictures that
/// look alike get fingerprints that differ in only a few bits, even if one of
/// them was resized or saved again as a different file.
///
/// Returns null if the image cannot be read (for example HEIC files).
Future<String?> computeImageHash(Uint8List bytes) async {
  try {
    final codec = await ui.instantiateImageCodec(bytes, targetWidth: 90);
    final frame = await codec.getNextFrame();
    final image = frame.image;
    final w = image.width;
    final h = image.height;
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    codec.dispose();
    if (data == null || w < 1 || h < 1) return null;

    final px = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);

    // Brightness of every pixel (transparent areas count as white).
    final lum = List<double>.filled(w * h, 0);
    for (var i = 0; i < w * h; i++) {
      final r = px[i * 4];
      final g = px[i * 4 + 1];
      final b = px[i * 4 + 2];
      final a = px[i * 4 + 3];
      final l = 0.299 * r + 0.587 * g + 0.114 * b;
      lum[i] = l * a / 255 + 255 * (1 - a / 255);
    }

    // Average brightness of each square in a 9 x 9 grid.
    final grid = List.generate(9, (_) => List<double>.filled(9, 0));
    for (var cy = 0; cy < 9; cy++) {
      final y0 = (cy * h) ~/ 9;
      final y1 = math.max(y0 + 1, ((cy + 1) * h) ~/ 9);
      for (var cx = 0; cx < 9; cx++) {
        final x0 = (cx * w) ~/ 9;
        final x1 = math.max(x0 + 1, ((cx + 1) * w) ~/ 9);
        var sum = 0.0;
        var count = 0;
        for (var y = y0; y < y1 && y < h; y++) {
          for (var x = x0; x < x1 && x < w; x++) {
            sum += lum[y * w + x];
            count++;
          }
        }
        grid[cy][cx] = count == 0 ? 255 : sum / count;
      }
    }

    // 64 bits comparing each square with its right neighbour,
    // then 64 bits comparing each square with the one below it.
    final bits = <int>[];
    for (var y = 0; y < 8; y++) {
      for (var x = 0; x < 8; x++) {
        bits.add(grid[y][x] < grid[y][x + 1] ? 1 : 0);
      }
    }
    for (var y = 0; y < 8; y++) {
      for (var x = 0; x < 8; x++) {
        bits.add(grid[y][x] < grid[y + 1][x] ? 1 : 0);
      }
    }

    // Turn the 128 bits into 32 hex characters.
    final buffer = StringBuffer();
    for (var i = 0; i < bits.length; i += 4) {
      final nibble =
          (bits[i] << 3) | (bits[i + 1] << 2) | (bits[i + 2] << 1) | bits[i + 3];
      buffer.write(nibble.toRadixString(16));
    }
    return buffer.toString();
  } catch (_) {
    return null;
  }
}

/// How many bits differ between two fingerprints (0 = identical).
int hashDistance(String a, String b) {
  if (a.length != b.length) return hashBits;
  var distance = 0;
  for (var i = 0; i < a.length; i++) {
    var x = int.parse(a[i], radix: 16) ^ int.parse(b[i], radix: 16);
    while (x != 0) {
      distance += x & 1;
      x >>= 1;
    }
  }
  return distance;
}

/// Turns a distance into a similarity percentage (100 = identical).
int similarityPercent(int distance) =>
    ((1 - distance / hashBits) * 100).round();