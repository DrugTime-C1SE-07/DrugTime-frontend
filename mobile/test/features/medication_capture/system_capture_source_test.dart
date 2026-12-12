import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:drugtime_mobile/features/medication_capture/data/system_capture_source.dart';
import 'package:drugtime_mobile/features/medication_capture/domain/capture_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('status read and explicit request are distinguished; settings delegated',
      () async {
    final requests = <bool>[];
    var settings = 0;
    final source = SystemCaptureSource(permissionCheck: (request) async {
      requests.add(request);
      return request
          ? CapturePermission.permanentlyDenied
          : CapturePermission.denied;
    }, settings: () async {
      settings++;
    });
    expect(await source.permission(), CapturePermission.denied);
    expect(await source.permission(request: true),
        CapturePermission.permanentlyDenied);
    await source.openSettings();
    expect(requests, [false, true]);
    expect(settings, 1);
    source.dispose();
  });
  test(
      'Settings launch failure is propagated so the camera screen can offer retry',
      () async {
    final source = SystemCaptureSource(settings: () async {
      throw const CaptureFailure('Không mở được Cài đặt.');
    });
    await expectLater(source.openSettings(), throwsA(isA<CaptureFailure>()));
    source.dispose();
  });
  test(
      'consume removes only returned app-cache staging; never gallery original',
      () async {
    final root = await Directory.systemTemp.createTemp('capture-source-');
    final cache = await Directory('${root.path}/cache').create();
    final staging = File('${cache.path}/camera.jpg');
    await staging.writeAsBytes([1, 2, 3]);
    final original = File('${root.path}/gallery.jpg');
    await original.writeAsBytes([4, 5, 6]);
    final source = SystemCaptureSource(cacheDirectory: () async => cache);
    expect(await source.consume(XFile(staging.path)), [1, 2, 3]);
    expect(await staging.exists(), isFalse);
    expect(await source.consume(XFile(original.path)), [4, 5, 6]);
    expect(await original.exists(), isTrue);
    source.dispose();
    await root.delete(recursive: true);
  });
  test('iOS delegates camera permission check/request and accepts limited',
      () async {
    const channel = MethodChannel('flutter.baseflow.com/permissions/methods');
    final calls = <String>[];
    var statusCode = 1; // PermissionStatus.granted
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (call.method == 'checkPermissionStatus') {
        return statusCode;
      }
      if (call.method == 'requestPermissions') {
        return <int, int>{1: statusCode};
      }
      return null;
    });
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final source = SystemCaptureSource();
    try {
      expect(await source.permission(), CapturePermission.granted);
      statusCode = 3; // PermissionStatus.limited
      expect(
          await source.permission(request: true), CapturePermission.granted);
      statusCode = 4; // PermissionStatus.permanentlyDenied
      expect(await source.permission(request: true),
          CapturePermission.permanentlyDenied);
      expect(calls, [
        'checkPermissionStatus',
        'requestPermissions',
        'requestPermissions',
      ]);
    } finally {
      debugDefaultTargetPlatformOverride = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      source.dispose();
    }
  });
}
