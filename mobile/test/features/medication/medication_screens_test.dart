import 'package:drugtime_mobile/app/app.dart';
import 'package:drugtime_mobile/app/app_shell.dart';
import 'package:drugtime_mobile/features/auth/data/repositories/in_memory_auth_repository.dart';
import 'package:drugtime_mobile/features/auth/domain/entities/auth_session.dart';
import 'package:drugtime_mobile/features/auth/presentation/state/auth_controller.dart';
import 'package:drugtime_mobile/features/interaction_check/presentation/screens/interaction_history_screen.dart';
import 'package:drugtime_mobile/features/medication/data/repositories/in_memory_medication_repository.dart';
import 'package:drugtime_mobile/features/medication/domain/entities/medication.dart';
import 'package:drugtime_mobile/features/medication/domain/entities/medication_failure.dart';
import 'package:drugtime_mobile/features/medication/presentation/screens/add_medication_screen.dart';
import 'package:drugtime_mobile/features/medication/presentation/widgets/drug_catalog_sheet.dart';
import 'package:drugtime_mobile/features/medication/presentation/widgets/drug_info_sheet.dart';
import 'package:drugtime_mobile/features/medication/presentation/widgets/medication_confirm_view.dart';
import 'package:drugtime_mobile/features/medication/presentation/widgets/medication_form_fields.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Repository mẫu ghi lại lời gọi và cho phép giả lỗi cho lần gọi kế tiếp của từng thao tác.
class RecordingRepository extends InMemoryMedicationRepository {
  RecordingRepository({super.seed});

  final addCalls = <(Medication, String)>[];
  final updateCalls = <(Medication, Medication)>[];
  final stopCalls = <(String, bool)>[];
  final deleteCalls = <String>[];

  /// Lỗi ném ở lần gọi kế tiếp (rồi tự xoá).
  MedicationFailure? failNextAdd;
  MedicationFailure? failNextDelete;
  MedicationFailure? failNextFetch;

  @override
  Future<List<Medication>> fetchAll() {
    final failure = failNextFetch;
    failNextFetch = null;
    if (failure != null) throw failure;
    return super.fetchAll();
  }

  @override
  Future<Medication> add(Medication draft, {required String clientUuid}) {
    addCalls.add((draft, clientUuid));
    final failure = failNextAdd;
    failNextAdd = null;
    if (failure != null) throw failure;
    return super.add(draft, clientUuid: clientUuid);
  }

  @override
  Future<Medication> update(Medication before, Medication after) {
    updateCalls.add((before, after));
    return super.update(before, after);
  }

  @override
  Future<Medication> setStopped(String id, bool stopped) {
    stopCalls.add((id, stopped));
    return super.setStopped(id, stopped);
  }

  @override
  Future<void> delete(String id) {
    deleteCalls.add(id);
    final failure = failNextDelete;
    failNextDelete = null;
    if (failure != null) throw failure;
    return super.delete(id);
  }
}

class CatalogRecordingRepository extends RecordingRepository {
  final items = const [
    DrugCatalogItem(
        id: '100',
        name: 'Cùng tên',
        activeIngredient: 'Hoạt chất',
        strength: '5 mg',
        dosageForm: 'Viên nén'),
    DrugCatalogItem(
        id: '200',
        name: 'Cùng tên',
        activeIngredient: '',
        strength: '',
        dosageForm: ''),
  ];

  @override
  Future<List<DrugCatalogItem>> searchCatalog(String query) async => items;
}

Future<void> pickDrug(WidgetTester tester, String query, String name) async {
  await tester.tap(find.text('Tìm tên thuốc, hoạt chất…'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField).last, query);
  await tester.pumpAndSettle();
  await tester.tap(find.text(name));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Xác nhận thuốc'));
  await tester.pumpAndSettle();
}

/// Người dùng đã đăng nhập và có hồ sơ: app mở thẳng Trang chủ như trước khi có màn đăng nhập.
AuthController signedInAuth() => AuthController(
      InMemoryAuthRepository(
        simulatedDelay: Duration.zero,
        initialSession: AuthSession(
          userId: 'test-user',
          accessToken: 'test-token',
          expiresAt: DateTime.now().add(const Duration(days: 10)),
          profileComplete: true,
        ),
      ),
    );

