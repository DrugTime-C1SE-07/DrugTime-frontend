import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../app/theme/simple_mode_theme.dart';
import '../../../simple_mode/presentation/widgets/simple_mode_warning_page.dart';
import '../../domain/entities/drug_food_interaction.dart';

/// Hiển thị hộp thoại cảnh báo tương tác thuốc & thức ăn/đồ uống (Task 4.06, Figma Frames S06d-1 & S06d-2).
///
/// Trả về `true` nếu người dùng quyết định tiếp tục lưu, hoặc `false`/`null` nếu quay lại chỉnh sửa.
Future<bool?> showFoodWarningDialog(
  BuildContext context,
  DrugFoodInteractionResult result, {
  bool fullScreen = false,
}) {
  if (fullScreen) {
    final highRisk = result.highestSeverityLevel >= 3;
    return SimpleModeWarningPage(
      key: const Key('ocr-food-warning-screen'),
      title: 'Tương tác thức ăn',
      summary: 'Phát hiện ${result.warnings.length} tương tác '
          '${highRisk ? 'nguy cơ cao' : 'với thức ăn'}',
      disclaimer: result.disclaimer,
      proceedLabel: 'Tôi đã hiểu và tiếp tục',
      color: highRisk ? SimpleModeColors.danger : SimpleModeColors.caution,
      tint: highRisk ? SimpleModeColors.dangerBg : SimpleModeColors.cautionBg,
      children: [
        for (final warning in result.warnings)
          SimpleModeWarningCard(
            title: '${warning.medicationName} và ${warning.foodName}',
            status: '${warning.severity.tag} · ${warning.severity.label}',
            statusColor: warning.severityLevel >= 3
                ? SimpleModeColors.danger
                : SimpleModeColors.caution,
            description: warning.activeIngredient.trim().isEmpty
                ? null
                : 'Hoạt chất: ${warning.activeIngredient}',
            details: [
              ('Nhóm thực phẩm', warning.foodCategory),
              ('Nguy cơ', warning.mechanismAndRisk),
              ('Hướng xử lý', warning.recommendation),
              ('Thời điểm dùng', warning.timingAdvice ?? ''),
              ('Nguồn', warning.source),
            ],
          ),
        if (result.insufficientDataMedications.isNotEmpty) ...[
          const Text('Thuốc chưa đủ dữ liệu đối soát thức ăn',
              style: SimpleModeTextStyles.heading),
          ..._foodInsufficientMedicationCards(result),
        ],
      ],
    ).show(context);
  }
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => FoodWarningDialog(result: result),
  );
}

/// Hộp thoại thông báo lỗi khi không thể tra cứu tương tác thuốc - thức ăn.
Future<bool?> showFoodNetworkErrorDialog(BuildContext context) {
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      title: const Row(
        children: [
          Icon(Icons.wifi_off, color: AppColors.caution),
          SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              'Không thể kiểm tra thức ăn',
              style: AppTextStyles.bodyStrong,
            ),
          ),
        ],
      ),
      content: const Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Hệ thống không thể đối soát tương tác thuốc với thức ăn/đồ uống do sự cố kết nối mạng.\n\n'
            'Bạn có muốn tiếp tục lưu đơn thuốc không?',
            style: AppTextStyles.body,
          ),
          SizedBox(height: AppSpacing.md),
          Text(
            nfr03Disclaimer,
            style: TextStyle(
              fontSize: 12,
              fontStyle: FontStyle.italic,
              color: AppColors.inkMuted,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Quay lại',
              style: TextStyle(color: AppColors.inkMuted)),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          style: FilledButton.styleFrom(backgroundColor: AppColors.caution),
          child: const Text('Vẫn tiếp tục lưu'),
        ),
      ],
    ),
  );
}

