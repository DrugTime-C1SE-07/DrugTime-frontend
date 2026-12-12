import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

Directory _mobileRoot() {
  var dir = Directory.current.absolute;
  while (true) {
    if (File(p.join(dir.path, 'pubspec.yaml')).existsSync()) {
      return dir;
    }
    final parent = dir.parent;
    if (parent.path == dir.path) {
      throw StateError('Could not locate mobile pubspec.yaml from ${Directory.current.path}');
    }
    dir = parent;
  }
}

String _resolveBashExecutable() {
  if (!Platform.isWindows) {
    const unixBash = '/bin/bash';
    return File(unixBash).existsSync() ? unixBash : 'bash';
  }
  const candidates = [
    r'C:\Program Files\Git\bin\bash.exe',
    r'C:\Program Files (x86)\Git\bin\bash.exe',
  ];
  for (final candidate in candidates) {
    if (File(candidate).existsSync()) {
      return candidate;
    }
  }
  final whereGit = Process.runSync('where', ['git']);
  if (whereGit.exitCode == 0) {
    for (final line in whereGit.stdout.toString().split(RegExp(r'\r?\n'))) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      final gitRoot = File(trimmed).parent.parent.path;
      final bashPath = p.join(gitRoot, 'bin', 'bash.exe');
      if (File(bashPath).existsSync()) {
        return bashPath;
      }
    }
  }
  throw StateError('Git Bash executable not found on Windows host');
}

({int exitCode, String stdout, String stderr, String githubOutput})
    _runConfigScript(
  File scriptFile,
  Map<String, String> extraEnv,
) {
  final bash = _resolveBashExecutable();
  final tempDir = Directory.systemTemp.createTempSync('drugtime_ios_ci_');
  final outputFile = File(p.join(tempDir.path, 'github_output.txt'))
    ..createSync();
  try {
    final env = <String, String>{
      'GITHUB_OUTPUT': outputFile.path,
      if (Platform.isWindows)
        'PATH': [
          File(bash).parent.path,
          p.join(File(bash).parent.parent.path, 'usr', 'bin'),
        ].join(';')
      else
        'PATH': '/usr/local/bin:/usr/bin:/bin',
      ...extraEnv,
    };
    final result = Process.runSync(
      bash,
      [scriptFile.path],
      environment: env,
      includeParentEnvironment: false,
    );
    return (
      exitCode: result.exitCode,
      stdout: result.stdout.toString(),
      stderr: result.stderr.toString(),
      githubOutput: outputFile.readAsStringSync(),
    );
  } finally {
    tempDir.deleteSync(recursive: true);
  }
}

