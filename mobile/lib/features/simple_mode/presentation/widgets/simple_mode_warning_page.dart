import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../app/theme/simple_mode_theme.dart';
import 'simple_mode_scaling.dart';

class SimpleModeWarningPage extends StatelessWidget {
  const SimpleModeWarningPage({
    super.key,
    required this.title,
    required this.summary,
    required this.disclaimer,
    required this.proceedLabel,
    required this.children,
    this.icon = LucideIcons.triangleAlert,
    this.color = SimpleModeColors.caution,
    this.tint = SimpleModeColors.cautionBg,
    this.proceedColor = SimpleModeColors.brand,
    this.summaryContent,
  });

  final String title, summary, disclaimer, proceedLabel;
  final List<Widget> children;
  final IconData icon;
  final Color color, tint, proceedColor;
  final Widget? summaryContent;

  Future<bool?> show(BuildContext context) =>
      Navigator.of(context, rootNavigator: true).push<bool>(
        MaterialPageRoute<bool>(fullscreenDialog: true, builder: (_) => this),
      );

  @override
  Widget build(BuildContext context) {
    final navigator = Navigator.of(context);
    return Scaffold(
      backgroundColor: SimpleModeColors.canvas,
      body: SafeArea(
        child: LayoutBuilder(builder: (context, constraints) {
          return SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            IconButton.filledTonal(
                              tooltip: 'Quay lại',
                              style: IconButton.styleFrom(
                                minimumSize: const Size.square(48),
                                backgroundColor: SimpleModeColors.brandTint,
                                foregroundColor: SimpleModeColors.brand,
                              ),
                              onPressed: () => navigator.pop(false),
                              icon: const Icon(LucideIcons.chevronLeft),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Semantics(
                                header: true,
                                child: Text(title,
                                    style: SimpleModeTextStyles.title),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        summaryContent ??
                            _Notice(
                                icon: icon,
                                message: summary,
                                background: tint,
                                style: SimpleModeTextStyles.bodyStrong
                                    .copyWith(color: color)),
                        for (final child in children)
                          Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: child,
                          ),
                        if (disclaimer.trim().isNotEmpty) ...[
                          const SizedBox(height: 12),
                          _Notice(
                            icon: LucideIcons.shield,
                            message: disclaimer,
                            background: SimpleModeColors.surfaceMuted,
                            style: SimpleModeTextStyles.body
                                .copyWith(color: SimpleModeColors.inkMuted),
                          ),
                        ],
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Divider(height: 1),
                          const SizedBox(height: 12),
                          WarningActions(
                            back: OutlinedButton(
                              key: const Key('simple-warning-back'),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size.fromHeight(52),
                                padding: const EdgeInsets.all(12),
                              ),
                              onPressed: () => navigator.pop(false),
                              child: const Text('Quay lại chỉnh sửa',
                                  style: SimpleModeTextStyles.bodyStrong,
                                  textAlign: TextAlign.center),
                            ),
                            proceed: SimpleModeActionButton(
                              key: const Key('simple-warning-continue'),
                              label: proceedLabel,
                              backgroundColor: proceedColor,
                              onPressed: () => navigator.pop(true),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class WarningActions extends StatelessWidget {
  const WarningActions({super.key, required this.back, required this.proceed});

  final Widget back;
  final Widget proceed;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context).scale(18) / 18;
          if (constraints.maxWidth < 400 * scale) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [back, const SizedBox(height: 8), proceed],
            );
          }
          return Row(children: [
            Expanded(child: back),
            const SizedBox(width: 12),
            Expanded(child: proceed),
          ]);
        },
      );
}

class _Notice extends StatelessWidget {
  const _Notice({
    required this.icon,
    required this.message,
    required this.background,
    required this.style,
  });

  final IconData icon;
  final String message;
  final Color background;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: style.color),
              const SizedBox(width: 12),
              Expanded(child: Text(message, style: style)),
            ],
          ),
        ),
      );
}

class SimpleModeWarningCard extends StatelessWidget {
  const SimpleModeWarningCard({
    super.key,
    required this.title,
    required this.details,
    this.status,
    this.statusColor = SimpleModeColors.caution,
    this.description,
  });

  final String title;
  final String? status, description;
  final Color statusColor;
  final List<(String, String)> details;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: Theme.of(context).dividerColor),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (status case final label?) ...[
                Text(label,
                    style: SimpleModeTextStyles.bodyStrong
                        .copyWith(color: statusColor)),
                const SizedBox(height: 8),
              ],
              Text(title, style: SimpleModeTextStyles.heading),
              if (description case final text? when text.trim().isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(text,
                    style: SimpleModeTextStyles.body
                        .copyWith(color: SimpleModeColors.inkMuted)),
              ],
              for (final (label, value) in details)
                if (value.trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(label, style: SimpleModeTextStyles.bodyStrong),
                  Text(value, style: SimpleModeTextStyles.body),
                ],
            ],
          ),
        ),
      );
}
