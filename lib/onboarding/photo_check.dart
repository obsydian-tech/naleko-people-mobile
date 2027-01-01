import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// Why a photo is not sent. The phone judges only whether it can be read by
/// eye, never what the document is (NH-524).
enum PhotoProblem { unreadable, tooDark, blurry }

class PreparedPhoto {
  const PreparedPhoto.ready(Uint8List this.jpeg) : problem = null;
  const PreparedPhoto.refused(PhotoProblem this.problem) : jpeg = null;

  /// The upright, smaller JPEG to send. Carries no place or camera details.
  final Uint8List? jpeg;
  final PhotoProblem? problem;
}

/// The longest side of what is sent for an ID card.
const maxSide = 2000;

/// The longest side of what is sent for a page (a letter or a certificate):
/// small print needs the dots (NH-541, section 5).
const pageMaxSide = 4032;

/// A page's JPEG is kept under this, so it stays inside what the server takes.
const pageMaxBytes = 5 * 1024 * 1024;

/// The longest side the dark and blur checks look at.
const _checkSide = 800;

/// Below this, even the brightest tenth of the picture is dim.
const darkLimit = 80;

/// Below this, not even the sharpest part of the picture has a crisp edge.
const blurLimit = 60.0;

/// Turns what the camera gave into what is sent, or says why not. Runs off
/// the screen's thread.
Future<PreparedPhoto> preparePhoto(Uint8List bytes, {bool page = false}) =>
    compute(_prepare, (bytes, page));

PreparedPhoto _prepare((Uint8List, bool) job) =>
    preparePhotoNow(job.$1, page: job.$2);

/// [page]: an upright page, kept larger than an ID card and sent as a JPEG of
/// at most [pageMaxBytes]. To get there the quality comes down first, and the
/// size only when that is not enough.
PreparedPhoto preparePhotoNow(Uint8List bytes, {bool page = false}) {
  img.Image? photo;
  try {
    photo = img.decodeImage(bytes);
  } catch (_) {
    photo = null;
  }
  if (photo == null) {
    return const PreparedPhoto.refused(PhotoProblem.unreadable);
  }
  photo = _fit(img.bakeOrientation(photo), page ? pageMaxSide : maxSide);

  final small = _fit(photo, _checkSide);
  final w = small.width, h = small.height;
  final grey = Uint8List(w * h);
  final counts = List<int>.filled(256, 0);
  for (final p in small) {
    final v = (0.299 * p.r + 0.587 * p.g + 0.114 * p.b).round().clamp(0, 255);
    grey[p.y * w + p.x] = v;
    counts[v]++;
  }
  if (_brightTenth(counts, w * h) < darkLimit) {
    return const PreparedPhoto.refused(PhotoProblem.tooDark);
  }
  if (sharpness(grey, w, h) < blurLimit) {
    return const PreparedPhoto.refused(PhotoProblem.blurry);
  }
  photo.exif = img.ExifData();
  if (!page) return PreparedPhoto.ready(img.encodeJpg(photo, quality: 85));
  return PreparedPhoto.ready(_underLimit(photo));
}

/// The largest JPEG of [photo] that fits [pageMaxBytes]: quality first, then
/// a smaller picture.
Uint8List _underLimit(img.Image photo) {
  var picture = photo;
  while (true) {
    Uint8List? last;
    for (final quality in const [85, 75, 65, 55]) {
      last = img.encodeJpg(picture, quality: quality);
      if (last.length <= pageMaxBytes) return last;
    }
    final side = math.max(picture.width, picture.height);
    if (side <= 1000) return last!;
    picture = _fit(picture, (side * 0.85).floor());
  }
}

img.Image _fit(img.Image picture, int side) {
  if (math.max(picture.width, picture.height) <= side) return picture;
  return img.copyResize(
    picture,
    width: picture.width >= picture.height ? side : null,
    height: picture.width >= picture.height ? null : side,
    interpolation: img.Interpolation.average,
  );
}

/// The level that only one pixel in ten is brighter than.
int _brightTenth(List<int> counts, int total) {
  var above = 0;
  for (var level = 255; level > 0; level--) {
    above += counts[level];
    if (above * 10 >= total) return level;
  }
  return 0;
}

/// How crisp the sharpest parts are: the spread of the edge response, worked
/// out tile by tile so a plain table around a sharp card does not count
/// against it. The second-best-tenth tile speaks for the picture.
double sharpness(Uint8List grey, int w, int h) {
  const tiles = 8;
  final scores = <double>[];
  for (var ty = 0; ty < tiles; ty++) {
    for (var tx = 0; tx < tiles; tx++) {
      var sum = 0.0, squares = 0.0, n = 0;
      final x1 = math.min(w - 1, (tx + 1) * w ~/ tiles);
      final y1 = math.min(h - 1, (ty + 1) * h ~/ tiles);
      for (var y = math.max(1, ty * h ~/ tiles); y < y1; y++) {
        for (var x = math.max(1, tx * w ~/ tiles); x < x1; x++) {
          final i = y * w + x;
          final v =
              4 * grey[i] -
              grey[i - 1] -
              grey[i + 1] -
              grey[i - w] -
              grey[i + w];
          sum += v;
          squares += v * v;
          n++;
        }
      }
      if (n == 0) continue;
      final mean = sum / n;
      scores.add(squares / n - mean * mean);
    }
  }
  if (scores.isEmpty) return 0;
  scores.sort();
  return scores[(scores.length - 1) * 9 ~/ 10];
}
