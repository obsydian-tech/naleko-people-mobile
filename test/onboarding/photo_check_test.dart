import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:people_mobile/device/camera.dart';
import 'package:people_mobile/onboarding/photo_check.dart';

import 'fake_server.dart';

void main() {
  test('a clear photo is sent as a smaller JPEG with no extra details', () {
    final big = img.decodeJpg(testPhoto(width: 3000))!;
    big.exif.imageIfd['Make'] = 'SomePhone';
    final out = preparePhotoNow(img.encodeJpg(big));
    expect(out.problem, isNull);
    final sent = img.decodeJpg(out.jpeg!)!;
    expect(sent.width, maxSide);
    expect(sent.exif.imageIfd.keys, isEmpty);
    expect(out.jpeg!.length, lessThan(10 * 1024 * 1024));
  });

  test('a photo taken sideways is turned upright', () {
    final sideways = img.decodeJpg(testPhoto())!;
    sideways.exif.imageIfd.orientation = 6;
    final out = preparePhotoNow(img.encodeJpg(sideways));
    final sent = img.decodeJpg(out.jpeg!)!;
    expect(sent.height, greaterThan(sent.width));
  });

  test('a blurred photo asks for a retake', () {
    expect(preparePhotoNow(testPhoto(blur: 10)).problem, PhotoProblem.blurry);
  });

  test('a slightly soft photo still goes', () {
    expect(preparePhotoNow(testPhoto(blur: 1)).problem, isNull);
  });

  test('a too dark photo asks for a retake', () {
    expect(
      preparePhotoNow(testPhoto(light: 0.2)).problem,
      PhotoProblem.tooDark,
    );
  });

  test('a dim room still goes', () {
    expect(preparePhotoNow(testPhoto(light: 0.55)).problem, isNull);
  });

  test('something that is not a picture is refused', () {
    expect(
      preparePhotoNow(Uint8List.fromList([1, 2, 3, 4])).problem,
      PhotoProblem.unreadable,
    );
  });

  test('tidying up removes pictures and leaves other files', () async {
    final folder = await Directory.systemTemp.createTemp('sweep');
    addTearDown(() => folder.delete(recursive: true));
    final inner = await Directory('${folder.path}/picked').create();
    final gone = [
      File('${folder.path}/image_picker_1.jpg'),
      File('${inner.path}/scaled_2.JPEG'),
      File('${inner.path}/3.heic'),
      for (final type in ['gif', 'avif', 'bmp', 'dng', 'tif', 'jxl'])
        File('${folder.path}/image_picker_1.$type'),
    ];
    final picked = await Directory(
      '${folder.path}/0f8fad5b-d9cb-469f-a165-70867728950e',
    ).create();
    final oddName = File('${picked.path}/scan.raw');
    gone.add(oddName);
    final kept = File('${folder.path}/notes.txt');
    for (final f in [...gone, kept]) {
      await f.writeAsString('x');
    }
    await deletePictures(folder);
    for (final f in gone) {
      expect(await f.exists(), isFalse, reason: f.path);
    }
    expect(await kept.exists(), isTrue);
    expect(await picked.exists(), isFalse);
  });
}