Future<void> pumpApp(
  WidgetTester tester, {
  double textScale = 1,
  Size size = const Size(375, 812),
  InMemoryMedicationRepository? repository,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

  await tester.pumpWidget(
    DrugTimeApp(
      initialTab: AppTab.medications,
      authController: signedInAuth(),
      medicationRepository: repository ?? InMemoryMedicationRepository(),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> openAddScreen(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('medication-add-button')));
  await tester.pumpAndSettle();
  expect(find.text('Thêm thuốc mới'), findsOneWidget);
}

/// Bước 2 → S07-M3 → "Thêm thuốc".
Future<void> confirmAndAdd(WidgetTester tester) async {
  await tester.tap(find.text('Tiếp tục'));
  await tester.pumpAndSettle();
  expect(find.byKey(const Key('medication-confirm-view')), findsOneWidget);
  await tester.tap(find.byKey(const Key('confirm-add')));
  await tester.pumpAndSettle();
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  // ListView dựng lười: cuộn tới khi widget được build rồi mới chạm.
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find
        .descendant(
          of: find.byType(AddMedicationScreen),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  group('S06 · Thuốc của tôi', () {
    testWidgets(
        'AC1: hiện tiêu đề, tìm kiếm, link tra cứu, hai nhóm và chip sắp hết trong thẻ',
        (tester) async {
      await pumpApp(tester);

      expect(find.text('Thuốc của tôi'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('Tra cứu danh mục thuốc'), findsOneWidget);
      expect(find.text('Đang dùng · 4'), findsOneWidget);
      // Banner tổng "N thuốc sắp hết" đã bỏ; cảnh báo nằm trong thẻ (AC4).
      expect(find.text('1 thuốc sắp hết'), findsNothing);
      await tester.scrollUntilVisible(find.text('Sắp hết · còn 3 viên'), 200,
          scrollable: find.byType(Scrollable).first);
      expect(find.text('Sắp hết · còn 3 viên'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Amoxicillin 500mg'), 200,
          scrollable: find.byType(Scrollable).first);
      expect(find.text('Đã ngừng · 1'), findsOneWidget);
    });

    testWidgets('AC3: nút khiên ở header mở lịch sử kiểm tra tương tác',
        (tester) async {
      await pumpApp(tester);

      final history =
          find.byKey(const Key('medication-interaction-history-icon-button'));
      expect(find.byTooltip('Lịch sử kiểm tra tương tác'), findsOneWidget);
      await tester.tap(history);
      await tester.pumpAndSettle();
      expect(find.byType(InteractionHistoryScreen), findsOneWidget);
    });

    final headerAdd = find.byKey(const Key('medication-add-button'));
    final emptyAdd = find.widgetWithText(FilledButton, 'Thêm thuốc mới');

    testWidgets(
        'AC11, AC15: chưa có thuốc → chỉ nút giữa, không có tìm kiếm/tra cứu',
        (tester) async {
      await pumpApp(tester,
          repository: InMemoryMedicationRepository(seed: const []));

      expect(find.text('Chưa có thuốc nào'), findsOneWidget);
      expect(emptyAdd, findsOneWidget);
      expect(headerAdd, findsNothing);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Tra cứu danh mục thuốc'), findsNothing);

      await tester.tap(emptyAdd);
      await tester.pumpAndSettle();
      expect(find.byType(AddMedicationScreen), findsOneWidget);
    });

    testWidgets('AC12: có thuốc → có nút "Thêm" ở header, không có empty-state',
        (tester) async {
      await pumpApp(tester);

      expect(headerAdd, findsOneWidget);
      expect(emptyAdd, findsNothing);
      expect(find.text('Chưa có thuốc nào'), findsNothing);

      await tester.tap(headerAdd);
      await tester.pumpAndSettle();
      expect(find.byType(AddMedicationScreen), findsOneWidget);
    });

    testWidgets('AC13: tìm không khớp → chỉ nút "Thêm thuốc mới" ở giữa',
        (tester) async {
      await pumpApp(tester);

      await tester.enterText(find.byType(TextField), 'xyz');
      await tester.pumpAndSettle();

      expect(find.text('Không tìm thấy "xyz"'), findsOneWidget);
      expect(emptyAdd, findsOneWidget);
      expect(headerAdd, findsNothing);
      expect(
          find.byType(TextField), findsOneWidget); // còn ô tìm để sửa từ khóa
    });

    testWidgets('AC14: rỗng do tải lỗi → thẻ lỗi và nút "Thêm" ở header',
        (tester) async {
      final repository = RecordingRepository(seed: const [])
        ..failNextFetch =
            const MedicationFailure(MedicationFailureKind.network);
      await pumpApp(tester, repository: repository);

      expect(
          find.text('Không kết nối được máy chủ. Kiểm tra mạng rồi thử lại.'),
          findsOneWidget);
      expect(headerAdd, findsOneWidget);
      expect(emptyAdd, findsNothing);
    });

    testWidgets('tìm theo hoạt chất và báo khi không có kết quả',
        (tester) async {
      await pumpApp(tester);

      await tester.enterText(find.byType(TextField), 'cholecalciferol');
      await tester.pumpAndSettle();
      expect(find.text('Vitamin D3 1000IU'), findsOneWidget);
      expect(find.text('Metformin 500mg'), findsNothing);

      await tester.enterText(find.byType(TextField), 'xyz');
      await tester.pumpAndSettle();
      expect(find.text('Không tìm thấy "xyz"'), findsOneWidget);

      await tester.tap(find.byTooltip('Xoá tìm kiếm'));
      await tester.pumpAndSettle();
      expect(find.text('Metformin 500mg'), findsOneWidget);
    });
  });

  group('S07 · Thêm thuốc mới', () {
    testWidgets(
        '3.05: hủy/chọn lại giữ dữ liệu sử dụng, chưa tự lưu và đúng catalog id',
        (tester) async {
      final repository = RecordingRepository();
      await pumpApp(tester, repository: repository);
      await openAddScreen(tester);
      await pickDrug(tester, 'amlo', 'Amlodipin 5mg');
      await tapVisible(tester, find.byTooltip('Tăng liều'));
      await tapVisible(tester, find.text('3 lần/ngày'));
      // Thẻ thuốc ở đầu bước 2; tapVisible() đã cuộn xuống nên cuộn lên trước.
      final step2Scrollable = find
          .descendant(
              of: find.byType(AddMedicationScreen),
              matching: find.byType(Scrollable))
          .first;
      final change = find.descendant(
          of: find.byType(AddFlowDrugCard), matching: find.text('Đổi'));
      await tester.scrollUntilVisible(change, -200, scrollable: step2Scrollable);
      await tester.pumpAndSettle();
      await tester.tap(change);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'losartan');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Losartan 50mg'));
      await tester.pumpAndSettle();
      // Selecting without confirming cannot replace the existing form or save.
      expect(repository.addCalls, isEmpty);
      Navigator.of(tester.element(find.byType(TextField).last)).pop();
      await tester.pumpAndSettle();
      expect(tester.widget<AddFlowDrugCard>(find.byType(AddFlowDrugCard)).name,
          'Amlodipin 5mg');
      expect(repository.addCalls, isEmpty);
      await tester.tap(change);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'losartan');
      await tester.pumpAndSettle();
      expect(find.text('Đang dùng'), findsOneWidget);
      await tester.tap(find.text('Losartan 50mg'));
      await tester.pumpAndSettle();
      expect(repository.addCalls, isEmpty);
      await tester.tap(find.text('Xác nhận thuốc'));
      await tester.pumpAndSettle();
      final card = tester.widget<AddFlowDrugCard>(find.byType(AddFlowDrugCard));
      expect(card.name, 'Losartan 50mg');
      expect(card.subtitle, startsWith('50 mg'));
      expect(repository.addCalls, isEmpty);
      expect(find.textContaining('đã có trong danh sách đang dùng'),
          findsOneWidget);
      await confirmAndAdd(tester);
      final saved = repository.addCalls.single.$1;
      expect(saved.catalogId, 'losartan-50');
      expect(saved.name, 'Losartan 50mg');
      expect(saved.strength, '50 mg');
      expect(saved.dosePerIntake, 2);
      expect(saved.frequency, DoseFrequency.thrice);
      expect(saved.times, DoseFrequency.thrice.defaultTimes);
    });

    testWidgets(
        '3.05: chọn đúng item cùng tên, thiếu thông tin giữ trường trống không tự lưu',
        (tester) async {
      final repository = CatalogRecordingRepository();
      await pumpApp(tester, repository: repository);
      await openAddScreen(tester);
      await tester.tap(find.byType(DrugPickerField));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Cùng');
      await tester.pumpAndSettle();
      expect(find.text('Cùng tên'), findsNWidgets(2));
      expect(find.text('5 mg'), findsOneWidget);
      await tester.tap(find.text('Cùng tên').last);
      await tester.pumpAndSettle();
      expect(repository.addCalls, isEmpty);
      await tester.tap(find.text('Xác nhận thuốc'));
      await tester.pumpAndSettle();
      // Thuốc thiếu hàm lượng và dạng: dòng phụ trống, không hiện "null".
      expect(tester.widget<AddFlowDrugCard>(find.byType(AddFlowDrugCard)).subtitle,
          '');
      expect(find.textContaining('null'), findsNothing);
      expect(repository.addCalls, isEmpty);
      await confirmAndAdd(tester);
      final saved = repository.addCalls.single.$1;
      expect(saved.catalogId, '200');
      expect(saved.activeIngredient, '');
      expect(saved.strength, '');
      expect(saved.dosageForm, isNull);
    });

    testWidgets('bắt chọn thuốc trước khi lưu', (tester) async {
      await pumpApp(tester);
      await openAddScreen(tester);

      await tester.tap(find.text('Tiếp tục'));
      await tester.pumpAndSettle();
      expect(find.text('Vui lòng chọn thuốc từ danh mục'), findsOneWidget);
    });

    testWidgets('chọn thuốc, đổi tần suất, lưu và thấy trong danh sách',
        (tester) async {
      await pumpApp(tester);
      await openAddScreen(tester);

      await tester.tap(find.text('Tìm tên thuốc, hoạt chất…'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'amlo');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Amlodipin 5mg'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xác nhận thuốc'));
      await tester.pumpAndSettle();

      // Hàm lượng nằm ở dòng phụ của thẻ thuốc (không còn ô riêng).
      expect(find.text('5 mg · Viên nén'), findsOneWidget);

      await tapVisible(tester, find.byTooltip('Tăng liều'));
      expect(find.text('2 viên'), findsOneWidget);

      await tapVisible(tester, find.text('Khi cần'));
      expect(find.text('08:00'), findsNothing);
      expect(find.textContaining('không có lịch nhắc'), findsOneWidget);

      await tapVisible(tester, find.text('1 lần/ngày'));
      expect(find.text('08:00'), findsOneWidget);

      await confirmAndAdd(tester);

      // Kết thúc ở S07-M4; thuốc đã có trong danh sách.
      expect(find.text('Đã thêm thuốc!'), findsOneWidget);
      expect(find.textContaining('Amlodipin 5mg'), findsOneWidget);
      await tester.tap(find.byKey(const Key('added-go-home')));
      await tester.pumpAndSettle();
      await tester.tap(find.byWidgetPredicate(
          (w) => w is NavigationDestination && w.label == 'Thuốc'));
      await tester.pumpAndSettle();
      expect(find.text('Thuốc của tôi'), findsOneWidget);
      expect(find.text('Amlodipin 5mg'), findsOneWidget);
    });

    testWidgets('cảnh báo khi chọn thuốc đã có trong danh sách',
        (tester) async {
      await pumpApp(tester);
      await openAddScreen(tester);

      await tester.tap(find.text('Tìm tên thuốc, hoạt chất…'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'losartan');
      await tester.pumpAndSettle();
      expect(find.text('Đang dùng'), findsOneWidget);
      await tester.tap(find.text('Losartan 50mg'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xác nhận thuốc'));
      await tester.pumpAndSettle();

      expect(find.textContaining('đã có trong danh sách đang dùng'),
          findsOneWidget);
    });

    testWidgets('nhấn Lưu hai lần liên tiếp chỉ thêm một thuốc',
        (tester) async {
      final repository = InMemoryMedicationRepository();
      final before = (await repository.fetchAll()).length;
      await pumpApp(tester, repository: repository);
      await openAddScreen(tester);

      await tester.tap(find.text('Tìm tên thuốc, hoạt chất…'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'amlo');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Amlodipin 5mg'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xác nhận thuốc'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Tiếp tục'));
      await tester.pumpAndSettle();

      // Hai lần nhấn trước khi frame kế tiếp kịp vô hiệu nút (AC12). Gọi thẳng onPressed
      // vì tap() thứ hai sẽ trượt: repo trong bộ nhớ lưu xong và đóng màn ngay.
      final save = tester
          .widget<ButtonStyleButton>(find.byKey(const Key('confirm-add')))
          .onPressed!;
      save();
      save();
      await tester.pumpAndSettle();

      final saved = await repository.fetchAll();
      expect(saved, hasLength(before + 1));
      expect(saved.where((m) => m.catalogId == 'amlodipin-5'), hasLength(1));
      expect(find.text('Đã thêm thuốc!'), findsOneWidget);
    });

    testWidgets('hỏi xác nhận trước khi bỏ thông tin đã nhập', (tester) async {
      await pumpApp(tester);
      await openAddScreen(tester);

      await pickDrug(tester, 'amlo', 'Amlodipin 5mg');
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Bỏ thông tin đã nhập?'), findsOneWidget);

      await tester.tap(find.text('Tiếp tục nhập'));
      await tester.pumpAndSettle();
      expect(find.text('Thêm thuốc mới'), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bỏ'));
      await tester.pumpAndSettle();
      expect(find.text('Thuốc của tôi'), findsOneWidget);
    });
  });

  group('Nối API: lỗi, client_uuid, tối đa lần/ngày', () {
    testWidgets(
        'lưu lỗi mạng: báo lỗi, giữ form; lưu lại dùng cùng client_uuid (AC9, AC10)',
        (tester) async {
      final repository = RecordingRepository();
      final before = (await repository.fetchAll()).length;
      await pumpApp(tester, repository: repository);
      await openAddScreen(tester);
      await pickDrug(tester, 'amlo', 'Amlodipin 5mg');

      repository.failNextAdd =
          const MedicationFailure(MedicationFailureKind.network);
      await confirmAndAdd(tester);

      // Ở lại S07-M3, báo lỗi và giữ dữ liệu (AC15).
      expect(find.byKey(const Key('medication-confirm-view')), findsOneWidget);
      expect(
          find.text('Không kết nối được máy chủ. Kiểm tra mạng rồi thử lại.'),
          findsOneWidget);
      expect(
          find.text('Amlodipin 5mg'), findsOneWidget); // thuốc đã chọn vẫn còn

      await tester.tap(find.byKey(const Key('confirm-add')));
      await tester.pumpAndSettle();

      expect(find.text('Đã thêm thuốc!'), findsOneWidget);
      expect(repository.addCalls, hasLength(2));
      expect(repository.addCalls[0].$2, repository.addCalls[1].$2);
      expect(await repository.fetchAll(), hasLength(before + 1));
    });

    testWidgets('lỗi danh mục 422 hiện câu tiếng Việt tương ứng (AC10)',
        (tester) async {
      final repository = RecordingRepository();
      await pumpApp(tester, repository: repository);
      await openAddScreen(tester);
      await pickDrug(tester, 'amlo', 'Amlodipin 5mg');

      repository.failNextAdd =
          const MedicationFailure(MedicationFailureKind.catalogNotFound);
      await confirmAndAdd(tester);

      expect(
        find.text(
            'Thuốc này không còn trong danh mục. Vui lòng chọn thuốc khác.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('medication-confirm-view')), findsOneWidget);
    });

    testWidgets(
        '"Khi cần" hiện ô tối đa lần/ngày 1–6, mặc định 3; đổi về theo giờ thì ẩn (AC14f)',
        (tester) async {
      final repository = RecordingRepository();
      await pumpApp(tester, repository: repository);
      await openAddScreen(tester);
      await pickDrug(tester, 'para', 'Paracetamol 500mg');

      expect(find.text('Tối đa mỗi ngày'), findsNothing);
      await tapVisible(tester, find.text('Khi cần'));
      expect(find.text('Tối đa mỗi ngày'), findsOneWidget);
      final stepper = find.byKey(const ValueKey('max-doses-stepper'));
      expect(find.descendant(of: stepper, matching: find.text('3 lần/ngày')),
          findsOneWidget);

      for (var i = 0; i < 5; i++) {
        await tapVisible(tester, find.byTooltip('Tăng số lần tối đa'));
      }
      expect(find.descendant(of: stepper, matching: find.text('6 lần/ngày')),
          findsOneWidget);
      final increase = tester.widget<IconButton>(
        find.ancestor(
          of: find.byTooltip('Tăng số lần tối đa'),
          matching: find.byType(IconButton),
        ),
      );
      expect(increase.onPressed, isNull, reason: 'không vượt quá 6');

      await confirmAndAdd(tester);
      final draft = repository.addCalls.single.$1;
      expect(draft.frequency, DoseFrequency.asNeeded);
      expect(draft.maxDosesPerDay, 6);
    });

    testWidgets(
        'chọn lại tần suất theo giờ thì ẩn ô và không gửi số lần tối đa',
        (tester) async {
      final repository = RecordingRepository();
      await pumpApp(tester, repository: repository);
      await openAddScreen(tester);
      await pickDrug(tester, 'para', 'Paracetamol 500mg');

      await tapVisible(tester, find.text('Khi cần'));
      await tapVisible(tester, find.text('2 lần/ngày'));
      expect(find.text('Tối đa mỗi ngày'), findsNothing);

      await confirmAndAdd(tester);
      expect(repository.addCalls.single.$1.maxDosesPerDay, isNull);
    });

    testWidgets(
        'S06 không tải được: thẻ lỗi + Thử lại, không báo "Chưa có thuốc nào"',
        (tester) async {
      final repository = RecordingRepository()
        ..failNextFetch =
            const MedicationFailure(MedicationFailureKind.network);
      await pumpApp(tester, repository: repository);

      expect(
          find.text('Không kết nối được máy chủ. Kiểm tra mạng rồi thử lại.'),
          findsOneWidget);
      expect(find.text('Chưa có thuốc nào'), findsNothing);

      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();
      expect(find.text('Thử lại'), findsNothing);
      expect(find.text('Đang dùng · 4'), findsOneWidget);
    });

    testWidgets('sheet danh mục: chưa gõ thì gợi ý, không tìm', (tester) async {
      await pumpApp(tester);
      await openAddScreen(tester);
      await tester.tap(find.text('Tìm tên thuốc, hoạt chất…'));
      await tester.pumpAndSettle();

      expect(find.text('Gõ có dấu hay không dấu đều được, ví dụ: thuoc ho.'),
          findsOneWidget);
      expect(find.text('Metformin 500mg'), findsNothing);
    });
  });

  // Chữ app không theo cỡ chữ hệ thống (AC5); cỡ hiển thị lớn chỉ còn làm màn hẹp lại.
  testWidgets(
      'AC7: S06 không tràn trên màn hẹp 320×640, kể cả khi hệ thống đặt chữ 1.5x',
      (tester) async {
    await pumpApp(tester, textScale: 1.5, size: const Size(320, 640));

    expect(find.byKey(const Key('medication-add-button')), findsOneWidget);
    await tester.drag(find.byType(ListView).first, const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('bố cục không vỡ trên màn hẹp 320×640 khi hệ thống đặt chữ 1.5x',
      (tester) async {
    await pumpApp(tester, textScale: 1.5, size: const Size(320, 640));
    expect(find.text('Thuốc của tôi'), findsOneWidget);

    await openAddScreen(tester);
    await tester.drag(find.byType(ListView).first, const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'AC6: chạm Tra cứu danh mục thuốc mở DrugCatalogSheet rồi DrugInfoSheet',
      (tester) async {
    await pumpApp(tester);

    await tester.tap(find.text('Tra cứu danh mục thuốc'));
    await tester.pumpAndSettle();

    expect(find.textContaining('đang được phát triển'), findsNothing);
    expect(find.byType(DrugCatalogSheet), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, 'para');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Paracetamol 500mg').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xác nhận thuốc'));
    await tester.pumpAndSettle();

    expect(find.byType(DrugInfoSheet), findsOneWidget);
    expect(find.text('Hoạt chất'), findsOneWidget);
    expect(find.text('Paracetamol 500mg'), findsWidgets);
  });
}
