import 'package:flutter/widgets.dart';

import '../../domain/entities/email_change.dart';
import '../../domain/entities/health_profile.dart';
import '../../domain/repositories/email_change_repository.dart';

enum EmailChangeStep {
  enterNewEmail,
  verifyCurrentOtp,
  verifyNewOtp,
  completed,
}

class EmailChangeController extends ChangeNotifier {
  EmailChangeController(this._repository);

  final EmailChangeRepository? _repository;

  EmailChangeStep step = EmailChangeStep.enterNewEmail;
  String? currentEmail;
  String? pendingNewEmail;
  String? challengeId;
  DateTime? expiresAt;
  bool busy = false;
  EmailChangeFailure? error;
  String? _localError;
  String? notice;

  int _generation = 0;
  bool _disposed = false;

  String? get errorMessage => _localError ?? error?.message;

  bool _valid(int generation) => !_disposed && generation == _generation;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void reset({String? currentEmail, bool notify = true}) {
    _generation++;
    this.currentEmail = currentEmail?.trim().toLowerCase();
    step = EmailChangeStep.enterNewEmail;
    pendingNewEmail = null;
    challengeId = null;
    expiresAt = null;
    busy = false;
    error = null;
    _localError = null;
    notice = null;
    if (notify) _notify();
  }

  void clearError() {
    if (error == null && _localError == null) return;
    error = null;
    _localError = null;
    _notify();
  }

  void backToEmailInput() {
    if (busy) return;
    _generation++;
    step = EmailChangeStep.enterNewEmail;
    challengeId = null;
    expiresAt = null;
    error = null;
    _localError = null;
    notice = null;
    _notify();
  }

  Future<bool> start(String rawNewEmail) async {
    if (busy) return false;
    final trimmed = rawNewEmail.trim().toLowerCase();
    if (trimmed.isEmpty) {
      _localError = 'Vui lòng nhập email mới.';
      error = null;
      _notify();
      return false;
    }
    final formatError = ProfileDraft.validateEmail(trimmed);
    if (formatError != null) {
      _localError = formatError;
      error = null;
      _notify();
      return false;
    }
    if (currentEmail != null &&
        currentEmail!.isNotEmpty &&
        trimmed == currentEmail) {
      _localError = 'Email mới phải khác email hiện tại.';
      error = null;
      _notify();
      return false;
    }
    return _issueChallenge(trimmed);
  }

  Future<bool> resendCurrentOtp() async {
    final target = pendingNewEmail;
    if (busy || target == null || target.isEmpty) return false;
    return _issueChallenge(target);
  }

  Future<bool> _issueChallenge(String normalizedEmail) async {
    final repo = _repository;
    if (repo == null) {
      error = const EmailChangeFailure(EmailChangeFailureKind.unsupported);
      _localError = null;
      _notify();
      return false;
    }
    final gen = _generation;
    busy = true;
    error = null;
    _localError = null;
    notice = null;
    _notify();
    try {
      final challenge = await repo.start(normalizedEmail);
      if (!_valid(gen)) return false;
      pendingNewEmail = normalizedEmail;
      challengeId = challenge.challengeId;
      expiresAt = challenge.expiresAt;
      step = EmailChangeStep.verifyCurrentOtp;
      return true;
    } on EmailChangeFailure catch (failure) {
      if (!_valid(gen)) return false;
      error = failure;
      return false;
    } finally {
      if (_valid(gen)) {
        busy = false;
        _notify();
      }
    }
  }

  Future<bool> verifyCurrentOtp(String rawOtp) async {
    if (busy) return false;
    final otp = rawOtp.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(otp)) {
      _localError = 'Vui lòng nhập đủ 6 chữ số OTP.';
      error = null;
      _notify();
      return false;
    }
    final id = challengeId;
    final repo = _repository;
    if (id == null || repo == null) {
      error = EmailChangeFailure(
        repo == null
            ? EmailChangeFailureKind.unsupported
            : EmailChangeFailureKind.invalidOtp,
      );
      _localError = null;
      _notify();
      return false;
    }
    final gen = _generation;
    busy = true;
    error = null;
    _localError = null;
    notice = null;
    _notify();
    try {
      final next = await repo.verifyCurrent(challengeId: id, otp: otp);
      if (!_valid(gen)) return false;
      challengeId = next.challengeId;
      expiresAt = next.expiresAt;
      step = EmailChangeStep.verifyNewOtp;
      return true;
    } on EmailChangeFailure catch (failure) {
      if (!_valid(gen)) return false;
      error = failure;
      return false;
    } finally {
      if (_valid(gen)) {
        busy = false;
        _notify();
      }
    }
  }

  Future<bool> confirmNewOtp(String rawOtp) async {
    if (busy) return false;
    final otp = rawOtp.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(otp)) {
      _localError = 'Vui lòng nhập đủ 6 chữ số OTP.';
      error = null;
      _notify();
      return false;
    }
    final id = challengeId;
    final repo = _repository;
    if (id == null || repo == null) {
      error = EmailChangeFailure(
        repo == null
            ? EmailChangeFailureKind.unsupported
            : EmailChangeFailureKind.invalidOtp,
      );
      _localError = null;
      _notify();
      return false;
    }
    final gen = _generation;
    busy = true;
    error = null;
    _localError = null;
    notice = null;
    _notify();
    try {
      await repo.confirm(challengeId: id, otp: otp);
      if (!_valid(gen)) return false;
      step = EmailChangeStep.completed;
      notice = 'Đã cập nhật email đăng nhập.';
      return true;
    } on EmailChangeFailure catch (failure) {
      if (!_valid(gen)) return false;
      error = failure;
      return false;
    } finally {
      if (_valid(gen)) {
        busy = false;
        _notify();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    super.dispose();
  }
}

class EmailChangeScope extends InheritedNotifier<EmailChangeController> {
  const EmailChangeScope({
    super.key,
    required EmailChangeController controller,
    required super.child,
  }) : super(notifier: controller);

  static EmailChangeController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<EmailChangeScope>()?.notifier;

  static EmailChangeController? maybeRead(BuildContext context) =>
      context.getInheritedWidgetOfExactType<EmailChangeScope>()?.notifier;

  static EmailChangeController of(BuildContext context) => maybeOf(context)!;

  static EmailChangeController read(BuildContext context) =>
      maybeRead(context)!;
}