/// Hộp thoại thông báo khi thuốc chưa đủ dữ liệu hoạt chất để kiểm tra tương tác thức ăn (Q1, QD-37).
Future<bool?> showFoodInsufficientDataDialog(
  BuildContext context,
  DrugFoodInteractionResult result, {
  bool fullScreen = false,
}) {
  if (fullScreen) {
    return SimpleModeWarningPage(
      key: const Key('ocr-food-insufficient-screen'),
      title: 'Thiếu dữ liệu đối soát',
      summary: 'Chưa đủ dữ liệu kiểm tra tương tác thức ăn',
      icon: LucideIcons.circleHelp,
      disclaimer: result.disclaimer,
      proceedLabel: 'Vẫn tiếp tục lưu',
      proceedColor: SimpleModeColors.caution,
      children: [
        const Text(
          'Chưa có đủ thông tin hoạt chất trong danh mục dược thư để đối soát tương tác với thức ăn và đồ uống.',
          style: SimpleModeTextStyles.body,
        ),
        ..._foodInsufficientMedicationCards(result),
      ],
    ).show(context);
  }
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      title: const Row(
        children: [
          Icon(Icons.help_outline, color: AppColors.caution),
          SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              'Chưa đủ dữ liệu kiểm tra thức ăn',
              style: AppTextStyles.bodyStrong,
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Thuốc hiện chưa có đầy đủ thông tin hoạt chất trong danh mục để đối soát tương tác với thức ăn/đồ uống. Không nên hiểu là hoàn toàn an toàn.',
            style: AppTextStyles.body,
          ),
          if (result.insufficientDataMedications.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            for (final med in result.insufficientDataMedications)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text('• $med', style: AppTextStyles.bodyStrong),
              ),
          ],
          const SizedBox(height: AppSpacing.md),
          Text(
            result.disclaimer,
            style: const TextStyle(
              fontSize: 12,
              fontStyle: FontStyle.italic,
              color: AppColors.inkMuted,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          key: const Key('food_insufficient_back_button'),
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Quay lại chỉnh sửa',
              style: TextStyle(color: AppColors.inkMuted)),
        ),
        FilledButton(
          key: const Key('food_insufficient_proceed_button'),
          onPressed: () => Navigator.of(context).pop(true),
          style: FilledButton.styleFrom(backgroundColor: AppColors.caution),
          child: const Text('Vẫn tiếp tục lưu'),
        ),
      ],
    ),
  );
}

Iterable<Widget> _foodInsufficientMedicationCards(
        DrugFoodInteractionResult result) =>
    result.insufficientDataMedications
        .map((name) => SimpleModeWarningCard(title: name, details: const []));

class FoodWarningDialog extends StatelessWidget {
  const FoodWarningDialog({
    super.key,
    required this.result,
  });

  final DrugFoodInteractionResult result;

