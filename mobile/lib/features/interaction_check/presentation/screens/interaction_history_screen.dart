import 'package:flutter/material.dart';

import '../../../adherence_history/presentation/utils/adherence_history_format.dart';
import '../../../medication/presentation/state/medication_controller.dart';
import '../../domain/entities/interaction_check_result.dart';
import '../../domain/entities/interaction_history_entry.dart';
import '../state/interaction_history_controller.dart';

export '../../domain/entities/interaction_history_entry.dart';

/// S06e · Lịch sử kiểm tra tương tác thuốc (Figma node-id=846-17942)
class InteractionHistoryScreen extends StatefulWidget {
  const InteractionHistoryScreen({
    super.key,
    this.initialItems,
    this.onRecheck,
  });

  final List<InteractionHistoryItem>? initialItems;
  final VoidCallback? onRecheck;

  @override
  State<InteractionHistoryScreen> createState() =>
      _InteractionHistoryScreenState();
}

class _InteractionHistoryScreenState extends State<InteractionHistoryScreen> {
  InteractionFilter _currentFilter = InteractionFilter.all;
  late List<InteractionHistoryItem> _localItems;

  @override
  void initState() {
    super.initState();
    _localItems = List<InteractionHistoryItem>.from(
      widget.initialItems ?? const <InteractionHistoryItem>[],
    );
  }

