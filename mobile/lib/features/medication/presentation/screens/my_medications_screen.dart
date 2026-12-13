import 'package:flutter/material.dart';

import '../../../simple_mode/presentation/state/simple_mode_controller.dart';
import '../../../../app/theme/simple_mode_theme.dart';
import '../../../simple_mode/presentation/screens/simple_interaction_warning_screen.dart';
import '../../../interaction_check/domain/entities/interaction_check_result.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../../app/router.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/utils/app_assets.dart';
import '../../../../core/notification/notification_preferences.dart';
import '../../../adherence_history/presentation/utils/reminder_palette.dart';
import '../../../home/presentation/widgets/home_dose_timeline.dart'
    show PressScale;
import '../../domain/entities/medication.dart';
import '../../domain/entities/medication_failure.dart';
import '../state/medication_controller.dart';
import '../widgets/drug_catalog_sheet.dart';
import '../widgets/drug_info_sheet.dart';
import '../widgets/medication_card.dart';
import '../widgets/medication_error_messages.dart';
import '../widgets/medication_notices.dart';

/// S06 · Thuốc của tôi (Figma node 32:4235).
class MyMedicationsScreen extends StatefulWidget {
  const MyMedicationsScreen({super.key, this.active = false});

  /// Tab đang hiện; false → true thì làm mới nếu dữ liệu đã bị đánh dấu cũ.
  final bool active;

  @override
  State<MyMedicationsScreen> createState() => _MyMedicationsScreenState();
}

