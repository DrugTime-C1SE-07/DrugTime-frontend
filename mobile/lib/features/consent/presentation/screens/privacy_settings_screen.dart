import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../app/router.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../shared/widgets/profile_flow_widgets.dart';

import '../../../medication/presentation/state/medication_controller.dart';
import '../../domain/entities/consent.dart';
import '../../domain/entities/consent_failure.dart';
import '../state/consent_controller.dart';
import '../widgets/consent_purpose_card.dart';
import '../widgets/consent_texts.dart';

/// Xem và đổi consent từng mục đích. Bật là đồng ý ngay; tắt phải xác nhận vì có hệ quả.
/// Điều khoản không có công tắc (không rút được); chỉ có link đọc lại hai văn bản.
class PrivacySettingsScreen extends StatefulWidget {
  const PrivacySettingsScreen({super.key});

  @override
  State<PrivacySettingsScreen> createState() => _PrivacySettingsScreenState();
}

class _PrivacySettingsScreenState extends State<PrivacySettingsScreen> {
  /// Mục đang gửi request: công tắc của mục đó bị khóa.
  final Set<ConsentPurpose> _pending = {};

  @override
  void initState() {
    super.initState();
    // Luôn đọc lại từ server khi mở màn; sau frame đầu vì load() báo thay đổi ngay.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(ConsentScope.read(context).load());
    });
  }

  Future<void> _toggle(ConsentPurpose purpose, bool value) async {
    if (!value && !await _confirmWithdraw(purpose)) return;
    if (!mounted) return;
    final consents = ConsentScope.read(context);
    final medications = MedicationScope.read(context);
    setState(() => _pending.add(purpose));
    try {
      if (value) {
        await consents.grant(purpose);
      } else {
        await consents.withdraw(purpose);
      }
      // Danh sách thuốc phụ thuộc health_data: tải lại để hiện đúng (dữ liệu hoặc lời mời).
      if (purpose == ConsentPurpose.healthData) unawaited(medications.load());
    } on ConsentFailure catch (failure) {
      // Controller giữ trạng thái cũ nên công tắc tự trở lại vị trí trước.
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
              content: ProfileFlowText(consentFailureMessage(failure))));
      }
    } finally {
      if (mounted) setState(() => _pending.remove(purpose));
    }
  }

  Future<bool> _confirmWithdraw(ConsentPurpose purpose) async {
    final text = consentTexts[purpose]!;
    final simple = profileFlowSimpleMode(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: simple,
        title: ProfileFlowText(text.withdrawTitle),
        content: ProfileFlowText(text.withdrawConsequence),
        actions: [
          TextButton(
            key: const Key('consent-withdraw-cancel'),
            onPressed: () => Navigator.of(context).pop(false),
            style: simple
                ? TextButton.styleFrom(minimumSize: const Size(48, 48))
                : null,
            child: const ProfileFlowText('Hủy'),
          ),
          FilledButton(
            key: const Key('consent-withdraw-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(
                backgroundColor: AppColors.danger,
                minimumSize: simple ? const Size(48, 48) : null),
            child: const ProfileFlowText('Rút đồng ý'),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final consents = ConsentScope.of(context);
    final loading = consents.isLoading && !consents.isLoaded;
    final loadError = consents.loadError;

    return Scaffold(
      backgroundColor: profileFlowCanvas,
      appBar: ProfileFlowHeader('Quyền riêng tư & Bảo mật',
          simpleMode: profileFlowSimpleMode(context),
          titleSize: 17,
          titleScale: MediaQuery.textScalerOf(context).scale(17) / 17,
          backgroundColor: profileFlowCanvas),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 34),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _Section('Quyền riêng tư dữ liệu', rows: [
              _Row('Ai có thể xem hồ sơ của tôi',
                  icon: Icons.people_outline,
                  onTap: () =>
                      Navigator.pushNamed(context, AppRoutes.caregivers)),
            ]),
            const SizedBox(height: 16),
            const _PrivacyNote(
              'Mỗi mục đích được đồng ý hoặc rút riêng. Rút một mục đích không ảnh hưởng các '
              'mục đích khác và có hiệu lực ngay.',
            ),
            const SizedBox(height: AppSpacing.lg),
            if (loading)
              const Padding(
                padding: EdgeInsets.all(AppSpacing.xxl),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (!consents.isLoaded && loadError != null) ...[
              ProfileFlowText(
                consentFailureMessage(loadError),
                key: const Key('privacy-load-error'),
                style: AppTextStyles.body.copyWith(color: AppColors.danger),
              ),
              const SizedBox(height: AppSpacing.md),
              OutlinedButton(
                  onPressed: consents.load,
                  child: const ProfileFlowText('Thử lại')),
            ] else
              for (final purpose in ConsentPurpose.toggleable) ...[
                ConsentPurposeCard(
                  simpleMode: profileFlowSimpleMode(context),
                  purpose: purpose,
                  value: consents.isGranted(purpose),
                  onChanged: _pending.contains(purpose)
                      ? null
                      : (v) => _toggle(purpose, v),
                ),
                const SizedBox(height: AppSpacing.md),
              ],
            const SizedBox(height: AppSpacing.md),
            const _LegalLink(
              key: Key('privacy-link-terms'),
              title: 'Điều khoản dịch vụ',
              route: AppRoutes.termsOfService,
            ),
            const _LegalLink(
              key: Key('privacy-link-privacy'),
              title: 'Chính sách quyền riêng tư',
              route: AppRoutes.privacyPolicy,
            ),
          ]),
        ),
      ),
    );
  }
}

