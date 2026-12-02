import 'package:flutter/services.dart';

/// Haptic and audio confirmation feedback for Simple Mode.
abstract interface class SimpleModeFeedback {
  Future<void> confirmSuccess();
  Future<void> confirmError();
}

class SystemSimpleModeFeedback implements SimpleModeFeedback {
  const SystemSimpleModeFeedback();

  @override
  Future<void> confirmSuccess() async {
    await HapticFeedback.mediumImpact();
    await SystemSound.play(SystemSoundType.click);
  }

  @override
  Future<void> confirmError() async {
    await HapticFeedback.heavyImpact();
  }
}