class _MyMedicationsScreenState extends State<MyMedicationsScreen>
    with WidgetsBindingObserver {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !widget.active) return;
    // Microtask: chạy sau khi App đã markStale() trong cùng lượt resume.
    Future.microtask(() {
      if (mounted && widget.active) {
        MedicationScope.read(context).refreshIfStale();
      }
    });
  }

  @override
  void didUpdateWidget(MyMedicationsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) {
      // Đang trong build: tải sau frame để notifyListeners không đụng cây đang dựng.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.active) {
          MedicationScope.read(context).refreshIfStale();
        }
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _searchController.dispose();
    super.dispose();
  }

  /// Chuỗi tìm kiếm đã hạ chữ của mỗi thuốc, dựng lại chỉ khi danh sách đổi (không phải
  /// mỗi phím gõ).
  List<Medication>? _indexed;
  List<(String, String)> _searchKeys = const [];

  List<Medication> _filter(List<Medication> all) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return all;
    if (!identical(all, _indexed)) {
      _indexed = all;
      _searchKeys = [
        for (final m in all)
          (m.name.toLowerCase(), m.activeIngredient.toLowerCase())
      ];
    }
    return [
      for (final (i, m) in all.indexed)
        if (_searchKeys[i].$1.contains(q) || _searchKeys[i].$2.contains(q)) m
    ];
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() => _query = '');
  }

  /// Lưu xong, luồng thêm thuốc kết thúc ở màn "Đã thêm thuốc" (S07-M4), nên ở đây không cần
  /// báo lại bằng snackbar.
  Future<void> _openAddMedication() async {
    await Navigator.of(context).pushNamed<Medication>(AppRoutes.addMedication);
  }

  Future<void> _openDrugCatalog() async {
    final selected = await showDrugCatalogSheet(context);
    if (!mounted || selected == null) return;
    await showDrugInfoSheet(context, selected);
  }

  Future<void> _openMedicationDetail(Medication medication) async {
    await Navigator.of(context).pushNamed(
      AppRoutes.medicationDetail,
      arguments: medication,
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = MedicationScope.of(context);
    final all = controller.medications;
    if (SimpleModeScope.maybeOf(context)?.enabled == true) {
      return SimpleInteractionLookup(
        builder: (context, snapshot, retry) =>
            _buildSimpleList(controller, snapshot, retry),
      );
    }
    final matches = _filter(all);
    final active = matches.where((m) => m.isActive).toList();
    final stopped = matches.where((m) => !m.isActive).toList();
    final loadError = controller.loadError;

    // Tải xong, không lỗi, chưa có thuốc: chỉ còn lời mời "Thêm thuốc mới" ở giữa, không cần
    // ô tìm kiếm hay link tra cứu.
    final emptyList = all.isEmpty && loadError == null && !controller.isLoading;
    // Nút "Thêm" ở header trùng với nút của empty-state (chưa có thuốc, hoặc tìm không khớp).
    final showsEmptyState = emptyList || (all.isNotEmpty && matches.isEmpty);

    final children = <Widget>[
      if (!emptyList) ...[
        _SearchField(
          controller: _searchController,
          onChanged: (v) => setState(() => _query = v),
          onClear: _clearSearch,
        ),
        const SizedBox(height: AppSpacing.sm),
        _CatalogLink(onTap: _openDrugCatalog),
      ],
    ];

    if (loadError != null) {
      children
        ..add(const SizedBox(height: AppSpacing.lg))
        ..add(_LoadErrorCard(
          message: medicationErrorMessage(loadError),
          onRetry: controller.load,
          onConsent: loadError.kind == MedicationFailureKind.consentRevoked
              ? () => openConsentScreen(context)
              : null,
        ));
    }

    if (controller.isLoading && all.isEmpty) {
      children.add(const Padding(
        padding: EdgeInsets.all(AppSpacing.xxl),
        child: Center(child: CircularProgressIndicator()),
      ));
    } else if (all.isEmpty && loadError != null) {
      // Đã hiện thẻ lỗi ở trên; không báo "Chưa có thuốc nào" khi thực ra chưa tải được.
    } else if (all.isEmpty) {
      children.add(MedicationEmptyState(
        title: 'Chưa có thuốc nào',
        message:
            'Thêm thuốc bạn đang dùng để DrugTime nhắc đúng giờ và kiểm tra tương tác.',
        onAdd: _openAddMedication,
      ));
    } else if (matches.isEmpty) {
      children.add(MedicationEmptyState(
        title: 'Không tìm thấy "${_query.trim()}"',
        message:
            'Thử tìm bằng tên hoạt chất, hoặc thêm thuốc này vào danh sách.',
        onAdd: _openAddMedication,
      ));
    } else {
      children
        ..addAll(_section('Đang dùng', active, gapBefore: AppSpacing.md))
        ..addAll(_section('Đã ngừng', stopped, gapBefore: AppSpacing.lg));
    }

    return Scaffold(
      backgroundColor: ReminderPalette.canvas,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _Header(showAdd: !showsEmptyState, onAdd: _openAddMedication),
            Expanded(
              child: RefreshIndicator(
                onRefresh: controller.load,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    _pagePadding,
                    AppSpacing.md,
                    _pagePadding,
                    AppSpacing.xl,
                  ),
                  children: children,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _section(String title, List<Medication> meds,
      {required double gapBefore}) {
    if (meds.isEmpty) return const [];
    return [
      SizedBox(height: gapBefore),
      _GroupHeader(
          title: title, count: meds.length, active: title == 'Đang dùng'),
      const SizedBox(height: AppSpacing.sm),
      for (final (i, m) in meds.indexed) ...[
        if (i > 0) const SizedBox(height: AppSpacing.md),
        // Thẻ vừa đổi nhóm (ngừng/dùng lại) mờ vào 150ms ở chỗ mới; thẻ khác đứng yên.
        // `begin` chỉ đọc lần đầu dựng key này nên các lần dựng sau không chạy lại.
        TweenAnimationBuilder<double>(
          key: ValueKey((m.id, m.isActive)),
          tween: Tween(begin: _movedGroup(m) ? 0 : 1, end: 1),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 150),
          curve: Curves.easeOut,
          builder: (context, opacity, child) =>
              Opacity(opacity: opacity, child: child),
          child: PressScale(
            child: MedicationCard(
              medication: m,
              onTap: () => _openMedicationDetail(m),
            ),
          ),
        ),
      ],
    ];
  }

  Widget _buildSimpleList(
    MedicationController controller,
    AsyncSnapshot<InteractionCheckResult> interaction,
    VoidCallback retry,
  ) {
    final medications = controller.medications;
    final sections = [
      (
        'Đang dùng',
        medications.where((medication) => medication.isActive).toList()
      ),
      (
        'Đã ngừng',
        medications.where((medication) => !medication.isActive).toList()
      ),
    ];
    return ColoredBox(
      color: SimpleModeColors.surfaceMuted,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Expanded(
                    child: Text('Thuốc của tôi',
                        style:
                            SimpleModeTextStyles.title.copyWith(fontSize: 32))),
                IconButton.filled(
                  tooltip: 'Thêm thuốc',
                  style:
                      IconButton.styleFrom(minimumSize: const Size.square(56)),
                  onPressed: _openAddMedication,
                  icon: const Icon(LucideIcons.plus),
                ),
              ]),
              const SizedBox(height: 16),
              Expanded(
                  child: ListView(
                padding: const EdgeInsets.only(bottom: 24),
                children: [
                  if (controller.isLoading && controller.medications.isEmpty)
                    const Center(child: CircularProgressIndicator())
                  else if (controller.loadError != null)
                    TextButton(
                        onPressed: controller.load,
                        child: const Text('Không tải được thuốc · Thử lại'))
                  else if (controller.medications.isEmpty)
                    FilledButton(
                        onPressed: _openAddMedication,
                        child: const Text('Thêm thuốc')),
                  if (interaction.hasError && controller.medications.isNotEmpty)
                    TextButton(
                        onPressed: retry,
                        child:
                            const Text('Không tải được tương tác · Thử lại')),
                  for (final (label, items) in sections)
                    if (items.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 4, bottom: 12),
                        child: Semantics(
                          header: true,
                          child:
                              Text(label, style: SimpleModeTextStyles.heading),
                        ),
                      ),
                      for (final medication in items)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Material(
                            key: ValueKey('simple-medication-${medication.id}'),
                            color: SimpleModeColors.surface,
                            borderRadius: BorderRadius.circular(24),
                            elevation: 2,
                            shadowColor: Colors.black26,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(24),
                              onTap: () => _openMedicationDetail(medication),
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(children: [
                                        MedicationAppearanceTile(
                                            medication: medication, size: 56),
                                        const SizedBox(width: 12),
                                        Expanded(
                                            child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(medication.name,
                                                style:
                                                    SimpleModeTextStyles.title),
                                            const SizedBox(height: 4),
                                            Text(
                                                simpleMedicationSummary(
                                                    medication),
                                                style:
                                                    SimpleModeTextStyles.body),
                                          ],
                                        )),
                                        const SizedBox(width: 8),
                                        const Icon(LucideIcons.chevronRight,
                                            size: 20),
                                      ]),
                                      if (medication.isActive &&
                                          medication.isLowStock &&
                                          (NotificationPreferencesScope.maybeOf(
                                                      context)
                                                  ?.reminders
                                                  .lowStockAlerts ??
                                              true))
                                        _simpleWarningLabel(
                                            'Còn ${medication.stockRemaining} ${medication.unit} — sắp hết'),
                                      if (medication.isActive &&
                                          simpleMedicationFindings(
                                                  interaction.data, medication)
                                              .isNotEmpty)
                                        _simpleWarningLabel(
                                            'Có cảnh báo tương tác'),
                                    ]),
                              ),
                            ),
                          ),
                        ),
                    ],
                ],
              )),
            ],
          ),
        ),
      ),
    );
  }

  Widget _simpleWarningLabel(String label) => Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: SimpleModeColors.cautionBg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(LucideIcons.triangleAlert,
              size: 20, color: SimpleModeColors.caution),
          const SizedBox(width: 8),
          Flexible(child: Text(label, style: SimpleModeTextStyles.body)),
        ]),
      );

  /// Trạng thái dùng/ngừng lần dựng trước của mỗi thuốc, để nhận ra thẻ vừa đổi nhóm.
  final _lastActive = <String, bool>{};

  bool _movedGroup(Medication m) {
    final before = _lastActive[m.id];
    _lastActive[m.id] = m.isActive;
    return before != null && before != m.isActive;
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.showAdd, required this.onAdd});

  /// Ẩn khi màn đang hiện nút "Thêm thuốc mới" ở giữa, để không có hai nút cùng việc.
  final bool showAdd;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    // Cùng dải màu theo giờ trong ngày và nút tròn trắng như header "Lịch nhắc".
    return Material(
      key: const Key('medication-header'),
      type: MaterialType.transparency,
      child: Ink(
        decoration: BoxDecoration(
            gradient: ReminderPalette.headerGradient(DateTime.now())),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(_pagePadding, 8, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child:
                      const Text('Thuốc của tôi', style: AppTextStyles.display),
                ),
              ),
              ExcludeSemantics(
                // PNG gốc ~1300px: giải mã đúng cỡ hiển thị thay vì cả ảnh
                child: Image.asset(AppAssets.mascotHappy,
                    width: 40,
                    height: 40,
                    cacheWidth:
                        (40 * MediaQuery.devicePixelRatioOf(context)).round()),
              ),
              const SizedBox(width: AppSpacing.sm),
              _RoundAction(
                key: const Key('medication-interaction-history-icon-button'),
                tooltip: 'Lịch sử kiểm tra tương tác',
                icon: Icons.shield_outlined,
                onTap: () =>
                    Navigator.pushNamed(context, AppRoutes.interactionHistory),
              ),
              if (showAdd) ...[
                const SizedBox(width: AppSpacing.sm),
                _RoundAction(
                  key: const Key('medication-add-button'),
                  tooltip: 'Thêm thuốc',
                  icon: Icons.add,
                  onTap: onAdd,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Lề ngang 20 theo Figma S06.
const _pagePadding = 20.0;

/// Nút tròn trắng 48×48, icon teal — như nút lịch tháng của "Lịch nhắc".
class _RoundAction extends StatelessWidget {
  const _RoundAction({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: PressScale(
        child: Material(
          color: ReminderPalette.surface,
          shape: const CircleBorder(),
          elevation: 1,
          shadowColor: ReminderPalette.outline,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox.square(
              dimension: AppSizes.tapTarget,
              child: Icon(icon, color: ReminderPalette.teal),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tiêu đề nhóm dạng chip màu có icon, như tiêu đề buổi của "Lịch nhắc".
class _GroupHeader extends StatelessWidget {
  const _GroupHeader(
      {required this.title, required this.count, required this.active});

  final String title;
  final int count;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final (bg, fg, icon) = active
        ? (
            ReminderPalette.surfaceTint,
            ReminderPalette.teal,
            Icons.medication_outlined
          )
        : (
            ReminderPalette.pendingBackground,
            ReminderPalette.pending,
            Icons.pause_circle_outline
          );
    return Semantics(
      header: true,
      label: '$title, $count thuốc',
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 32),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration:
            BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
        child: Row(children: [
          DecoratedBox(
            decoration: const BoxDecoration(
                color: Colors.white, shape: BoxShape.circle),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(icon, size: 16, color: fg),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text('$title · $count',
                style: AppTextStyles.captionStrong.copyWith(color: fg)),
          ),
        ]),
      ),
    );
  }
}

class _CatalogLink extends StatelessWidget {
  const _CatalogLink({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.sm),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  'Tra cứu danh mục thuốc',
                  style: AppTextStyles.captionStrong
                      .copyWith(color: AppColors.brand),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              const Icon(Icons.chevron_right, size: 16, color: AppColors.brand),
            ],
          ),
        ),
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  static const _radius = BorderRadius.all(Radius.circular(8));

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      style: AppTextStyles.body.copyWith(fontSize: 17),
      decoration: InputDecoration(
        filled: true,
        fillColor: AppColors.surface,
        constraints: const BoxConstraints(minHeight: AppSizes.field),
        contentPadding: const EdgeInsets.symmetric(vertical: 16),
        hintText: 'Tên thuốc, hoạt chất',
        hintStyle: const TextStyle(fontSize: 16, color: AppColors.inkFaint),
        enabledBorder: const OutlineInputBorder(
          borderRadius: _radius,
          borderSide: BorderSide(color: AppColors.border),
        ),
        focusedBorder: const OutlineInputBorder(
          borderRadius: _radius,
          borderSide: BorderSide(color: AppColors.brand, width: 2),
        ),
        prefixIcon: const Icon(Icons.search, color: AppColors.inkMuted),
        suffixIcon: ListenableBuilder(
          listenable: controller,
          builder: (context, _) => controller.text.isEmpty
              ? const SizedBox.shrink()
              : IconButton(
                  tooltip: 'Xoá tìm kiếm',
                  onPressed: onClear,
                  icon: const Icon(Icons.close, color: AppColors.inkMuted),
                ),
        ),
      ),
    );
  }
}

/// Không tải được danh sách: báo lỗi và cho thử lại. Danh sách cũ (nếu có) vẫn hiện bên dưới.
class _LoadErrorCard extends StatelessWidget {
  const _LoadErrorCard(
      {required this.message, required this.onRetry, this.onConsent});

  final String message;
  final Future<void> Function() onRetry;

  /// Có khi lỗi là `consent_revoked`: nút mở màn đồng ý thay cho "Thử lại".
  final VoidCallback? onConsent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.dangerBg,
        borderRadius: BorderRadius.circular(AppRadius.field),
      ),
      child: Row(
        children: [
          const Icon(Icons.cloud_off_outlined, color: AppColors.danger),
          const SizedBox(width: AppSpacing.md),
          Expanded(child: Text(message, style: AppTextStyles.body)),
          if (onConsent case final onConsent?)
            TextButton(
              key: const Key('consent-revoked-card-action'),
              onPressed: onConsent,
              child: const Text(consentActionLabel),
            )
          else
            TextButton(onPressed: onRetry, child: const Text('Thử lại')),
        ],
      ),
    );
  }
}
