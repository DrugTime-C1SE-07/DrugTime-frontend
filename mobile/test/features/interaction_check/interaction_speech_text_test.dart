import 'package:drugtime_mobile/features/interaction_check/domain/entities/interaction_check_result.dart';
import 'package:drugtime_mobile/features/interaction_check/presentation/interaction_speech_text.dart';
import 'package:flutter_test/flutter_test.dart';

InteractionFinding _finding({
  required int severity,
  String? medA = 'Lopid',
  String? medB = 'Lipobay',
  String ingA = 'Gemfibrozil',
  String ingB = 'Cerivastatin',
  String warning = 'Tránh dùng chung',
}) =>
    InteractionFinding(
      ingredientAId: 1,
      ingredientAName: ingA,
      ingredientBName: ingB,
      medicationAName: medA,
      medicationBName: medB,
      severityLevel: severity,
      interactionType: 't',
      handlingType: 'h',
      description: 'Mô tả dài không được đọc',
      warningMessage: warning,
      source: 'Nguồn không được đọc',
    );

void main() {
  group('buildInteractionSpeech', () {
    test('summary counts interactions and announces contraindication', () {
      final text = buildInteractionSpeech(InteractionCheckResult(
        status: InteractionCheckStatus.found,
        interactions: [_finding(severity: 2), _finding(severity: 4)],
      ));

      expect(
          text, startsWith('Cảnh báo tương tác thuốc. Phát hiện 2 tương tác.'));
      expect(text, contains('Trong đó có chống chỉ định.'));
      expect(text, isNot(contains('Mô tả dài không được đọc')));
      expect(text, isNot(contains('Nguồn không được đọc')));
    });

    test('does not announce contraindication when max severity below 4', () {
      final text = buildInteractionSpeech(InteractionCheckResult(
        status: InteractionCheckStatus.found,
        interactions: [_finding(severity: 3)],
      ));

      expect(text, isNot(contains('chống chỉ định')));
      expect(text, isNot(contains('Chống chỉ định')));
    });

    test('orders findings by severity descending, ties keep server order', () {
      final text = buildInteractionSpeech(InteractionCheckResult(
        status: InteractionCheckStatus.found,
        interactions: [
          _finding(severity: 2, medA: 'B1'),
          _finding(severity: 4, medA: 'A1'),
          _finding(severity: 2, medA: 'B2'),
        ],
      ));

      final a1 = text.indexOf('Tương tác 1: A1');
      final b1 = text.indexOf('Tương tác 2: B1');
      final b2 = text.indexOf('Tương tác 3: B2');
      expect([a1, b1, b2].every((i) => i >= 0), isTrue, reason: text);
      expect(a1 < b1 && b1 < b2, isTrue);
    });

    test('each finding reads names, severity title and warning message', () {
      final text = buildInteractionSpeech(InteractionCheckResult(
        status: InteractionCheckStatus.found,
        interactions: [_finding(severity: 4, warning: 'Phối hợp nguy hiểm')],
      ));

      expect(
        text,
        contains('Tương tác 1: Lopid và Lipobay. '
            'Mức độ: ${interactionSeverityTitle(4)}. '
            'Khuyến nghị: Phối hợp nguy hiểm'),
      );
    });

    test('falls back to ingredient name when medication name is null', () {
      final text = buildInteractionSpeech(InteractionCheckResult(
        status: InteractionCheckStatus.found,
        interactions: [_finding(severity: 1, medA: null, medB: null)],
      ));

      expect(text, contains('Gemfibrozil và Cerivastatin'));
    });

    test('uses fallback advice when warning message is empty', () {
      final text = buildInteractionSpeech(InteractionCheckResult(
        status: InteractionCheckStatus.found,
        interactions: [_finding(severity: 1, warning: '')],
      ));

      expect(text, contains('Khuyến nghị: $interactionAdviceFallback'));
    });

    test('lists insufficient data medications and reads disclaimer last', () {
      final text = buildInteractionSpeech(InteractionCheckResult(
        status: InteractionCheckStatus.found,
        interactions: [_finding(severity: 2)],
        insufficientDataMedications: const [
          InsufficientDataMedication(
              medicationId: 1, medicationName: 'Thuốc Nam', reason: 'Chưa map'),
        ],
      ));

      expect(
          text,
          contains(
              'chưa đủ dữ liệu để kiểm tra tương tác: Thuốc Nam, Chưa map.'));
      expect(text, endsWith('Lưu ý: $nfr03Disclaimer'));
    });

    test('skips empty disclaimer', () {
      final text = buildInteractionSpeech(InteractionCheckResult(
        status: InteractionCheckStatus.found,
        interactions: [_finding(severity: 2)],
        disclaimer: '  ',
      ));

      expect(text, isNot(contains('Lưu ý')));
    });
  });

  group('buildInsufficientDataSpeech', () {
    test('lists every medication and never claims no interaction', () {
      final text = buildInsufficientDataSpeech(const InteractionCheckResult(
        status: InteractionCheckStatus.insufficientData,
        interactions: [],
        insufficientDataMedications: [
          InsufficientDataMedication(
              medicationId: 1, medicationName: 'Thuốc Nam', reason: 'Chưa map'),
          InsufficientDataMedication(
              medicationId: 2, medicationName: 'Cao Ích Mẫu', reason: ''),
        ],
      ));

      expect(text, startsWith('Chưa đủ dữ liệu để kiểm tra tương tác thuốc.'));
      expect(text, contains('Thuốc Nam, Chưa map; Cao Ích Mẫu.'));
      expect(text.toLowerCase(), isNot(contains('không có tương tác')));
      expect(text.toLowerCase(), isNot(contains('chưa thấy')));
      expect(text, endsWith('Lưu ý: $nfr03Disclaimer'));
    });
  });

  group('interactionSeverityTitle', () {
    test('maps every level, unknown falls to mildest', () {
      expect(interactionSeverityTitle(4), 'Chống chỉ định tuyệt đối');
      expect(interactionSeverityTitle(3), 'Nghiêm trọng - Cân nhắc thay thế');
      expect(interactionSeverityTitle(2), 'Cần theo dõi chặt chẽ');
      expect(interactionSeverityTitle(1), 'Tương tác nhẹ / Thận trọng');
      expect(interactionSeverityTitle(0), 'Tương tác nhẹ / Thận trọng');
    });
  });
}