void main() {
  final mobileDir = _mobileRoot();
  final frontendDir = mobileDir.parent;
  final scriptFile = File(
    p.join(frontendDir.path, '.github', 'scripts', 'resolve-ios-build-config.sh'),
  );
  final workflowFile = File(
    p.join(frontendDir.path, '.github', 'workflows', 'mobile-ios-ipa.yml'),
  );

  group('T-U1..T-U3: resolve-ios-build-config.sh', () {
    test('uses LF line endings without CR bytes', () {
      expect(scriptFile.existsSync(), isTrue);
      final bytes = scriptFile.readAsBytesSync();
      expect(bytes.contains(0x0D), isFalse, reason: 'Shell script must use LF');
    });

    test('T-U1: prefers workflow input over variable, trims whitespace and trailing slashes', () {
      final res = _runConfigScript(scriptFile, {
        'INPUT_API_BASE_URL': '  https://api.drugtime.vn/// \t ',
        'VAR_API_BASE_URL': 'https://fallback.drugtime.vn',
      });

      expect(res.exitCode, 0, reason: res.stderr);
      expect(res.stderr, isEmpty);
      expect(res.githubOutput, contains('api_base_url=https://api.drugtime.vn\n'));
      expect(res.githubOutput, contains('invite_link_host=\n'));
    });

    test('T-U2: falls back to repository variable and resolves optional invite_link_host', () {
      final res = _runConfigScript(scriptFile, {
        'INPUT_API_BASE_URL': '   ',
        'VAR_API_BASE_URL': 'https://prod.drugtime.vn/',
        'VAR_INVITE_LINK_HOST': '  drugtime.app  ',
      });

      expect(res.exitCode, 0, reason: res.stderr);
      expect(res.githubOutput, contains('api_base_url=https://prod.drugtime.vn\n'));
      expect(res.githubOutput, contains('invite_link_host=drugtime.app\n'));

      final overrideHost = _runConfigScript(scriptFile, {
        'VAR_API_BASE_URL': 'https://prod.drugtime.vn',
        'INPUT_INVITE_LINK_HOST': ' custom.drugtime.vn ',
        'VAR_INVITE_LINK_HOST': 'fallback.drugtime.vn',
      });
      expect(overrideHost.exitCode, 0, reason: overrideHost.stderr);
      expect(
        overrideHost.githubOutput,
        contains('invite_link_host=custom.drugtime.vn\n'),
      );
    });

    test('T-U2b: emits ATS warning when using plain http://', () {
      final res = _runConfigScript(scriptFile, {
        'INPUT_API_BASE_URL': 'http://127.0.0.1:8000/',
      });

      expect(res.exitCode, 0, reason: res.stderr);
      expect(res.stdout, contains('::warning::'));
      expect(res.githubOutput, contains('api_base_url=http://127.0.0.1:8000\n'));
    });

    test('T-U3: fails clearly when both input and variable are empty or whitespace', () {
      for (final env in [
        <String, String>{},
        {'INPUT_API_BASE_URL': '', 'VAR_API_BASE_URL': ''},
        {'INPUT_API_BASE_URL': '  \t  ', 'VAR_API_BASE_URL': '   '},
      ]) {
        final res = _runConfigScript(scriptFile, env);
        expect(res.exitCode, isNonZero);
        expect(res.stderr, contains('Missing DRUGTIME_API_BASE_URL'));
        expect(res.githubOutput, isEmpty);
      }
    });

    test('T-U3: rejects invalid URLs, internal spaces, newlines and malformed invite hosts', () {
      final invalidCases = <String, Map<String, String>>{
        'missing scheme': {'INPUT_API_BASE_URL': 'api.drugtime.vn'},
        'unsupported scheme': {'INPUT_API_BASE_URL': 'ftp://api.drugtime.vn'},
        'scheme without host': {'INPUT_API_BASE_URL': 'https://'},
        'scheme with slashes only': {'INPUT_API_BASE_URL': 'https:///'},
        'internal space': {'INPUT_API_BASE_URL': 'https://api.drugtime.vn/a b'},
        'newline in api url': {
          'INPUT_API_BASE_URL': 'https://api.drugtime.vn\ninjected=1',
        },
        'newline in invite host': {
          'INPUT_API_BASE_URL': 'https://api.drugtime.vn',
          'INPUT_INVITE_LINK_HOST': 'drugtime.app\ninjected=1',
        },
        'invite host with scheme': {
          'INPUT_API_BASE_URL': 'https://api.drugtime.vn',
          'INPUT_INVITE_LINK_HOST': 'https://drugtime.app',
        },
        'invite host with path': {
          'INPUT_API_BASE_URL': 'https://api.drugtime.vn',
          'INPUT_INVITE_LINK_HOST': 'drugtime.app/link',
        },
        'invite host with spaces': {
          'INPUT_API_BASE_URL': 'https://api.drugtime.vn',
          'INPUT_INVITE_LINK_HOST': 'drug time.app',
        },
      };

      for (final entry in invalidCases.entries) {
        final res = _runConfigScript(scriptFile, entry.value);
        expect(res.exitCode, isNonZero, reason: 'Expected failure for ${entry.key}');
        expect(res.stderr, contains('::error::'), reason: entry.key);
        expect(res.githubOutput, isEmpty, reason: entry.key);
      }
    });
  });

  group('T-U4: mobile-ios-ipa.yml workflow invariants', () {
    test('uses manual workflow_dispatch only, safe env passing, correct step order and no secrets', () {
      expect(workflowFile.existsSync(), isTrue);
      final bytes = workflowFile.readAsBytesSync();
      expect(bytes.contains(0x0D), isFalse, reason: 'Workflow YAML should use LF');
      final text = workflowFile.readAsStringSync();
      final scriptText = scriptFile.readAsStringSync();

      // YAML indentation must not contain tabs.
      expect(RegExp(r'^\t', multiLine: true).hasMatch(text), isFalse);

      // Extract the top-level `on:` section and verify only workflow_dispatch exists.
      final onMatch = RegExp(
        r'^on:\n((?:[ ]+.*\n|\n)*)',
        multiLine: true,
      ).firstMatch(text);
      expect(onMatch, isNotNull);
      final onBlock = onMatch!.group(1)!;
      expect(onBlock, contains('  workflow_dispatch:'));
      expect(RegExp(r'^  push:', multiLine: true).hasMatch(onBlock), isFalse);
      expect(RegExp(r'^  pull_request:', multiLine: true).hasMatch(onBlock), isFalse);

      expect(text, contains('permissions:\n  contents: read'));
      expect(text, contains('runs-on: macos-15'));
      expect(text, contains('timeout-minutes: 45'));
      expect(text, contains("FLUTTER_SWIFT_PACKAGE_MANAGER: 'false'"));
      expect(text, contains("flutter-version: '3.47.9'"));
      expect(text, contains("channel: 'stable'"));
      expect(text, contains('if [ -n "\${INVITE_LINK_HOST}" ]; then'));
      expect(text, contains('retention-days: 14'));
      expect(text, contains('if-no-files-found: error'));

      // Verify critical execution order: validate config -> Flutter setup -> precache -> pub get -> pod install -> unsigned build -> package -> upload.
      final markers = [
        'bash .github/scripts/resolve-ios-build-config.sh',
        'subosito/flutter-action@v2',
        'flutter precache --ios',
        'flutter pub get',
        'pod install --repo-update',
        'build ios --release --no-codesign',
        'ditto "\${APP_PATH}" "\${IPA_DIR}/Payload/Runner.app"',
        'zip -qry "\${IPA_NAME}" Payload',
        '[ ! -s "\${IPA_DIR}/\${IPA_NAME}" ]',
        'actions/upload-artifact@v4',
      ];
      var lastIndex = -1;
      for (final marker in markers) {
        final idx = text.indexOf(marker);
        expect(idx, greaterThan(lastIndex), reason: 'Missing or out-of-order marker: $marker');
        lastIndex = idx;
      }

      // Ensure inputs and vars are only passed via env:, never interpolated inside shell run blocks.
      final runLines = text.split('\n').where((l) => l.contains('run:')).toList();
      for (final line in runLines) {
        expect(line, isNot(contains(r'${{ inputs.')));
        expect(line, isNot(contains(r'${{ vars.')));
      }
      expect(text, contains(r'INPUT_API_BASE_URL: ${{ inputs.api_base_url }}'));
      expect(text, contains(r'VAR_API_BASE_URL: ${{ vars.DRUGTIME_API_BASE_URL }}'));

      // Ensure no Supabase secrets, signing certificates or Firebase iOS config tokens are present.
      const forbiddenTokens = [
        'SUPABASE_',
        'service_role',
        'anon_key',
        '.p12',
        'mobileprovision',
        'GoogleService-Info',
        'DEVELOPMENT_TEAM',
      ];
      final combinedLower = '$text\n$scriptText'.toLowerCase();
      for (final token in forbiddenTokens) {
        expect(
          combinedLower.contains(token.toLowerCase()),
          isFalse,
          reason: 'Forbidden token found: $token',
        );
      }
    });
  });

  group('T-U5: iOS project, Podfile, xcconfig and Info.plist', () {
    test('project.pbxproj targets iOS 15.5 across all build configurations without signing team', () {
      final pbx = File(
        p.join(mobileDir.path, 'ios', 'Runner.xcodeproj', 'project.pbxproj'),
      ).readAsStringSync();

      final targets = RegExp(r'IPHONEOS_DEPLOYMENT_TARGET = ([^;]+);')
          .allMatches(pbx)
          .map((m) => m.group(1)!)
          .toList();
      expect(targets, ['15.5', '15.5', '15.5']);
      expect(pbx, contains('PRODUCT_BUNDLE_IDENTIFIER = vn.drugtime.drugtimeMobile;'));
      expect(pbx, isNot(contains('DEVELOPMENT_TEAM')));
    });

    test('Podfile and Flutter xcconfig files configure CocoaPods for iOS 15.5, ML Kit and camera permission', () {
      final podfile = File(p.join(mobileDir.path, 'ios', 'Podfile'));
      expect(podfile.existsSync(), isTrue);
      expect(podfile.readAsBytesSync().contains(0x0D), isFalse);
      final podText = podfile.readAsStringSync();

      expect(RegExp(r"^platform :ios, '15\.5'", multiLine: true).hasMatch(podText), isTrue);
      expect(podText, contains('use_frameworks!'));
      expect(podText, contains("EXCLUDED_ARCHS[sdk=*]"));
      expect(podText, contains("'armv7'"));
      expect(podText, contains('current_target.nil?'));
      expect(podText, contains('PERMISSION_CAMERA=1'));
      expect(podText, contains(r'$(inherited)'));
      expect(podText.toLowerCase(), isNot(contains('googleservice-info')));

      final debugCfg = File(p.join(mobileDir.path, 'ios', 'Flutter', 'Debug.xcconfig'))
          .readAsStringSync();
      final releaseCfg = File(p.join(mobileDir.path, 'ios', 'Flutter', 'Release.xcconfig'))
          .readAsStringSync();

      const debugPods = '#include? "Pods/Target Support Files/Pods-Runner/Pods-Runner.debug.xcconfig"';
      const releasePods = '#include? "Pods/Target Support Files/Pods-Runner/Pods-Runner.release.xcconfig"';
      const generated = '#include "Generated.xcconfig"';

      expect(debugCfg.indexOf(debugPods), greaterThanOrEqualTo(0));
      expect(debugCfg.indexOf(generated), greaterThan(debugCfg.indexOf(debugPods)));
      expect(releaseCfg.indexOf(releasePods), greaterThanOrEqualTo(0));
      expect(releaseCfg.indexOf(generated), greaterThan(releaseCfg.indexOf(releasePods)));
    });

    test('Info.plist declares NSPhotoLibraryUsageDescription alongside camera and Face ID descriptions', () {
      final plistText = File(p.join(mobileDir.path, 'ios', 'Runner', 'Info.plist'))
          .readAsStringSync();

      expect(plistText, contains('<plist version="1.0">'));
      expect(plistText, contains('</plist>'));
      for (final key in [
        'NSCameraUsageDescription',
        'NSFaceIDUsageDescription',
        'NSPhotoLibraryUsageDescription',
      ]) {
        final match = RegExp(
          '<key>$key</key>\\s*<string>([^<]+)</string>',
        ).firstMatch(plistText);
        expect(match, isNotNull, reason: 'Missing plist key $key');
        expect(match!.group(1)!.trim(), isNotEmpty, reason: 'Empty value for $key');
      }
    });
  });
}
