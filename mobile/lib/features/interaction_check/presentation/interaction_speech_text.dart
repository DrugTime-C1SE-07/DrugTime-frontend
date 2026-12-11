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

/// Số tương tác nặng nhất được đọc đủ nguy cơ và khuyến nghị.
const _maxDetailedItems = 2;

/// Độ dài tối đa của một ý (nguy cơ, khuyến nghị) khi đọc.
const _maxSentenceChars = 80;

const _spokenAdvice =
    'Không tự ý dùng chung. Hỏi bác sĩ hoặc dược sĩ trước khi dùng.';

/// Lời đọc cho người lớn tuổi: cảnh báo mạnh, tối đa [_maxSpokenItems] tương tác
/// nặng nhất (hai tương tác đầu đọc đủ thuốc, mức độ, nguy cơ, khuyến nghị), một
/// câu khuyến nghị cố định. Mỗi ý là một câu ngắn để engine ngắt nghỉ; lời miễn
/// trừ chỉ hiện trên màn hình.
String buildInteractionSpeech(InteractionCheckResult result) {
  final findings = result.interactions;
  final ordered = List.generate(findings.length, (i) => i)
    // Nặng trước; cùng mức giữ thứ tự máy chủ trả về.
    ..sort((a, b) {
      final bySeverity =
          findings[b].severityLevel.compareTo(findings[a].severityLevel);
      return bySeverity != 0 ? bySeverity : a.compareTo(b);
    });
  final shown = ordered.take(_maxSpokenItems).toList();
  final extra = findings.length - _maxSpokenItems;

  final parts = <String>[
    result.hasContraindication
        ? 'Cảnh báo nguy hiểm. Phát hiện ${findings.length} tương tác thuốc. '
            'Có chống chỉ định.'
        : 'Chú ý. Phát hiện ${findings.length} tương tác thuốc.',
    for (var n = 0; n < shown.length; n++)
      _findingSentence(n + 1, findings[shown[n]],
          detailed: n < _maxDetailedItems),
    if (extra > 0) 'Còn $extra tương tác khác, xem trên màn hình.',
    if (result.insufficientDataMedications.isNotEmpty)
      'Có thuốc chưa đủ dữ liệu để kiểm tra, xem trên màn hình.',
    if (result.hasContraindication)
      'Tuyệt đối không dùng chung khi chưa hỏi bác sĩ.',
    _spokenAdvice,
  ];
  return parts.join(' ');
}

/// Lời đọc cho hộp thoại chưa đủ dữ liệu. Không bao giờ nói "không có tương tác" (QD-37).
String buildInsufficientDataSpeech(InteractionCheckResult result) {
  final names =
      result.insufficientDataMedications.map((m) => m.medicationName).toList();
  final extra = names.length - _maxSpokenItems;
  return 'Chú ý. Chưa đủ dữ liệu để kiểm tra tương tác thuốc. '
      'Các thuốc. ${names.take(_maxSpokenItems).join('. ')}.'
      '${extra > 0 ? ' Còn $extra thuốc khác.' : ''} '
      'Chưa kiểm tra được không có nghĩa là an toàn. '
      'Hỏi bác sĩ hoặc dược sĩ.';
}

String _findingSentence(int number, InteractionFinding finding,
    {required bool detailed}) {
  final medA = finding.medicationAName ?? finding.ingredientAName;
  final medB = finding.medicationBName ?? finding.ingredientBName;
  final level = interactionSeverityTitle(finding.severityLevel);
  final risk = _firstSentence(finding.description);
  return [
    'Tương tác số $number.',
    'Thuốc thứ nhất. $medA.',
    'Thuốc thứ hai. $medB.',
    'Mức độ. $level.',
    if (detailed && risk.isNotEmpty) 'Nguy cơ. $risk.',
    if (detailed) 'Khuyến nghị. ${_firstSentence(interactionAdvice(finding))}.',
  ].join(' ');
}

/// Câu đầu của [text], cắt tại ranh giới từ nếu quá [_maxSentenceChars]; bỏ dấu chấm cuối.
String _firstSentence(String text) {
  var s = text.trim();
  final stop = RegExp(r'[.!?](\s|$)').firstMatch(s);
  if (stop != null) s = s.substring(0, stop.start);
  if (s.length > _maxSentenceChars) {
    s = s.substring(0, _maxSentenceChars);
    final space = s.lastIndexOf(' ');
    if (space > 0) s = s.substring(0, space);
  }
  return s.trim();
}