// Figma S08-6 values, local to this screen so other profile screens stay as-is.
const _dataIcon = Color(0xFF0A7468);
const _label = TextStyle(fontSize: 14, height: 20 / 14, color: AppColors.ink);
const _cardShadow = [
  BoxShadow(color: Color(0x08113632), offset: Offset(0, 1), blurRadius: 4),
  BoxShadow(color: Color(0x10113632), offset: Offset(0, 5), blurRadius: 14),
];

class _Section extends StatelessWidget {
  const _Section(this.title, {required this.rows});
  final String title;
  final List<_Row> rows;

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ProfileFlowText(title,
            style: const TextStyle(
                fontSize: 15,
                height: 20 / 15,
                fontWeight: FontWeight.w600,
                color: Color(0xFF213F3C))),
        const SizedBox(height: 8),
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              boxShadow: _cardShadow),
          child: Column(children: [
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0) const Divider(height: 1, color: Color(0xFFEBF0EF)),
              rows[i],
            ],
          ]),
        ),
      ]);
}

class _Row extends StatelessWidget {
  const _Row(this.title, {required this.icon, this.onTap});
  final String title;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Row(children: [
            Icon(icon, size: 16, color: _dataIcon),
            const SizedBox(width: 10),
            Expanded(child: ProfileFlowText(title, style: _label)),
            const SizedBox(width: 10),
            if (onTap != null)
              const Icon(Icons.chevron_right,
                  size: 15, color: Color(0xFFA6A6A6)),
          ]),
        ),
      ),
    );
  }
}

class _PrivacyNote extends StatelessWidget {
  const _PrivacyNote(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
            color: const Color(0xFFE6F5F1),
            border: Border.all(color: const Color(0xFFD7EBE6)),
            borderRadius: BorderRadius.circular(14)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Padding(
              padding: EdgeInsets.only(top: 2),
              child: Icon(Icons.verified_user_outlined,
                  size: 15, color: _dataIcon)),
          const SizedBox(width: 10),
          Expanded(
              child: ProfileFlowText(text,
                  style: _label.copyWith(color: const Color(0xFF2F534E)))),
        ]),
      );
}

class _LegalLink extends StatelessWidget {
  const _LegalLink({super.key, required this.title, required this.route});

  final String title;
  final String route;

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        minTileHeight: AppSizes.tapTarget,
        leading:
            const Icon(Icons.description_outlined, color: AppColors.inkMuted),
        title: ProfileFlowText(title, style: AppTextStyles.body),
        trailing: const Icon(Icons.chevron_right, color: AppColors.inkMuted),
        onTap: () => Navigator.of(context).pushNamed(route),
      );
}
