import '../domain/entities/interaction_check_result.dart';

/// Khuyến nghị hiển thị và đọc khi máy chủ không gửi `warningMessage`.
const interactionAdviceFallback =
    'Tham khảo ý kiến bác sĩ/dược sĩ để điều chỉnh liều hoặc lựa chọn thuốc thay thế.';

/// Nhãn mức độ dùng chung cho thẻ hiển thị và lời đọc, để chữ và tiếng không lệch nhau.
String interactionSeverityTitle(int severityLevel) => switch (severityLevel) {
      4 => 'Chống chỉ định tuyệt đối',
      3 => 'Nghiêm trọng - Cân nhắc thay thế',
      2 => 'Cần theo dõi chặt chẽ',
      _ => 'Tương tác nhẹ / Thận trọng',
    };

String interactionAdvice(InteractionFinding finding) =>
    finding.warningMessage.isNotEmpty
        ? finding.warningMessage
        : interactionAdviceFallback;

/// Lời đọc cho hộp thoại có tương tác: tóm tắt, từng tương tác từ nặng tới nhẹ,
/// thuốc chưa đủ dữ liệu, rồi lời miễn trừ.
String buildInteractionSpeech(InteractionCheckResult result) {
  final findings = result.interactions;
  final ordered = List.generate(findings.length, (i) => i)
    // Nặng trước; cùng mức giữ thứ tự máy chủ trả về.
    ..sort((a, b) {
      final bySeverity =
          findings[b].severityLevel.compareTo(findings[a].severityLevel);
      return bySeverity != 0 ? bySeverity : a.compareTo(b);
    });

  final parts = <String>[
    'Cảnh báo tương tác thuốc. Phát hiện ${findings.length} tương tác.',
    if (result.hasContraindication) 'Trong đó có chống chỉ định.',
    for (var n = 0; n < ordered.length; n++)
      _findingSentence(n + 1, findings[ordered[n]]),
    if (result.insufficientDataMedications.isNotEmpty)
      'Các thuốc chưa đủ dữ liệu để kiểm tra tương tác: '
          '${_medicationList(result.insufficientDataMedications)}.',
    ..._disclaimer(result),
  ];
  return parts.join(' ');
}

/// Lời đọc cho hộp thoại chưa đủ dữ liệu. Không bao giờ nói "không có tương tác" (QD-37).
String buildInsufficientDataSpeech(InteractionCheckResult result) {
  final parts = <String>[
    'Chưa đủ dữ liệu để kiểm tra tương tác thuốc.',
    'Các thuốc sau chưa có đầy đủ thông tin hoạt chất: '
        '${_medicationList(result.insufficientDataMedications)}.',
    ..._disclaimer(result),
  ];
  return parts.join(' ');
}

String _findingSentence(int number, InteractionFinding finding) {
  final medA = finding.medicationAName ?? finding.ingredientAName;
  final medB = finding.medicationBName ?? finding.ingredientBName;
  return 'Tương tác $number: $medA và $medB. '
      'Mức độ: ${interactionSeverityTitle(finding.severityLevel)}. '
      'Khuyến nghị: ${interactionAdvice(finding)}';
}

String _medicationList(List<InsufficientDataMedication> meds) => meds
    .map((m) => m.reason.isEmpty
        ? m.medicationName
        : '${m.medicationName}, ${m.reason}')
    .join('; ');

List<String> _disclaimer(InteractionCheckResult result) =>
    result.disclaimer.trim().isEmpty
        ? const []
        : ['Lưu ý: ${result.disclaimer}'];
