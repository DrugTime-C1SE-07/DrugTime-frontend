import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../domain/entities/medication.dart';

/// Cảnh báo thuốc đang dùng đã bị gỡ khỏi danh mục quốc gia (QD-36). Không tự ngừng thuốc:
/// chỉ nhắc người bệnh hỏi bác sĩ hoặc dược sĩ. Ẩn với thuốc đã ngừng hoặc còn trong danh mục.
class CatalogRemovalBanner extends StatelessWidget {
  const CatalogRemovalBanner(
      {super.key, required this.medication, this.compact = false});

  final Medication medication;

  /// Bản gọn cho thẻ trong danh sách: chỉ một dòng lý do.
  final bool compact;

  static const advice = 'Hãy hỏi bác sĩ hoặc dược sĩ trước khi dùng tiếp.';

  static bool visibleFor(Medication m) =>
      m.isActive && m.catalogStatus.isRemoved;

  /// Lý do theo trạng thái; giá trị lạ dùng câu chung "không còn trong danh mục".
  static String reasonFor(CatalogStatus status) =>
      status == CatalogStatus.withdrawnRegistration
          ? 'Thuốc này đã bị rút số đăng ký'
          : 'Thuốc này không còn trong danh mục thuốc';

  @override
  Widget build(BuildContext context) {
    if (!visibleFor(medication)) return const SizedBox.shrink();
    final reason = reasonFor(medication.catalogStatus);
    return Semantics(
      key: const Key('catalog-removal-banner'),
      container: true,
      label: '$reason. $advice',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.cautionBg,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Padding(
          padding: EdgeInsets.all(compact ? AppSpacing.xs : AppSpacing.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.warning_amber_rounded,
                  size: compact ? 16 : 20, color: AppColors.cautionText),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(reason,
                        style: (compact
                                ? AppTextStyles.caption
                                : AppTextStyles.bodyStrong)
                            .copyWith(color: AppColors.cautionText)),
                    if (!compact) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(advice,
                          style: AppTextStyles.caption
                              .copyWith(color: AppColors.cautionText)),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
