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
  InteractionCheckResult found(List<InteractionFinding> f,
          {List<InsufficientDataMedication> insufficient = const []}) =>
      InteractionCheckResult(
        status: InteractionCheckStatus.found,
        interactions: f,
        insufficientDataMedications: insufficient,
      );

  group('buildInteractionSpeech', () {
    test('contraindication opens with strong alert', () {
      final text = buildInteractionSpeech(
          found([_finding(severity: 2), _finding(severity: 4)]));

      expect(text, startsWith('Cảnh báo nguy hiểm!'));
      expect(text, contains('2 tương tác'));
      expect(text, contains('chống chỉ định'));
    });

    test('below severity 4 opens with attention, no contraindication', () {
      final text = buildInteractionSpeech(found([_finding(severity: 3)]));

      expect(text, startsWith('Chú ý!'));
      expect(text, isNot(contains('chống chỉ định')));
      expect(text, isNot(contains('Chống chỉ định')));
    });

    test('reads at most 3 heaviest findings, ties keep server order', () {
      final text = buildInteractionSpeech(found([
        _finding(severity: 2, medA: 'B1'),
        _finding(severity: 4, medA: 'A1'),
        _finding(severity: 2, medA: 'B2'),
        _finding(severity: 1, medA: 'C1'),
        _finding(severity: 1, medA: 'C2'),
      ]));

      final a1 = text.indexOf('A1 với');
      final b1 = text.indexOf('B1 với');
      final b2 = text.indexOf('B2 với');
      expect([a1, b1, b2].every((i) => i >= 0), isTrue, reason: text);
      expect(a1 < b1 && b1 < b2, isTrue);
      expect(text, isNot(contains('C1')));
      expect(text, contains('Còn 2 tương tác khác, xem trên màn hình.'));
    });

    test('no "more" sentence when 3 or fewer', () {
      final text = buildInteractionSpeech(found([_finding(severity: 2)]));

      expect(text, isNot(contains('Còn')));
    });

    test('reads names and severity title, not the long texts', () {
      final text = buildInteractionSpeech(
          found([_finding(severity: 4, warning: 'Phối hợp nguy hiểm')]));

      expect(
          text, contains('Lopid với Lipobay: ${interactionSeverityTitle(4)}.'));
      expect(text, isNot(contains('Phối hợp nguy hiểm')));
      expect(text, isNot(contains('Mô tả dài không được đọc')));
      expect(text, isNot(contains('Nguồn không được đọc')));
    });

    test('ends with the fixed short advice, no disclaimer', () {
      final text = buildInteractionSpeech(found([_finding(severity: 2)]));

      expect(
          text,
          endsWith('Không tự ý dùng chung. '
              'Hỏi bác sĩ hoặc dược sĩ trước khi dùng.'));
      expect(text, isNot(contains('Lưu ý')));
    });

    test('falls back to ingredient name when medication name is null', () {
      final text = buildInteractionSpeech(
          found([_finding(severity: 1, medA: null, medB: null)]));

      expect(text, contains('Gemfibrozil với Cerivastatin'));
    });

    test('stays short for a 5-finding sample', () {
      final text = buildInteractionSpeech(found([
        for (var i = 0; i < 5; i++) _finding(severity: 4 - (i % 3)),
      ]));

      expect(text.length, lessThan(400), reason: text);
    });

    test('mentions insufficient data briefly', () {
      final text = buildInteractionSpeech(found([
        _finding(severity: 2)
      ], insufficient: const [
        InsufficientDataMedication(
            medicationId: 1, medicationName: 'Thuốc Nam', reason: 'Chưa map'),
      ]));

      expect(text, contains('chưa đủ dữ liệu'));
      expect(text, isNot(contains('Chưa map')));
    });
  });

  group('buildInsufficientDataSpeech', () {
    const meds = [
      InsufficientDataMedication(
          medicationId: 1, medicationName: 'Thuốc Nam', reason: 'Chưa map'),
      InsufficientDataMedication(
          medicationId: 2, medicationName: 'Cao Ích Mẫu', reason: ''),
    ];

    test('short, names only, never claims no interaction', () {
      final text = buildInsufficientDataSpeech(const InteractionCheckResult(
        status: InteractionCheckStatus.insufficientData,
        interactions: [],
        insufficientDataMedications: meds,
      ));

      expect(text, startsWith('Chú ý! Chưa đủ dữ liệu'));
      expect(text, contains('Thuốc Nam, Cao Ích Mẫu'));
      expect(text, isNot(contains('Chưa map')));
      expect(text, contains('không có nghĩa là an toàn'));
      expect(text.toLowerCase(), isNot(contains('không có tương tác')));
      expect(text.toLowerCase(), isNot(contains('chưa thấy')));
      expect(text, isNot(contains('Lưu ý')));
    });

    test('caps names at 3 with remainder count', () {
      final text = buildInsufficientDataSpeech(InteractionCheckResult(
        status: InteractionCheckStatus.insufficientData,
        interactions: const [],
        insufficientDataMedications: [
          for (var i = 1; i <= 5; i++)
            InsufficientDataMedication(
                medicationId: i, medicationName: 'T$i', reason: ''),
        ],
      ));

      expect(text, contains('T1, T2, T3 và 2 thuốc khác'));
      expect(text, isNot(contains('T4')));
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
