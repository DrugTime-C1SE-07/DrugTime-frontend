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

/// Số tương tác/thuốc đọc tối đa; phần còn lại đọc "xem trên màn hình" cho ngắn.
const _maxSpokenItems = 3;

const _spokenAdvice =
    'Không tự ý dùng chung. Hỏi bác sĩ hoặc dược sĩ trước khi dùng.';

/// Lời đọc ngắn cho người lớn tuổi: cảnh báo mạnh, tối đa [_maxSpokenItems]
/// tương tác nặng nhất, một câu khuyến nghị. Chi tiết và lời miễn trừ chỉ hiện trên màn hình.
String buildInteractionSpeech(InteractionCheckResult result) {
  final findings = result.interactions;
  final ordered = List.generate(findings.length, (i) => i)
    // Nặng trước; cùng mức giữ thứ tự máy chủ trả về.
    ..sort((a, b) {
      final bySeverity =
          findings[b].severityLevel.compareTo(findings[a].severityLevel);
      return bySeverity != 0 ? bySeverity : a.compareTo(b);
    });
  final extra = findings.length - _maxSpokenItems;

  final parts = <String>[
    result.hasContraindication
        ? 'Cảnh báo nguy hiểm! Phát hiện ${findings.length} tương tác, '
            'có chống chỉ định.'
        : 'Chú ý! Phát hiện ${findings.length} tương tác thuốc.',
    for (final i in ordered.take(_maxSpokenItems))
      _findingSentence(findings[i]),
    if (extra > 0) 'Còn $extra tương tác khác, xem trên màn hình.',
    if (result.insufficientDataMedications.isNotEmpty)
      'Có thuốc chưa đủ dữ liệu để kiểm tra, xem trên màn hình.',
    _spokenAdvice,
  ];
  return parts.join(' ');
}

/// Lời đọc cho hộp thoại chưa đủ dữ liệu. Không bao giờ nói "không có tương tác" (QD-37).
String buildInsufficientDataSpeech(InteractionCheckResult result) {
  final names =
      result.insufficientDataMedications.map((m) => m.medicationName).toList();
  final shown = names.take(_maxSpokenItems).join(', ');
  final extra = names.length - _maxSpokenItems;
  return 'Chú ý! Chưa đủ dữ liệu để kiểm tra tương tác thuốc. '
      'Thuốc: $shown${extra > 0 ? ' và $extra thuốc khác' : ''}. '
      'Chưa kiểm tra được không có nghĩa là an toàn. '
      'Hỏi bác sĩ hoặc dược sĩ.';
}

String _findingSentence(InteractionFinding finding) {
  final medA = finding.medicationAName ?? finding.ingredientAName;
  final medB = finding.medicationBName ?? finding.ingredientBName;
  return '$medA với $medB: ${interactionSeverityTitle(finding.severityLevel)}.';
}
