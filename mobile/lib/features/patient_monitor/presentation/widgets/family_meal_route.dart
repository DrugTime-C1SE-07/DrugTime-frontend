import 'package:flutter/material.dart';

import '../patient_monitor_controller.dart';
import 'lost_access_view.dart';
import 'monitor_palette.dart';

/// Giữ route gợi ý bữa ăn của người thân qua lúc ra nền / mất mạng: khi không khả dụng thì
/// bỏ nội dung khỏi cây (QD-29), khả dụng lại thì [builder] dựng lại và đọc từ server.
class FamilyMealRoute extends StatefulWidget {
  const FamilyMealRoute(
      {super.key,
      required this.controller,
      required this.name,
      required this.builder});

  final PatientMonitorController controller;
  final String name;

  /// Gọi đúng một lần cho mỗi phiên khả dụng.
  final Widget Function() builder;

  @override
  State<FamilyMealRoute> createState() => _FamilyMealRouteState();
}

class _FamilyMealRouteState extends State<FamilyMealRoute> {
  late int _revision = widget.controller.sessionRevision;
  Widget? _child;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    final revision = widget.controller.sessionRevision;
    if (revision == _revision) return;
    _revision = revision;
    _child = null;
    // Đóng màn con (phân tích, chi tiết món) sau khi nội dung cũ đã rời cây, để phần chạy
    // tiếp của nó thấy `!mounted` và không tự đóng route này. Đăng ký từ listener nên chạy
    // trước việc khởi động của nội dung mới.
    // Route có tên là màn của app (vd nhắc liều), không phải màn con bữa ăn: dừng ở đó.
    // shortcut: màn con nằm dưới một màn của app thì không được đóng; cần navigator riêng
    // cho luồng bữa ăn nếu trường hợp này xảy ra thật.
    final own = ModalRoute.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && own != null && own.isActive && !own.isCurrent) {
        Navigator.of(context).popUntil(
            (route) => identical(route, own) || route.settings.name != null);
      }
    });
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.controller.ready) {
      return Scaffold(
        backgroundColor: MonitorColors.canvas,
        body: SafeArea(
          child: LostAccessView(
              name: widget.name,
              signedIn: false,
              onBack: () => Navigator.of(context).maybePop()),
        ),
      );
    }
    return KeyedSubtree(
        key: ValueKey(_revision), child: _child ??= widget.builder());
  }
}
