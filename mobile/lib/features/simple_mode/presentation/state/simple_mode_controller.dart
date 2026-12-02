import 'package:flutter/widgets.dart';

import '../../data/simple_mode_store.dart';

/// Controls device-local Simple Mode state and persists changes via [SimpleModePreferenceStore].
class SimpleModeController extends ChangeNotifier {
  SimpleModeController({SimpleModePreferenceStore? store})
      : _store = store ?? MemorySimpleModeStore();

  final SimpleModePreferenceStore _store;

  bool _enabled = false;
  bool _loaded = false;

  bool get enabled => _enabled;
  bool get loaded => _loaded;

  Future<void> load() async {
    bool stored;
    try {
      stored = await _store.readEnabled();
    } catch (_) {
      stored = false;
    }
    _enabled = stored;
    _loaded = true;
    notifyListeners();
  }

  Future<void> setEnabled(bool value) async {
    if (_loaded && _enabled == value) return;
    _enabled = value;
    _loaded = true;
    notifyListeners();
    await _store.writeEnabled(value);
  }

  Future<void> toggle() => setEnabled(!_enabled);
}

/// Exposes [SimpleModeController] down the widget tree.
class SimpleModeScope extends InheritedNotifier<SimpleModeController> {
  const SimpleModeScope({
    super.key,
    required SimpleModeController controller,
    required super.child,
  }) : super(notifier: controller);

  static SimpleModeController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SimpleModeScope>()?.notifier;

  static SimpleModeController of(BuildContext context) {
    final controller = maybeOf(context);
    assert(controller != null, 'SimpleModeScope not found in context');
    return controller!;
  }

  static SimpleModeController read(BuildContext context) {
    final controller =
        context.getInheritedWidgetOfExactType<SimpleModeScope>()?.notifier;
    assert(controller != null, 'SimpleModeScope not found in context');
    return controller!;
  }
}
