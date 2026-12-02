import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../shared/widgets/profile_flow_widgets.dart';
import '../../../auth/presentation/widgets/otp_pin_input.dart';
import '../state/email_change_controller.dart';
import '../widgets/profile_form_fields.dart';

class EmailChangeArgs {
  const EmailChangeArgs({this.currentEmail});
  final String? currentEmail;
}

class EmailChangeScreen extends StatefulWidget {
  const EmailChangeScreen({
    super.key,
    this.currentEmail,
    this.controller,
  });

  final String? currentEmail;
  final EmailChangeController? controller;

  @override
  State<EmailChangeScreen> createState() => _EmailChangeScreenState();
}

class _EmailChangeScreenState extends State<EmailChangeScreen> {
  final _newEmailController = TextEditingController();
  final _currentOtpController = TextEditingController();
  final _newOtpController = TextEditingController();
  final _currentOtpFocus = FocusNode();
  final _newOtpFocus = FocusNode();

  EmailChangeController? _ownedController;
  EmailChangeController? _boundController;
  Timer? _resendTimer;
  int _resendSeconds = 0;

  EmailChangeController get _controller {
    final provided = widget.controller ?? EmailChangeScope.maybeOf(context);
    if (provided != null) return provided;
    return _ownedController ??= EmailChangeController(null);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = widget.controller ?? EmailChangeScope.maybeOf(context);
    final resolved = next ?? (_ownedController ??= EmailChangeController(null));
    if (!identical(_boundController, resolved)) {
      _boundController = resolved;
      resolved.reset(currentEmail: widget.currentEmail, notify: false);
    }
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _newEmailController.dispose();
    _currentOtpController.dispose();
    _newOtpController.dispose();
    _currentOtpFocus.dispose();
    _newOtpFocus.dispose();
    _ownedController?.dispose();
    super.dispose();
  }

