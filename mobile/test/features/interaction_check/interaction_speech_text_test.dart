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
  String description = 'Tăng nguy cơ tổn thương cơ',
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
      description: description,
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
    test('contraindication opens with strong alert and closes with a stop', () {
      final text = buildInteractionSpeech(
          found([_finding(severity: 2), _finding(severity: 4)]));

      expect(text, startsWith('Cảnh báo nguy hiểm.'));
      expect(text, contains('2 tương tác'));
      expect(text, contains('chống chỉ định'));
      expect(text, contains('Tuyệt đối không dùng chung khi chưa hỏi bác sĩ'));
    });

    test('below severity 4 opens with attention, no contraindication', () {
      final text = buildInteractionSpeech(found([_finding(severity: 3)]));

      expect(text, startsWith('Chú ý.'));
      expect(text, isNot(contains('chống chỉ định')));
      expect(text, isNot(contains('Tuyệt đối')));
    });

    test('top 2 findings read name, level, risk and advice separately', () {
      final text = buildInteractionSpeech(found([
        _finding(
            severity: 4,
            description: 'Tăng nguy cơ tiêu cơ vân. Có thể gây suy thận.',
            warning: 'Không dùng chung. Đổi thuốc khác.'),
      ]));

      expect(text, contains('Tương tác số 1.'));
      expect(text, contains('Thuốc thứ nhất. Lopid.'));
      expect(text, contains('Thuốc thứ hai. Lipobay.'));
      expect(text, contains('Mức độ. ${interactionSeverityTitle(4)}.'));
      expect(text, contains('Nguy cơ. Tăng nguy cơ tiêu cơ vân.'));
      expect(text, contains('Khuyến nghị. Không dùng chung.'));
      // Chỉ lấy câu đầu của mỗi ý.
      expect(text, isNot(contains('suy thận')));
      expect(text, isNot(contains('Đổi thuốc khác')));
    });

    test('long risk and advice are cut at a word boundary', () {
      final long = 'từ ' * 80;
      final text = buildInteractionSpeech(found([
        _finding(severity: 2, description: long, warning: long),
      ]));

      expect(text.length, lessThan(500), reason: text);
      // Mỗi ý bị cắt ở 80 ký tự, tức tối đa 27 chữ "từ".
      expect(text, isNot(contains('từ ' * 28)));
    });

    test('empty description skips the risk sentence; empty advice falls back',
        () {
      final text = buildInteractionSpeech(
          found([_finding(severity: 2, description: '', warning: '')]));

      expect(text, isNot(contains('Nguy cơ.')));
      expect(text, contains('Khuyến nghị. Tham khảo ý kiến bác sĩ'));
    });

    test('reads at most 3 findings, heaviest first, 3rd only brief', () {
      final text = buildInteractionSpeech(found([
        _finding(severity: 2, medA: 'B1', description: 'Rủi ro B1'),
        _finding(severity: 4, medA: 'A1', description: 'Rủi ro A1'),
        _finding(severity: 2, medA: 'B2', description: 'Rủi ro B2'),
        _finding(severity: 1, medA: 'C1', description: 'Rủi ro C1'),
        _finding(severity: 1, medA: 'C2'),
      ]));

      final a1 = text.indexOf('A1.');
      final b1 = text.indexOf('B1.');
      final b2 = text.indexOf('B2');
      expect([a1, b1, b2].every((i) => i >= 0), isTrue, reason: text);
      expect(a1 < b1 && b1 < b2, isTrue);
      expect(text, contains('Rủi ro A1'));
      expect(text, contains('Rủi ro B1'));
      expect(text, isNot(contains('Rủi ro B2')));
      expect(text, isNot(contains('C1')));
      expect(text, contains('Còn 2 tương tác khác, xem trên màn hình.'));
    });

    test('no "more" sentence when 3 or fewer', () {
      final text = buildInteractionSpeech(found([_finding(severity: 2)]));

      expect(text, isNot(contains('Còn')));
    });

    test('ends with the fixed short advice, no disclaimer', () {
      final text = buildInteractionSpeech(found([_finding(severity: 2)]));

      expect(
          text,
          endsWith('Không tự ý dùng chung. '
              'Hỏi bác sĩ hoặc dược sĩ trước khi dùng.'));
      expect(text, isNot(contains('Lưu ý')));
      expect(text, isNot(contains('Nguồn không được đọc')));
    });

    test('falls back to ingredient name when medication name is null', () {
      final text = buildInteractionSpeech(
          found([_finding(severity: 1, medA: null, medB: null)]));

      expect(text, contains('Thuốc thứ nhất. Gemfibrozil.'));
      expect(text, contains('Thuốc thứ hai. Cerivastatin.'));
    });

    test('5 findings stay under 900 characters', () {
      final text = buildInteractionSpeech(found([
        for (var i = 0; i < 5; i++)
          _finding(
              severity: 4 - (i % 3),
              description: 'Tăng nguy cơ tổn thương cơ rất nặng ' * 4,
              warning: 'Không dùng chung, hỏi bác sĩ ngay ' * 4),
      ]));

      expect(text.length, lessThan(900), reason: '${text.length}: $text');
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

      expect(text, startsWith('Chú ý. Chưa đủ dữ liệu'));
      expect(text, contains('Thuốc Nam. Cao Ích Mẫu.'));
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

      expect(text, contains('T1. T2. T3.'));
      expect(text, contains('Còn 2 thuốc khác.'));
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
