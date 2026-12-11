import 'package:drugtime_mobile/features/interaction_check/data/models/interaction_check_mapper.dart';
import 'package:drugtime_mobile/features/interaction_check/data/repositories/in_memory_interaction_check_repository.dart';
import 'package:drugtime_mobile/features/interaction_check/domain/entities/interaction_check_result.dart';
import 'package:drugtime_mobile/features/interaction_check/presentation/interaction_speech_text.dart';
import 'package:drugtime_mobile/features/interaction_check/presentation/widgets/interaction_warning_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'read_aloud_button_test.dart' show FakeSpeechReader;

void main() {
  group('InteractionCheckResult & Mapper', () {
    test('parse JSON to InteractionCheckResult correctly', () {
      final json = {
        'status': 'co_tuong_tac',
        'interactions': [
          {
            'ingredient_a_id': 1,
            'ingredient_a_name': 'Gemfibrozil',
            'ingredient_b_id': 2,
            'ingredient_b_name': 'Cerivastatin',
            'medication_a_id': 10,
            'medication_a_name': 'Lopid',
            'medication_b_id': 20,
            'medication_b_name': 'Lipobay',
            'severity_level': 4,
            'interaction_type': 'chong_chi_dinh',
            'handling_type': 'tranh_phoi_hop',
            'min_interval_hours': null,
            'description': 'Tiêu cơ vân kịch phát',
            'warning_message': '[CHỐNG CHỈ ĐỊNH] Phối hợp nguy hiểm',
            'source': 'Dược thư Quốc gia',
          }
        ],
        'insufficient_data_medications': [
          {
            'medication_id': 30,
            'medication_name': 'Thuốc Nam',
            'reason': 'Chưa map hoạt chất',
          }
        ],
        'disclaimer': nfr03Disclaimer,
      };

      final result = InteractionCheckMapper.fromJson(json);

      expect(result.status, InteractionCheckStatus.found);
      expect(result.hasInteractions, isTrue);
      expect(result.maxSeverity, 4);
      expect(result.hasContraindication, isTrue);
      expect(result.interactions.length, 1);

      final item = result.interactions.first;
      expect(item.ingredientAName, 'Gemfibrozil');
      expect(item.ingredientBName, 'Cerivastatin');
      expect(item.severityLevel, 4);
      expect(item.isContraindicated, isTrue);

      expect(result.insufficientDataMedications.length, 1);
      expect(
          result.insufficientDataMedications.first.medicationName, 'Thuốc Nam');
      expect(result.disclaimer, nfr03Disclaimer);
    });

    test('toRequestBody maps candidate and medication ids and doses', () {
      final body = InteractionCheckMapper.toRequestBody(
        candidateMedicationId: 10,
        candidateDoseAmount: 40.0,
        candidateDoseUnit: 'mg',
        medicationIds: [20, 30],
      );

      expect(body['candidate_medication_id'], 10);
      expect(body['candidate_dose_amount'], 40.0);
      expect(body['candidate_dose_unit'], 'mg');
      expect(body['medication_ids'], [20, 30]);
    });
  });

  group('InMemoryInteractionCheckRepository', () {
    test('returns stubResult or default noneFound', () async {
      final repo = InMemoryInteractionCheckRepository();
      final res = await repo.checkPatientInteractions(
        patientId: 'patient-123',
        candidateMedicationId: 1,
      );

      expect(res.status, InteractionCheckStatus.noneFound);
      expect(res.interactions, isEmpty);
      expect(res.disclaimer, nfr03Disclaimer);
    });
  });

  group('InteractionWarningDialog Widget', () {
    testWidgets(
        'renders Severity 4 with Red Danger header and NFR03 Disclaimer',
        (tester) async {
      const result = InteractionCheckResult(
        status: InteractionCheckStatus.found,
        interactions: [
          InteractionFinding(
            ingredientAId: 1,
            ingredientAName: 'Gemfibrozil',
            ingredientBId: 2,
            ingredientBName: 'Cerivastatin',
            medicationAName: 'Lopid',
            medicationBName: 'Lipobay',
            severityLevel: 4,
            interactionType: 'chong_chi_dinh',
            handlingType: 'tranh_phoi_hop',
            description: 'Tiêu cơ vân kịch phát nguy hiểm tính mạng.',
            warningMessage:
                '[CHỐNG CHỈ ĐỊNH] Phối hợp nguy hiểm giữa Gemfibrozil và Cerivastatin',
            source: 'Dược thư Quốc gia Việt Nam',
          ),
        ],
        disclaimer: nfr03Disclaimer,
      );

      bool? dialogResult;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  dialogResult =
                      await showInteractionWarningDialog(context, result);
                },
                child: const Text('Mở cảnh báo'),
              ),
            ),
          ),
        ),
      );

      // Nhấn mở dialog
      await tester.tap(find.text('Mở cảnh báo'));
      await tester.pumpAndSettle();

      // Kiểm tra tiêu đề cảnh báo mức 4
      expect(find.text('CẢNH BÁO CHỐNG CHỈ ĐỊNH'), findsOneWidget);
      expect(find.text('Lopid  ↔  Lipobay'), findsOneWidget);
      expect(find.text('Mức 4 · Chống chỉ định'), findsOneWidget);
      expect(find.textContaining('Tiêu cơ vân'), findsOneWidget);

      // Kiểm tra disclaimer NFR03 bắt buộc
      expect(find.text(nfr03Disclaimer), findsOneWidget);

      // Nhấn "Quay lại chỉnh sửa"
      await tester.tap(find.text('Quay lại chỉnh sửa'));
      await tester.pumpAndSettle();

      expect(dialogResult, isFalse);
    });

    testWidgets('confirms dialog returns true on proceed', (tester) async {
      const result = InteractionCheckResult(
        status: InteractionCheckStatus.found,
        interactions: [
          InteractionFinding(
            ingredientAId: 10,
            ingredientAName: 'Amlodipin',
            ingredientBId: 20,
            ingredientBName: 'Simvastatin',
            medicationAName: 'Amlor 5mg',
            medicationBName: 'Zocor 20mg',
            severityLevel: 2,
            interactionType: 'phu_thuoc_lieu',
            handlingType: 'can_theo_doi',
            description: 'Tăng nồng độ statin, cần theo dõi đau cơ.',
            warningMessage:
                '[THẬN TRỌNG] Tăng nồng độ statin trong huyết tương.',
            source: 'QĐ BYT',
          ),
        ],
        disclaimer: nfr03Disclaimer,
      );

      bool? dialogResult;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  dialogResult =
                      await showInteractionWarningDialog(context, result);
                },
                child: const Text('Mở cảnh báo'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Mở cảnh báo'));
      await tester.pumpAndSettle();

      expect(find.text('CẦN THẬN TRỌNG PHỐI HỢP'), findsOneWidget);
      expect(find.text('Mức 2 · Cần thận trọng'), findsOneWidget);

      // Nhấn "Đã hiểu & Tiếp tục"
      await tester.tap(find.text('Đã hiểu & Tiếp tục'));
      await tester.pumpAndSettle();

      expect(dialogResult, isTrue);
    });

    testWidgets('renders InsufficientDataDialog and returns user decision',
        (tester) async {
      const result = InteractionCheckResult(
        status: InteractionCheckStatus.insufficientData,
        interactions: [],
        insufficientDataMedications: [
          InsufficientDataMedication(
            medicationId: 99,
            medicationName: 'Trà thảo mộc',
            reason: 'Chưa có hoạt chất đối soát',
          ),
        ],
        disclaimer: nfr03Disclaimer,
      );

      bool? decision;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  decision = await showInsufficientDataDialog(context, result);
                },
                child: const Text('Mở thiếu dữ liệu'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Mở thiếu dữ liệu'));
      await tester.pumpAndSettle();

      expect(find.text('THIẾU DỮ LIỆU ĐỐI SOÁT TƯƠNG TÁC'), findsOneWidget);
      expect(find.text('Trà thảo mộc'), findsOneWidget);
      expect(find.text('Chưa có hoạt chất đối soát'), findsOneWidget);
      expect(find.text(nfr03Disclaimer), findsOneWidget);

      await tester.tap(find.text('Vẫn tiếp tục lưu'));
      await tester.pumpAndSettle();

      expect(decision, isTrue);
    });

    testWidgets(
        'renders InteractionNetworkErrorDialog and returns user decision',
        (tester) async {
      bool? decision;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  decision = await showInteractionNetworkErrorDialog(context);
                },
                child: const Text('Mở lỗi mạng'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Mở lỗi mạng'));
      await tester.pumpAndSettle();

      expect(find.text('KHÔNG THỂ KIỂM TRA TƯƠNG TÁC'), findsOneWidget);
      expect(
          find.textContaining('Không thể kết nối đến máy chủ'), findsOneWidget);

      await tester.tap(find.text('Quay lại'));
      await tester.pumpAndSettle();

      expect(decision, isFalse);
    });

    testWidgets(
        'renders InteractionWarningDialog displaying BOTH interactions and insufficient data',
        (tester) async {
      const mixedResult = InteractionCheckResult(
        status: InteractionCheckStatus.found,
        interactions: [
          InteractionFinding(
            ingredientAId: 1,
            ingredientAName: 'Gemfibrozil',
            ingredientBId: 2,
            ingredientBName: 'Cerivastatin',
            medicationAName: 'Lopid',
            medicationBName: 'Lipobay',
            severityLevel: 4,
            interactionType: 'chong_chi_dinh',
            handlingType: 'tranh_phoi_hop',
            description: 'Tiêu cơ vân kịch phát',
            warningMessage: '[CHỐNG CHỈ ĐỊNH] Phối hợp nguy hiểm',
            source: 'Dược thư Quốc gia',
          ),
        ],
        insufficientDataMedications: [
          InsufficientDataMedication(
            medicationId: 99,
            medicationName: 'Trà Atiso thảo dược',
            reason: 'Chưa có thông tin hoạt chất trong danh mục',
          ),
        ],
        disclaimer: nfr03Disclaimer,
      );

      bool? dialogDecision;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  dialogDecision =
                      await showInteractionWarningDialog(context, mixedResult);
                },
                child: const Text('Mở cảnh báo hỗn hợp'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Mở cảnh báo hỗn hợp'));
      await tester.pumpAndSettle();

      // Kiểm tra có đầy đủ cả 2 phần:
      // 1. Phần tương tác thuốc
      expect(find.text('CẢNH BÁO CHỐNG CHỈ ĐỊNH'), findsOneWidget);
      expect(find.textContaining('Lopid'), findsOneWidget);
      expect(find.textContaining('Lipobay'), findsOneWidget);

      // 2. Phần thuốc thiếu hoạt chất trong cùng đơn
      expect(find.text('Thuốc chưa đủ dữ liệu hoạt chất để đối soát:'),
          findsOneWidget);
      expect(find.textContaining('Trà Atiso thảo dược'), findsOneWidget);
      expect(
          find.textContaining('Chưa có thông tin hoạt chất'), findsOneWidget);

      // 3. Disclaimer pháp lý
      await tester.scrollUntilVisible(
        find.text(nfr03Disclaimer),
        100,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text(nfr03Disclaimer), findsOneWidget);

      // Bấm Xác nhận & Tiếp tục
      await tester.tap(find.text('Xác nhận & Tiếp tục'));
      await tester.pumpAndSettle();

      expect(dialogDecision, isTrue);
    });
  });

  group('Read aloud in interaction dialogs', () {
    InteractionFinding finding(int severity, String medA) => InteractionFinding(
          ingredientAId: 1,
          ingredientAName: 'Gemfibrozil',
          ingredientBName: 'Cerivastatin',
          medicationAName: medA,
          medicationBName: 'Lipobay',
          severityLevel: severity,
          interactionType: 't',
          handlingType: 'h',
          description:
              'Tiêu cơ vân kịch phát, nguy hiểm khi dùng chung lâu ngày.',
          warningMessage: 'Không dùng chung, hỏi bác sĩ để đổi thuốc.',
          source: 'Dược thư Quốc gia Việt Nam',
        );

    final warningResult = InteractionCheckResult(
      status: InteractionCheckStatus.found,
      interactions: [
        finding(4, 'Lopid'),
        finding(3, 'Zocor'),
        finding(2, 'Amlor')
      ],
      insufficientDataMedications: const [
        InsufficientDataMedication(
            medicationId: 9,
            medicationName: 'Trà thảo mộc',
            reason: 'Chưa map'),
      ],
    );

    const insufficientResult = InteractionCheckResult(
      status: InteractionCheckStatus.insufficientData,
      interactions: [],
      insufficientDataMedications: [
        InsufficientDataMedication(
            medicationId: 9,
            medicationName: 'Trà thảo mộc',
            reason: 'Chưa map'),
      ],
    );

    Future<void> openDialog(
      WidgetTester tester,
      Future<bool?> Function(BuildContext) show,
      void Function(bool?) onResult, {
      double textScale = 1.0,
    }) async {
      await tester.pumpWidget(MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async => onResult(await show(context)),
              child: const Text('Mở'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('Mở'));
      await tester.pumpAndSettle();
    }

    testWidgets('warning dialog speaks built text via injected reader',
        (tester) async {
      final reader = FakeSpeechReader();
      await openDialog(
        tester,
        (c) => showInteractionWarningDialog(c, warningResult,
            speechReader: reader),
        (_) {},
      );

      await tester.tap(find.byKey(const Key('read_aloud_button')));
      await tester.pump();

      expect(reader.spoken, [buildInteractionSpeech(warningResult)]);
    });

    testWidgets('insufficient dialog speaks insufficient-data text',
        (tester) async {
      final reader = FakeSpeechReader();
      await openDialog(
        tester,
        (c) => showInsufficientDataDialog(c, insufficientResult,
            speechReader: reader),
        (_) {},
      );

      await tester.tap(find.byKey(const Key('read_aloud_button')));
      await tester.pump();

      expect(reader.spoken, [buildInsufficientDataSpeech(insufficientResult)]);
    });

    for (final (label, close, expected) in [
      (
        'back arrow',
        (WidgetTester t) =>
            t.tap(find.byKey(const Key('interaction_back_button'))),
        false
      ),
      (
        'edit button',
        (WidgetTester t) => t.tap(find.text('Quay lại chỉnh sửa')),
        false
      ),
      (
        'proceed button',
        (WidgetTester t) => t.tap(find.text('Xác nhận & Tiếp tục')),
        true
      ),
    ]) {
      testWidgets('closing by $label stops speech and keeps return value',
          (tester) async {
        final reader = FakeSpeechReader();
        bool? decision;
        await openDialog(
          tester,
          (c) => showInteractionWarningDialog(c, warningResult,
              speechReader: reader),
          (r) => decision = r,
        );
        await tester.tap(find.byKey(const Key('read_aloud_button')));
        await tester.pump();

        await close(tester);
        await tester.pumpAndSettle();

        expect(reader.stopCalls, 1);
        expect(decision, expected);
      });
    }

    testWidgets('closing insufficient dialog stops speech', (tester) async {
      final reader = FakeSpeechReader();
      bool? decision;
      await openDialog(
        tester,
        (c) => showInsufficientDataDialog(c, insufficientResult,
            speechReader: reader),
        (r) => decision = r,
      );
      await tester.tap(find.byKey(const Key('read_aloud_button')));
      await tester.pump();

      await tester.tap(find.text('Quay lại chỉnh sửa'));
      await tester.pumpAndSettle();

      expect(reader.stopCalls, 1);
      expect(decision, isFalse);
    });

    testWidgets('opening and closing without tap never calls speak',
        (tester) async {
      final reader = FakeSpeechReader();
      await openDialog(
        tester,
        (c) => showInteractionWarningDialog(c, warningResult,
            speechReader: reader),
        (_) {},
      );
      await tester.tap(find.text('Quay lại chỉnh sửa'));
      await tester.pumpAndSettle();

      expect(reader.spoken, isEmpty);
      expect(reader.stopCalls, 0);
    });

    Future<void> expandFirstCard(WidgetTester tester) async {
      final header = find
          .descendant(
              of: find.byType(InteractionAccordionCard),
              matching: find.byType(InkWell))
          .first;
      await tester.ensureVisible(header);
      await tester.pumpAndSettle();
      await tester.tap(header);
      await tester.pumpAndSettle();
      expect(find.text('Khuyến nghị'), findsOneWidget);
    }

    List<double?> fontSizesIn(WidgetTester tester, Type dialog) => tester
        .widgetList<RichText>(find.descendant(
          of: find.descendant(
              of: find.byType(dialog), matching: find.byType(Text)),
          matching: find.byType(RichText),
        ))
        .map((r) => r.text.style?.fontSize)
        .toList();

    testWidgets('no text below 14sp in warning dialog, cards expanded',
        (tester) async {
      tester.view.physicalSize = const Size(800, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await openDialog(
        tester,
        (c) => showInteractionWarningDialog(c, warningResult,
            speechReader: FakeSpeechReader()),
        (_) {},
      );
      await expandFirstCard(tester);

      final sizes = fontSizesIn(tester, InteractionWarningDialog);
      expect(sizes, isNotEmpty);
      expect(sizes.where((s) => s == null || s < 14), isEmpty,
          reason: '$sizes');
    });

    testWidgets('no text below 14sp in insufficient dialog', (tester) async {
      await openDialog(
        tester,
        (c) => showInsufficientDataDialog(c, insufficientResult,
            speechReader: FakeSpeechReader()),
        (_) {},
      );

      final sizes = fontSizesIn(tester, InsufficientDataDialog);
      expect(sizes, isNotEmpty);
      expect(sizes.where((s) => s == null || s < 14), isEmpty,
          reason: '$sizes');
    });

    testWidgets('no overflow at 360dp and text scale 1.5 with 3 findings',
        (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await openDialog(
        tester,
        (c) => showInteractionWarningDialog(c, warningResult,
            speechReader: FakeSpeechReader()),
        (_) {},
        textScale: 1.5,
      );
      // Bung thẻ đầu để kiểm cả phần chi tiết.
      await expandFirstCard(tester);

      expect(tester.takeException(), isNull);
      expect(find.text('Xác nhận & Tiếp tục').hitTestable(), findsOneWidget);
    });
  });
}