  @override
  void didUpdateWidget(covariant InteractionHistoryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialItems != oldWidget.initialItems) {
      _localItems = List<InteractionHistoryItem>.from(
        widget.initialItems ?? const <InteractionHistoryItem>[],
      );
    }
  }

  List<InteractionHistoryItem> _resolveItems(
    InteractionHistoryController? controller,
  ) {
    if (widget.initialItems != null) return _localItems;
    return controller?.items ?? const <InteractionHistoryItem>[];
  }

  List<InteractionHistoryItem> _filter(List<InteractionHistoryItem> items) {
    return switch (_currentFilter) {
      InteractionFilter.all => items,
      InteractionFilter.needAttention =>
        items.where((i) => !i.isSafe).toList(),
      InteractionFilter.safe => items.where((i) => i.isSafe).toList(),
    };
  }

  void _openDetail(
    InteractionHistoryItem item,
    InteractionHistoryController? controller,
  ) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => InteractionDetailSheet(
        item: item,
        onActionsChanged: (actions) {
          if (widget.initialItems != null) {
            setState(() {
              _localItems = [
                for (final entry in _localItems)
                  if (entry.id == item.id)
                    entry.copyWith(userActions: actions)
                  else
                    entry,
              ];
            });
          } else {
            controller?.updateUserActions(item.id, actions);
          }
        },
      ),
    );
  }

  Future<void> _handleRecheck(InteractionHistoryController? controller) async {
    if (widget.onRecheck != null) {
      widget.onRecheck!();
      return;
    }
    final meds = MedicationScope.maybeOf(context);
    if (controller == null || meds == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Chưa thể kiểm tra tương tác khi chưa tải tủ thuốc.'),
        ),
      );
      return;
    }
    final ok = await controller.recheckNow(meds);
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    if (ok) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Đã cập nhật kết quả kiểm tra tương tác.'),
          backgroundColor: Color(0xFF01554F),
          duration: Duration(seconds: 2),
        ),
      );
    } else if (controller.recheckError case final err?) {
      messenger.showSnackBar(SnackBar(content: Text(err)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = InteractionHistoryScope.maybeOf(context);
    final items = _resolveItems(controller);
    final filtered = _filter(items);
    final totalChecks = items.length;
    final attentionCount = items.where((i) => !i.isSafe).length;
    final safeCount = items.where((i) => i.isSafe).length;
    final isLoading = widget.initialItems == null &&
        (controller?.loading ?? false) &&
        items.isEmpty;
    final isRechecking = controller?.rechecking ?? false;

    // Phân nhóm theo tháng (giờ Việt Nam UTC+7).
    final groups = <String, List<InteractionHistoryItem>>{};
    for (final item in filtered) {
      final vn = HistoryFormat.vietnam(item.checkedAt);
      final key = 'THÁNG ${vn.month}, ${vn.year}';
      groups.putIfAbsent(key, () => []).add(item);
    }

    return Scaffold(
      backgroundColor: const Color(0xFFFCFCFC),
      appBar: AppBar(
        backgroundColor: const Color(0xFFFCFCFC),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        leadingWidth: 72,
        leading: Padding(
          padding: const EdgeInsets.only(left: 20),
          child: Center(
            child: Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(
                color: Color(0xFFE7F3F1),
                shape: BoxShape.circle,
              ),
              child: IconButton(
                padding: EdgeInsets.zero,
                icon: const Icon(
                  Icons.chevron_left,
                  color: Color(0xFF01554F),
                  size: 24,
                ),
                onPressed: () => Navigator.maybePop(context),
              ),
            ),
          ),
        ),
        title: const Text(
          'Lịch sử kiểm tra',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: Color(0xFF211D1D),
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : items.isEmpty
                      ? ListView(
                          padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
                          children: [
                            _buildFullEmptyState(),
                          ],
                        )
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                          children: [
                            // 1. Summary Card (Figma Mint Card)
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(18),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE7F3F1),
                                borderRadius: BorderRadius.circular(16),
                                border:
                                    Border.all(color: const Color(0xFFC7E3DF)),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '$totalChecks',
                                          style: const TextStyle(
                                            fontSize: 26,
                                            fontWeight: FontWeight.w800,
                                            color: Color(0xFF01554F),
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        const Text(
                                          'Lần kiểm tra',
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: Color(0xFF5B6169),
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Container(
                                    width: 1,
                                    height: 38,
                                    color: const Color(0xFFB5DCD7),
                                  ),
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.only(left: 20),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '$attentionCount',
                                            style: const TextStyle(
                                              fontSize: 26,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFFD97706),
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          const Text(
                                            'Cần theo dõi',
                                            style: TextStyle(
                                              fontSize: 13,
                                              color: Color(0xFF5B6169),
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 18),

                            // 2. Filter Pills
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: InteractionFilter.values.map((filter) {
                                  final isSelected = _currentFilter == filter;
                                  final count = switch (filter) {
                                    InteractionFilter.all => totalChecks,
                                    InteractionFilter.needAttention =>
                                      attentionCount,
                                    InteractionFilter.safe => safeCount,
                                  };
                                  return Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: ChoiceChip(
                                      label: Text('${filter.label} ($count)'),
                                      selected: isSelected,
                                      onSelected: (_) => setState(
                                          () => _currentFilter = filter),
                                      selectedColor: const Color(0xFF01554F),
                                      backgroundColor: Colors.white,
                                      side: BorderSide(
                                        color: isSelected
                                            ? const Color(0xFF01554F)
                                            : const Color(0xFFE4E4E1),
                                      ),
                                      labelStyle: TextStyle(
                                        fontSize: 13,
                                        fontWeight: isSelected
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        color: isSelected
                                            ? Colors.white
                                            : const Color(0xFF5B6169),
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(9999),
                                      ),
                                      showCheckmark: false,
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                            const SizedBox(height: 20),

                            // 3. History Groups
                            if (filtered.isEmpty)
                              _buildFilteredEmptyState()
                            else
                              for (final entry in groups.entries) ...[
                                Text(
                                  entry.key,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.5,
                                    color: Color(0xFF254A45),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                for (final item in entry.value) ...[
                                  _buildHistoryCard(item, controller),
                                  const SizedBox(height: 12),
                                ],
                                const SizedBox(height: 12),
                              ],
                          ],
                        ),
            ),

            // 4. Bottom Sticky Action
            Container(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              decoration: BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 10,
                    offset: const Offset(0, -4),
                  ),
                ],
              ),
              child: SizedBox(
                width: double.infinity,
                height: 50,
                child: FilledButton.icon(
                  key: const Key('interaction-recheck-button'),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF01554F),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed:
                      isRechecking ? null : () => _handleRecheck(controller),
                  icon: isRechecking
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.sync, size: 20),
                  label: Text(
                    isRechecking ? 'Đang kiểm tra…' : 'Kiểm tra lại ngay',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// S06e-empty · Trạng thái chưa có lần kiểm tra nào (Figma node-id=846-18296).
  Widget _buildFullEmptyState() {
    return Container(
      key: const Key('interaction-history-empty-state'),
      padding: const EdgeInsets.symmetric(vertical: 56, horizontal: 24),
      alignment: Alignment.center,
      child: Column(
        children: [
          Container(
            width: 68,
            height: 68,
            decoration: const BoxDecoration(
              color: Color(0xFFE7F3F1),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.shield_outlined,
              color: Color(0xFF01554F),
              size: 32,
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'Chưa có lịch sử kiểm tra',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: Color(0xFF211D1D),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Mỗi lần kiểm tra tương tác khi thêm, sửa thuốc hoặc bấm "Kiểm tra lại ngay" sẽ được lưu tại đây để bạn theo dõi.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              color: Color(0xFF5B6169),
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilteredEmptyState() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      alignment: Alignment.center,
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: const BoxDecoration(
              color: Color(0xFFE7F3F1),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.shield_outlined,
              color: Color(0xFF01554F),
              size: 28,
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Không có lịch sử phù hợp',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: Color(0xFF211D1D),
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Bạn chưa có lần kiểm tra nào thuộc bộ lọc này.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: Color(0xFF5B6169),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryCard(
    InteractionHistoryItem item,
    InteractionHistoryController? controller,
  ) {
    final vn = HistoryFormat.vietnam(item.checkedAt);
    final day = vn.day.toString().padLeft(2, '0');
    final month = vn.month.toString().padLeft(2, '0');
    final year = vn.year;
    final hour = vn.hour.toString().padLeft(2, '0');
    final minute = vn.minute.toString().padLeft(2, '0');
    final dateStr = '$day/$month/$year lúc $hour:$minute';

    return InkWell(
      onTap: () => _openDetail(item, controller),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE4E4E1)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Row 1: Timestamp & Badge
            Row(
              children: [
                Expanded(
                  child: Text(
                    dateStr,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF5B6169),
                    ),
                  ),
                ),
                _buildSeverityChip(item),
              ],
            ),
            const SizedBox(height: 10),

            // Row 2: Drug interaction summary (tách rõ 3 trạng thái theo QD-37)
            if (item.hasIssues) ...[
              for (final finding in item.findings) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(
                        Icons.warning_amber_rounded,
                        size: 16,
                        color: Color(0xFFD97706),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${finding.ingredientAName} ⇄ ${finding.ingredientBName}',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF211D1D),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
              ],
            ] else if (item.isInsufficientData) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 2),
                    child: Icon(
                      Icons.info_outline,
                      size: 16,
                      color: Color(0xFFD97706),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      item.insufficientDataMedications.isNotEmpty
                          ? 'Chưa đủ dữ liệu hoạt chất: ${item.insufficientDataMedications.map((m) => m.medicationName).join(', ')}'
                          : 'Chưa đủ dữ liệu hoạt chất để kết luận an toàn',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF92400E),
                      ),
                    ),
                  ),
                ],
              ),
            ] else ...[
              const Row(
                children: [
                  Icon(
                    Icons.check_circle_outline,
                    size: 16,
                    color: Color(0xFF16A34A),
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Không phát hiện tương tác nguy cơ',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF16A34A),
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 8),

            // Row 3: Footer count & Chevron
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${item.medicationCount} loại thuốc kiểm tra',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF7A7F85),
                    ),
                  ),
                ),
                const Text(
                  'Chi tiết',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF01554F),
                  ),
                ),
                const Icon(
                  Icons.chevron_right,
                  size: 18,
                  color: Color(0xFF01554F),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSeverityChip(InteractionHistoryItem item) {
    if (item.isSafe) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFFE8F7EE),
          borderRadius: BorderRadius.circular(9999),
          border: Border.all(color: const Color(0xFFB7E4C7)),
        ),
        child: const Text(
          'An toàn',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: Color(0xFF16A34A),
          ),
        ),
      );
    }

    if (!item.hasIssues && item.isInsufficientData) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFFFEF3E2),
          borderRadius: BorderRadius.circular(9999),
          border: Border.all(color: const Color(0xFFFDE68A)),
        ),
        child: const Text(
          'Chưa đủ dữ liệu',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: Color(0xFFD97706),
          ),
        ),
      );
    }

    final level = item.maxSeverity;
    final isDanger = level >= 4;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: isDanger ? const Color(0xFFFDECEC) : const Color(0xFFFEF3E2),
        borderRadius: BorderRadius.circular(9999),
        border: Border.all(
          color: isDanger ? const Color(0xFFFCA5A5) : const Color(0xFFFDE68A),
        ),
      ),
      child: Text(
        isDanger ? 'Mức 4: Chống chỉ định' : 'Mức $level: Cần theo dõi',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: isDanger ? const Color(0xFFDC2626) : const Color(0xFFD97706),
        ),
      ),
    );
  }
}

