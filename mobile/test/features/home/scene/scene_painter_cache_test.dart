import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:drugtime_mobile/features/home/presentation/scene/astronomy.dart';
import 'package:drugtime_mobile/features/home/presentation/scene/scene_layout.dart';
import 'package:drugtime_mobile/features/home/presentation/scene/scene_painter.dart';
import 'package:drugtime_mobile/features/home/presentation/scene/sky_palette.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

const _size = Size(390, 290);

ScenePainter _painter(SkyNow sky, SceneLayout layout,
        {SceneLayerCache? cache, double t = 0}) =>
    ScenePainter(
      sky: sky,
      palette: SkyPalette.at(sky.sun.altitude, moonLight: sky.moonLight),
      layout: layout,
      time: () => t,
      cache: cache,
    );

Future<Uint8List> _pixels(ScenePainter painter) async {
  final recorder = ui.PictureRecorder();
  painter.paint(Canvas(recorder), _size);
  final picture = recorder.endRecording();
  final image =
      await picture.toImage(_size.width.toInt(), _size.height.toInt());
  final data = await image.toByteData();
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List();
}

void main() {
  final layout = SceneLayout(size: _size, top: 24);

  for (final (label, at) in [
    ('day', DateTime.utc(2026, 11, 30, 2)), // 09:00 VN
    ('night', DateTime.utc(2026, 11, 30, 14)), // 21:00 VN, có sao và trăng
  ]) {
    test('cached static layers look the same as painting directly ($label)',
        () async {
      final sky = SkyNow.at(at);
      final cache = SceneLayerCache();
      addTearDown(cache.dispose);
      final direct = await _pixels(_painter(sky, layout, t: 3.2));
      final cached = await _pixels(_painter(sky, layout, cache: cache, t: 3.2));
      expect(direct.length, cached.length);
      var maxDiff = 0, off = 0;
      for (var i = 0; i < direct.length; i++) {
        final d = (direct[i] - cached[i]).abs();
        if (d > maxDiff) maxDiff = d;
        if (d > 2) off++;
      }
      // chỉ sai số làm tròn khi ghép ảnh, không lệch hình
      expect(maxDiff, lessThanOrEqualTo(8));
      expect(off / direct.length, lessThan(.01));
    });
  }

  test('static layers render once across frames and again when the sky changes',
      () async {
    final cache = SceneLayerCache();
    addTearDown(cache.dispose);
    final sky = SkyNow.at(DateTime.utc(2026, 11, 30, 2));
    final palette = SkyPalette.at(sky.sun.altitude, moonLight: sky.moonLight);
    for (var frame = 0; frame < 30; frame++) {
      final recorder = ui.PictureRecorder();
      ScenePainter(
              sky: sky,
              palette: palette,
              layout: layout,
              time: () => frame / 60,
              cache: cache)
          .paint(Canvas(recorder), _size);
      recorder.endRecording().dispose();
    }
    expect(cache.renders, 1);

    final later = SkyNow.at(DateTime.utc(2026, 11, 30, 3));
    final recorder = ui.PictureRecorder();
    _painter(later, layout, cache: cache).paint(Canvas(recorder), _size);
    recorder.endRecording().dispose();
    expect(cache.renders, 2);
  });
}
