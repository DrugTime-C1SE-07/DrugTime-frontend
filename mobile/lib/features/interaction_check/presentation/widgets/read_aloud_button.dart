import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../app/theme/simple_mode_theme.dart';
import '../../../../core/speech/speech_reader.dart';

/// Nút "Nghe cảnh báo": bấm để đọc to [text], bấm lần nữa để dừng.
/// Tự dừng khi widget bị gỡ (đóng hộp thoại) hoặc app xuống nền.
class ReadAloudButton extends StatefulWidget {
  const ReadAloudButton({super.key, required this.text, this.reader});

  final String text;

  /// Null thì tạo [FlutterTtsSpeechReader] ở lần bấm đầu, để mở hộp thoại không chạm plugin.
  final SpeechReader? reader;

  static const unavailableMessage =
      'Máy chưa có giọng đọc tiếng Việt. Hãy cài giọng tiếng Việt trong '
      'Cài đặt > Chuyển văn bản thành giọng nói.';

  static const engineErrorMessage = 'Không đọc được lúc này. Vui lòng thử lại.';

  @override
  State<ReadAloudButton> createState() => _ReadAloudButtonState();
}

class _ReadAloudButtonState extends State<ReadAloudButton>
    with WidgetsBindingObserver {
  SpeechReader? _reader;
  bool _speaking = false;
  String? _error;
  int _session = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_speaking) _reader?.stop();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_speaking) {
      await _stop();
      return;
    }
    // Lượt đọc cũ kết thúc muộn không được tắt trạng thái của lượt mới.
    final session = ++_session;
    setState(() {
      _speaking = true;
      _error = null;
    });
    try {
      final reader = _reader ??= widget.reader ?? FlutterTtsSpeechReader();
      await reader.speak(widget.text);
    } on SpeechException catch (e) {
      debugPrint('ReadAloudButton: $e');
      _showError(e.reason == SpeechFailure.voiceMissing
          ? ReadAloudButton.unavailableMessage
          : ReadAloudButton.engineErrorMessage);
    } catch (e) {
      // Lỗi ngoài dự kiến từ plugin vẫn phải báo, không để lọt khỏi onPressed.
      debugPrint('ReadAloudButton: unexpected $e');
      _showError(ReadAloudButton.engineErrorMessage);
    } finally {
      if (mounted && session == _session) setState(() => _speaking = false);
    }
  }

  void _showError(String message) {
    if (mounted) setState(() => _error = message);
  }

  Future<void> _stop() async {
    if (!_speaking) return;
    setState(() => _speaking = false);
    await _reader?.stop();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          key: const Key('read_aloud_button'),
          onPressed: _toggle,
          icon: Icon(
            _speaking ? Icons.stop_circle_outlined : Icons.volume_up_rounded,
            size: 22,
          ),
          label: Text(
            _speaking ? 'Dừng đọc' : 'Nghe cảnh báo',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.brand,
            side: const BorderSide(color: AppColors.brand, width: 1.5),
            minimumSize: const Size.fromHeight(SimpleModeSizes.minTapTarget),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
          ),
        ),
        if (_error case final message?)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Text(
              message,
              key: const Key('read_aloud_error'),
              style: AppTextStyles.body.copyWith(
                color: AppColors.danger,
                fontSize: 14,
              ),
            ),
          ),
      ],
    );
  }
}