/// S06e-1 · Chi tiết lần kiểm tra (Figma node-id=846-18119)
class InteractionDetailSheet extends StatefulWidget {
  const InteractionDetailSheet({
    super.key,
    required this.item,
    this.onActionsChanged,
  });

  final InteractionHistoryItem item;
  final ValueChanged<List<String>>? onActionsChanged;

  @override
  State<InteractionDetailSheet> createState() => _InteractionDetailSheetState();
}

class _InteractionDetailSheetState extends State<InteractionDetailSheet> {
  late final Set<String> _selectedActions =
      Set<String>.from(widget.item.userActions);

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final vn = HistoryFormat.vietnam(item.checkedAt);
    final day = vn.day.toString().padLeft(2, '0');
    final month = vn.month.toString().padLeft(2, '0');
    final year = vn.year;
    final hour = vn.hour.toString().padLeft(2, '0');
    final minute = vn.minute.toString().padLeft(2, '0');
    final dateStr = '$day/$month/$year · $hour:$minute';

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.9,
      ),
      decoration: const BoxDecoration(
        color: Color(0xFFFCFCFC),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      child: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Handle bar
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFDCDCDA),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Header Row
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Chi tiết lần kiểm tra',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF211D1D),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$dateStr · ${item.medicationCount} loại thuốc',
                          style: const TextStyle(
                            fontSize: 13,
                            color: Color(0xFF5B6169),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Color(0xFF5B6169)),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Findings, Insufficient Data or Safe Box
              if (item.findings.isEmpty && !item.isInsufficientData)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8F7EE),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFB7E4C7)),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.check_circle,
                        color: Color(0xFF16A34A),
                        size: 24,
                      ),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Không phát hiện tương tác nguy cơ nào giữa các thuốc trong lần kiểm tra này.',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF16A34A),
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else ...[
                for (final finding in item.findings) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF3E2),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFFDE68A)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${finding.ingredientAName} ⇄ ${finding.ingredientBName}',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF211D1D),
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFDECEC),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'Mức độ ${finding.severityLevel}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFFDC2626),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          finding.warningMessage,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF92400E),
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          finding.description,
                          style: const TextStyle(
                            fontSize: 13,
                            color: Color(0xFF5B6169),
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                if (item.isInsufficientData ||
                    item.insufficientDataMedications.isNotEmpty) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF3E2),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFFDE68A)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(
                              Icons.info_outline,
                              color: Color(0xFFD97706),
                              size: 20,
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Không đủ dữ liệu hoạt chất',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF92400E),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Một số thuốc chưa đủ dữ liệu hoạt chất trong danh mục nên hệ thống chưa thể kết luận an toàn tuyệt đối.',
                          style: TextStyle(
                            fontSize: 13,
                            color: Color(0xFF5B6169),
                            height: 1.4,
                          ),
                        ),
                        for (final m in item.insufficientDataMedications) ...[
                          const SizedBox(height: 6),
                          Text(
                            '• ${m.medicationName}${m.reason.isNotEmpty ? ': ${m.reason}' : ''}',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF211D1D),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ],

              // Section: Bạn đã làm gì?
              const Text(
                'BẠN ĐÃ LÀM GÌ?',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                  color: Color(0xFF254A45),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildActionChip('Đã hỏi ý kiến bác sĩ'),
                  _buildActionChip('Đã giãn cách giờ uống'),
                  _buildActionChip('Tạm hoãn dùng'),
                  _buildActionChip('Theo dõi triệu chứng'),
                ],
              ),
              const SizedBox(height: 20),

              // List of medications checked
              const Text(
                'DANH SÁCH THUỐC TRONG LẦN KIỂM TRA',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                  color: Color(0xFF254A45),
                ),
              ),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE4E4E1)),
                ),
                child: Column(
                  children: [
                    if (item.allMedicationNames.isEmpty)
                      const Padding(
                        padding:
                            EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        child: Text(
                          'Không có danh sách tên thuốc chi tiết.',
                          style: TextStyle(
                            fontSize: 13,
                            color: Color(0xFF5B6169),
                          ),
                        ),
                      )
                    else
                      for (int i = 0; i < item.allMedicationNames.length; i++) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.medication_outlined,
                                size: 20,
                                color: Color(0xFF01554F),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  item.allMedicationNames[i],
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF211D1D),
                                  ),
                                ),
                              ),
                              const Icon(
                                Icons.check,
                                size: 18,
                                color: Color(0xFF16A34A),
                              ),
                            ],
                          ),
                        ),
                        if (i < item.allMedicationNames.length - 1)
                          const Divider(height: 1, color: Color(0xFFE4E4E1)),
                      ],
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // NFR03 Disclaimer
              Text(
                item.disclaimer.isNotEmpty ? item.disclaimer : nfr03Disclaimer,
                style: const TextStyle(
                  fontSize: 11,
                  color: Color(0xFF7A7F85),
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActionChip(String label) {
    final isSelected = _selectedActions.contains(label);
    return FilterChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (val) {
        setState(() {
          if (val) {
            _selectedActions.add(label);
          } else {
            _selectedActions.remove(label);
          }
        });
        widget.onActionsChanged?.call(
          List<String>.unmodifiable(_selectedActions),
        );
      },
      selectedColor: const Color(0xFFE7F3F1),
      checkmarkColor: const Color(0xFF01554F),
      backgroundColor: Colors.white,
      side: BorderSide(
        color: isSelected ? const Color(0xFF01554F) : const Color(0xFFE4E4E1),
      ),
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
        color: isSelected ? const Color(0xFF01554F) : const Color(0xFF5B6169),
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(9999),
      ),
    );
  }
}