  void _startResendCooldown() {
    _resendTimer?.cancel();
    setState(() => _resendSeconds = 60);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendSeconds <= 1) {
        timer.cancel();
        setState(() => _resendSeconds = 0);
      } else {
        setState(() => _resendSeconds--);
      }
    });
  }

  Future<void> _submitNewEmail() async {
    final c = _controller;
    final ok = await c.start(_newEmailController.text);
    if (!mounted || !ok) return;
    _currentOtpController.clear();
    _startResendCooldown();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _currentOtpFocus.requestFocus();
    });
  }

  Future<void> _resendCurrentOtp() async {
    final c = _controller;
    final ok = await c.resendCurrentOtp();
    if (!mounted || !ok) return;
    _currentOtpController.clear();
    _startResendCooldown();
  }

  Future<void> _verifyCurrentOtp() async {
    final c = _controller;
    final ok = await c.verifyCurrentOtp(_currentOtpController.text);
    if (!mounted || !ok) return;
    _newOtpController.clear();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _newOtpFocus.requestFocus();
    });
  }

  Future<void> _confirmNewOtp() async {
    final c = _controller;
    final ok = await c.confirmNewOtp(_newOtpController.text);
    if (!mounted || !ok) return;
    Navigator.of(context).pop<String?>(c.pendingNewEmail);
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final stepNumber = switch (c.step) {
          EmailChangeStep.enterNewEmail => 1,
          EmailChangeStep.verifyCurrentOtp => 2,
          EmailChangeStep.verifyNewOtp || EmailChangeStep.completed => 3,
        };
        return Scaffold(
          backgroundColor: AppColors.canvas,
          appBar: ProfileFlowHeader(
            'Đổi email đăng nhập',
            titleScale: MediaQuery.textScalerOf(context).scale(18) / 18,
            backgroundColor: AppColors.canvas,
          ),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _StepBanner(step: stepNumber),
                  const SizedBox(height: AppSpacing.lg),
                  if (c.step == EmailChangeStep.enterNewEmail)
                    _buildEnterEmailStep(c)
                  else if (c.step == EmailChangeStep.verifyCurrentOtp)
                    _buildVerifyCurrentStep(c)
                  else
                    _buildVerifyNewStep(c),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildEnterEmailStep(EmailChangeController c) {
    final current = c.currentEmail;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (current != null && current.isNotEmpty) ...[
          ProfileFlowCard(
            color: AppColors.brandTint,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Email hiện tại',
                  style: AppTextStyles.captionStrong.copyWith(
                    color: AppColors.brand,
                  ),
                ),
                const SizedBox(height: 4),
                Text(current, style: AppTextStyles.bodyStrong),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
        ],
        Text(
          'Để bảo vệ tài khoản, chúng tôi sẽ gửi mã OTP 6 chữ số tới email hiện tại trước, sau đó gửi mã xác nhận tới email mới.',
          style: AppTextStyles.body.copyWith(color: AppColors.inkMuted),
        ),
        const SizedBox(height: AppSpacing.lg),
        ProfileField(
          label: 'Email mới',
          child: TextFormField(
            key: const Key('email-change-new-email'),
            controller: _newEmailController,
            enabled: !c.busy,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            style: profileFieldTextStyle,
            onChanged: (_) => c.clearError(),
            onFieldSubmitted: (_) => _submitNewEmail(),
            decoration: profileFieldDecoration(
              hintText: 'nhap-email-moi@example.com',
            ),
          ),
        ),
        if (c.errorMessage case final message?) ...[
          _ErrorBanner(message: message),
          const SizedBox(height: AppSpacing.md),
        ],
        FilledButton(
          key: const Key('email-change-send-otp'),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(AppSizes.fieldCompact),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.field),
            ),
          ),
          onPressed: c.busy ? null : _submitNewEmail,
          child: Text(c.busy ? 'Đang gửi mã…' : 'Gửi mã OTP'),
        ),
      ],
    );
  }

  Widget _buildVerifyCurrentStep(EmailChangeController c) {
    final targetEmail = c.currentEmail ?? 'email hiện tại';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Xác minh email hiện tại',
          style: AppTextStyles.heading,
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Nhập mã OTP gồm 6 chữ số đã gửi tới $targetEmail.',
          style: AppTextStyles.body.copyWith(color: AppColors.inkMuted),
        ),
        const SizedBox(height: AppSpacing.xl),
        OtpPinInput(
          inputKey: const Key('email-change-current-otp-input'),
          controller: _currentOtpController,
          focusNode: _currentOtpFocus,
          hasError: c.errorMessage != null,
          enabled: !c.busy,
          onChanged: (_) => c.clearError(),
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton(
              key: const Key('email-change-resend'),
              onPressed:
                  c.busy || _resendSeconds > 0 ? null : _resendCurrentOtp,
              child: Text(
                _resendSeconds > 0
                    ? 'Gửi lại mã (${_resendSeconds}s)'
                    : 'Gửi lại mã',
              ),
            ),
            TextButton(
              key: const Key('email-change-back'),
              onPressed: c.busy ? null : c.backToEmailInput,
              child: const Text('Đổi email mới khác'),
            ),
          ],
        ),
        if (c.errorMessage case final message?) ...[
          const SizedBox(height: AppSpacing.sm),
          _ErrorBanner(message: message),
        ],
        const SizedBox(height: AppSpacing.lg),
        FilledButton(
          key: const Key('email-change-verify-current'),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(AppSizes.fieldCompact),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.field),
            ),
          ),
          onPressed: c.busy ? null : _verifyCurrentOtp,
          child: Text(c.busy ? 'Đang xác minh…' : 'Xác nhận email hiện tại'),
        ),
      ],
    );
  }

  Widget _buildVerifyNewStep(EmailChangeController c) {
    final targetEmail = c.pendingNewEmail ?? 'email mới';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Xác minh email mới',
          style: AppTextStyles.heading,
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Nhập mã OTP gồm 6 chữ số đã gửi tới $targetEmail để hoàn tất đổi email đăng nhập.',
          style: AppTextStyles.body.copyWith(color: AppColors.inkMuted),
        ),
        const SizedBox(height: AppSpacing.xl),
        OtpPinInput(
          inputKey: const Key('email-change-new-otp-input'),
          controller: _newOtpController,
          focusNode: _newOtpFocus,
          hasError: c.errorMessage != null,
          enabled: !c.busy,
          onChanged: (_) => c.clearError(),
        ),
        const SizedBox(height: AppSpacing.md),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            key: const Key('email-change-restart'),
            onPressed: c.busy ? null : c.backToEmailInput,
            child: const Text('Bắt đầu lại'),
          ),
        ),
        if (c.errorMessage case final message?) ...[
          const SizedBox(height: AppSpacing.sm),
          _ErrorBanner(message: message),
        ],
        const SizedBox(height: AppSpacing.lg),
        FilledButton(
          key: const Key('email-change-confirm'),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(AppSizes.fieldCompact),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.field),
            ),
          ),
          onPressed: c.busy ? null : _confirmNewOtp,
          child: Text(c.busy ? 'Đang hoàn tất…' : 'Hoàn tất đổi email'),
        ),
      ],
    );
  }
}

class _StepBanner extends StatelessWidget {
  const _StepBanner({required this.step});

  final int step;

  @override
  Widget build(BuildContext context) {
    final labels = [
      '1. Nhập email mới',
      '2. OTP email cũ',
      '3. OTP email mới',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Bước $step/3 · ${labels[step - 1]}',
          style: AppTextStyles.captionStrong.copyWith(color: AppColors.brand),
        ),
        const SizedBox(height: AppSpacing.xs),
        ClipRRect(
          borderRadius: BorderRadius.circular(9999),
          child: LinearProgressIndicator(
            value: step / 3,
            minHeight: 6,
            backgroundColor: AppColors.border,
            valueColor: const AlwaysStoppedAnimation<Color>(AppColors.brand),
          ),
        ),
      ],
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        key: const Key('email-change-error'),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.dangerBg,
          borderRadius: BorderRadius.circular(AppRadius.field),
          border: Border.all(color: AppColors.danger.withValues(alpha: 0.3)),
        ),
        child: Text(
          message,
          style: AppTextStyles.body.copyWith(color: AppColors.danger),
        ),
      ),
    );
  }
}
