import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../app/theme/simple_mode_theme.dart';
import '../../../../core/speech/speech_reader.dart';

/// Banner mức độ của hộp thoại cảnh báo, kèm icon loa nhỏ bên phải.
///
/// Bấm loa để đọc to [text]. Đã đọc thì không dừng được bằng tay: chỉ dừng khi
/// hộp thoại đóng (widget bị gỡ) hoặc app xuống nền, để người lớn tuổi nghe hết
/// cảnh báo. Icon phóng to/thu nhỏ nhẹ khi đang đọc.
/// Engine treo (vd. iOS không báo xong) thì tự về trạng thái nghỉ, vì người dùng không dừng tay được.
/// Lời đọc dài nhất khoảng 400 ký tự, đọc chậm vẫn dưới 60 giây.
const _maxSpeechDuration = Duration(seconds: 90);

class ReadAloudBanner extends StatefulWidget {
  const ReadAloudBanner({
    super.key,
    required this.text,
    required this.title,
    required this.icon,
    required this.backgroundColor,
    required this.foregroundColor,
    this.reader,
    this.padding = const EdgeInsets.symmetric(
      horizontal: AppSpacing.md,
      vertical: 2,
    ),
    this.iconSize = 18,
    this.titleStyle,
    this.errorStyle,
  });

  final String text;
  final String title;
  final IconData icon;
  final Color backgroundColor;
  final Color foregroundColor;
  final EdgeInsetsGeometry padding;
  final double iconSize;
  final TextStyle? titleStyle;
  final TextStyle? errorStyle;

  /// Null thì tạo [FlutterTtsSpeechReader] và khởi động engine ngay khi banner hiện.
  final SpeechReader? reader;

  static const unavailableMessage =
      'Máy chưa có giọng đọc tiếng Việt. Hãy cài giọng tiếng Việt trong '
      'Cài đặt > Chuyển văn bản thành giọng nói.';

  static const engineErrorMessage = 'Không đọc được lúc này. Vui lòng thử lại.';

  @override
  State<ReadAloudBanner> createState() => _ReadAloudBannerState();
}

class _ReadAloudBannerState extends State<ReadAloudBanner>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  late final SpeechReader _reader = widget.reader ?? FlutterTtsSpeechReader();
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );
  late final Animation<double> _scale = Tween<double>(begin: 1.0, end: 1.2)
      .animate(CurvedAnimation(parent: _pulse, curve: Curves.easeInOut));

  bool _speaking = false;
  String? _error;
  int _session = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Cấu hình engine từ trước để lần bấm đầu không phải chờ.
    _reader.warmUp();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncPulse();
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
    if (_speaking) _reader.stop();
    _pulse.dispose();
    super.dispose();
  }

  void _syncPulse() {
    final animate = _speaking && !MediaQuery.disableAnimationsOf(context);
    if (animate) {
      if (!_pulse.isAnimating) _pulse.repeat(reverse: true);
    } else {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  Future<void> _speak() async {
    if (_speaking) return; // Không cho dừng bằng tay.
    // Lượt đọc cũ kết thúc muộn không được tắt trạng thái của lượt mới.
    final session = ++_session;
    setState(() {
      _speaking = true;
      _error = null;
    });
    _syncPulse();
    try {
      await _reader.speak(widget.text).timeout(_maxSpeechDuration);
    } on TimeoutException {
      debugPrint('ReadAloudBanner: speech timed out');
      await _reader.stop();
    } on SpeechException catch (e) {
      debugPrint('ReadAloudBanner: $e');
      _showError(e.reason == SpeechFailure.voiceMissing
          ? ReadAloudBanner.unavailableMessage
          : ReadAloudBanner.engineErrorMessage);
    } catch (e) {
      // Lỗi ngoài dự kiến từ plugin vẫn phải báo, không để lọt khỏi onPressed.
      debugPrint('ReadAloudBanner: unexpected $e');
      _showError(ReadAloudBanner.engineErrorMessage);
    } finally {
      if (mounted && session == _session) {
        setState(() => _speaking = false);
        _syncPulse();
      }
    }
  }

  void _showError(String message) {
    if (mounted) setState(() => _error = message);
  }

  Future<void> _stop() async {
    if (!_speaking) return;
    setState(() => _speaking = false);
    _syncPulse();
    await _reader.stop();
  }

  @override
  Widget build(BuildContext context) {
    final fg = widget.foregroundColor;
    return Container(
      color: widget.backgroundColor,
      padding: widget.padding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(widget.icon, color: fg, size: widget.iconSize),
              const SizedBox(width: AppSpacing.xs + 2),
              Expanded(
                child: Text(
                  widget.title,
                  style: widget.titleStyle ??
                      AppTextStyles.caption.copyWith(
                        color: fg,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                ),
              ),
              ScaleTransition(
                scale: _scale,
                child: IconButton(
                  key: const Key('read_aloud_button'),
                  tooltip: 'Nghe cảnh báo',
                  onPressed: _speak,
                  constraints: const BoxConstraints(
                    minWidth: SimpleModeSizes.minTapTarget,
                    minHeight: SimpleModeSizes.minTapTarget,
                  ),
                  icon: Icon(
                    _speaking
                        ? Icons.volume_up_rounded
                        : Icons.volume_up_outlined,
                    color: fg,
                    size: 26,
                  ),
                ),
              ),
            ],
          ),
          if (_error case final message?)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: Text(
                message,
                key: const Key('read_aloud_error'),
                style: widget.errorStyle ??
                    AppTextStyles.body.copyWith(
                      color: AppColors.danger,
                      fontSize: 14,
                    ),
              ),
            ),
        ],
      ),
    );
  }
}