  @override
  Widget build(BuildContext context) {
    final highestSev = result.highestSeverityLevel;
    final hasContraindication = result.hasContraindication;

    final Color headerBg;
    final Color headerFg;
    final IconData headerIcon;
    final String headerTitle;

    switch (highestSev) {
      case 4:
        headerBg = AppColors.dangerBg;
        headerFg = AppColors.danger;
        headerIcon = Icons.cancel;
        headerTitle = 'CẢNH BÁO CHỐNG CHỈ ĐỊNH THỰC PHẨM';
        break;
      case 3:
        headerBg = const Color(0xFFFFF7ED);
        headerFg = const Color(0xFFEA580C);
        headerIcon = Icons.warning_amber_rounded;
        headerTitle = 'TƯƠNG TÁC THỨC ĂN NGUY CƠ CAO';
        break;
      case 2:
        headerBg = AppColors.cautionBg;
        headerFg = AppColors.caution;
        headerIcon = Icons.error_outline;
        headerTitle = 'THẬN TRỌNG PHÂN CÁCH GIỜ ĂN';
        break;
      default:
        headerBg = AppColors.infoBg;
        headerFg = AppColors.info;
        headerIcon = Icons.info_outline;
        headerTitle = 'LƯU Ý CHẾ ĐỘ ĂN UỐNG';
        break;
    }

    return Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      insetPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.page,
        vertical: AppSpacing.xl,
      ),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. Header cảnh báo phân cấp theo mức độ nguy cơ cao nhất
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.md,
              ),
              color: headerBg,
              child: Row(
                children: [
                  Icon(headerIcon, color: headerFg, size: 28),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text(
                      headerTitle,
                      style: AppTextStyles.bodyStrong.copyWith(
                        color: headerFg,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // 2. Nội dung danh sách cảnh báo Accordion (Figma S06d-1 / S06d-2)
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.page,
                  AppSpacing.md,
                  AppSpacing.page,
                  AppSpacing.sm,
                ),
                children: [
                  Text(
                    'Phát hiện ${result.warnings.length} lưu ý tương tác thức ăn:',
                    style: AppTextStyles.bodyStrong,
                  ),
                  const SizedBox(height: AppSpacing.sm),

                  for (final item in result.warnings) ...[
                    FoodWarningAccordionCard(item: item),
                    const SizedBox(height: AppSpacing.md),
                  ],

                  // Danh sách thuốc chưa đủ dữ liệu hoạt chất (nếu có)
                  if (result.insufficientDataMedications.isNotEmpty) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: AppSpacing.md),
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        color: AppColors.cautionBg,
                        borderRadius: BorderRadius.circular(AppRadius.field),
                        border: Border.all(
                          color: AppColors.caution.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.help_outline,
                                color: AppColors.caution,
                                size: 20,
                              ),
                              const SizedBox(width: AppSpacing.xs),
                              Expanded(
                                child: Text(
                                  'Thuốc chưa đủ dữ liệu hoạt chất để đối soát:',
                                  style: AppTextStyles.bodyStrong.copyWith(
                                    color: AppColors.caution,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          for (final med in result.insufficientDataMedications)
                            Padding(
                              padding: const EdgeInsets.only(left: 24, top: 2),
                              child: Text('• $med', style: AppTextStyles.body),
                            ),
                        ],
                      ),
                    ),
                  ],

                  // 3. Disclaimer NFR03 bắt buộc luôn hiển thị
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEFCE8),
                      borderRadius: BorderRadius.circular(AppRadius.field),
                      border: Border.all(color: const Color(0xFFFEF08A)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.shield_outlined,
                          size: 18,
                          color: Color(0xFFCA8A04),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            result.disclaimer,
                            style: const TextStyle(
                              fontSize: 12,
                              height: 1.4,
                              color: Color(0xFF713F12),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const Divider(height: 1),

            // 4. Thanh nút tác vụ
            Padding(
              padding: const EdgeInsets.all(AppSpacing.page),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const Key('food_warning_back_button'),
                      onPressed: () => Navigator.of(context).pop(false),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadius.field),
                        ),
                        side: const BorderSide(color: AppColors.border),
                      ),
                      child: const Text(
                        'Quay lại chỉnh sửa',
                        style: TextStyle(
                          color: AppColors.ink,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: ElevatedButton(
                      key: const Key('food_warning_proceed_button'),
                      onPressed: () => Navigator.of(context).pop(true),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: hasContraindication
                            ? const Color(0xFFDC2626)
                            : const Color(0xFF01554F),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadius.field),
                        ),
                        elevation: 0,
                      ),
                      child: const Text(
                        'Tôi đã hiểu và tiếp tục',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Thẻ tương tác Accordion (Figma S06d-1 thu gọn / S06d-2 mở rộng).
/// Khóa cố định cột nhãn `width: 92px` để căn thẳng tắp toàn bộ nội dung.
class FoodWarningAccordionCard extends StatefulWidget {
  const FoodWarningAccordionCard({
    super.key,
    required this.item,
    this.initiallyExpanded = false,
  });

  final FoodWarningItem item;
  final bool initiallyExpanded;

  @override
  State<FoodWarningAccordionCard> createState() =>
      _FoodWarningAccordionCardState();
}

class _FoodWarningAccordionCardState extends State<FoodWarningAccordionCard> {
  late bool _isExpanded;

  @override
  void initState() {
    super.initState();
    _isExpanded = widget.initiallyExpanded;
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;

    final Color cardBorder;
    final Color cardBg;
    final Color badgeBg;
    final Color badgeFg;
    final String baseSeverityLabel;

    switch (item.severity) {
      case FoodInteractionSeverity.contraindicated:
        cardBorder = const Color(0xFFDC2626);
        cardBg = const Color(0xFFFEE2E2);
        badgeBg = const Color(0xFF991B1B);
        badgeFg = Colors.white;
        baseSeverityLabel = 'Chống chỉ định';
        break;
      case FoodInteractionSeverity.severe:
        cardBorder = const Color(0xFFF97316);
        cardBg = const Color(0xFFFFEADD);
        badgeBg = const Color(0xFFB74F28);
        badgeFg = Colors.white;
        baseSeverityLabel = 'Nghiêm trọng';
        break;
      case FoodInteractionSeverity.moderate:
        cardBorder = const Color(0xFFFDE68A);
        cardBg = const Color(0xFFFEFCE8);
        badgeBg = const Color(0xFF854D0E);
        badgeFg = Colors.white;
        baseSeverityLabel = 'Thận trọng';
        break;
      case FoodInteractionSeverity.minor:
        cardBorder = const Color(0xFFE2E8F0);
        cardBg = const Color(0xFFF8FAFC);
        badgeBg = const Color(0xFF15803D);
        badgeFg = Colors.white;
        baseSeverityLabel = 'Theo dõi';
        break;
    }

    final hasCategory = item.foodCategory.trim().isNotEmpty;
    final severitySubtitle = hasCategory
        ? '$baseSeverityLabel · ${item.foodCategory}'
        : baseSeverityLabel;

    return Container(
      key: Key('food_warning_card_${item.id}'),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.field),
        border: Border.all(color: cardBorder, width: 1.5),
        boxShadow: const [
          BoxShadow(
            color: Color.fromRGBO(0, 0, 0, 0.04),
            offset: Offset(0, 2),
            blurRadius: 6,
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header bấm để thu gọn / mở rộng (Accordion Header)
          InkWell(
            key: Key('food_warning_toggle_${item.id}'),
            onTap: () {
              setState(() {
                _isExpanded = !_isExpanded;
              });
            },
            child: Container(
              color: cardBg,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                children: [
                  // Icon cảnh báo nhỏ
                  Icon(
                    item.isContraindicated
                        ? Icons.error_outline
                        : Icons.warning_amber_rounded,
                    color: badgeBg,
                    size: 20,
                  ),
                  const SizedBox(width: AppSpacing.sm),

                  // Pill mức độ nguy cơ
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: badgeBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      item.severity.tag,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: badgeFg,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),

                  // Tiêu đề mức độ & Nhóm thực phẩm
                  Expanded(
                    child: Text(
                      severitySubtitle,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: badgeBg,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),

                  // Dấu mũi tên tam giác ngược nhỏ khi thu gọn, mũi tên hướng lên khi mở rộng
                  AnimatedRotation(
                    turns: _isExpanded ? .5 : 0,
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 180),
                    curve: Curves.easeOut,
                    child: const Icon(
                      Icons.keyboard_arrow_down,
                      color: AppColors.inkMuted,
                      size: 22,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Tóm tắt cặp tương tác (Luôn hiển thị ở cả trạng thái thu gọn lẫn mở rộng)
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            // Khối chi tiết bung/thu: khung đổi chiều cao mượt, chữ không chuyển động.
            child: AnimatedSize(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              alignment: Alignment.topCenter,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.sm,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFE4E4E1)),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.restaurant_menu,
                          size: 18,
                          color: Color(0xFF01554F),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text.rich(
                            TextSpan(
                              style: const TextStyle(
                                fontSize: 13,
                                color: Color(0xFF211D1D),
                                fontWeight: FontWeight.w600,
                              ),
                              children: [
                                TextSpan(text: item.medicationName),
                                const TextSpan(
                                  text: '  ⇄  ',
                                  style: TextStyle(
                                    color: AppColors.inkMuted,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                TextSpan(
                                  text: item.foodName,
                                  style: TextStyle(color: badgeBg),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Khi mở rộng: Bung chi tiết (Căn thẳng tắp cột nhãn 92px)
                  if (_isExpanded) ...[
                    const SizedBox(height: AppSpacing.md),
                    const Divider(height: 1, color: Color(0xFFF0F0EE)),
                    const SizedBox(height: AppSpacing.md),

                    // Dòng 1: Nguy cơ (Nhãn cố định 92px)
                    if (item.mechanismAndRisk.trim().isNotEmpty) ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(
                            width: 92,
                            child: Text(
                              '• Nguy cơ:',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF991B1B),
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              item.mechanismAndRisk,
                              style: const TextStyle(
                                fontSize: 13,
                                height: 1.45,
                                color: Color(0xFF374151),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],

                    // Dòng 2: Khuyến nghị (Nhãn cố định 92px, ẩn khi dữ liệu DB rỗng)
                    if (item.recommendation.trim().isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(
                            width: 92,
                            child: Text(
                              '• Khuyến nghị:',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF01554F),
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              item.recommendation,
                              style: const TextStyle(
                                fontSize: 13,
                                height: 1.45,
                                color: Color(0xFF374151),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],

                    // Khuyến nghị về thời gian uống (nếu có)
                    if (item.timingAdvice != null &&
                        item.timingAdvice!.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFFBEB),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.schedule,
                              size: 16,
                              color: Color(0xFFD97706),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Phân cách: ${item.timingAdvice!}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFFB45309),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: AppSpacing.sm),

                    // Nguồn tham khảo
                    Text(
                      'Nguồn tham khảo: ${item.source}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontStyle: FontStyle.italic,
                        color: Color(0xFF9CA3AF),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
