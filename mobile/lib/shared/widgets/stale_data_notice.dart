import 'package:flutter/material.dart';

import '../../app/theme/app_theme.dart';

/// Lần làm mới ngầm thất bại nhưng dữ liệu cũ vẫn đang hiện: báo nhẹ, không chặn thao tác.
class StaleDataNotice extends StatelessWidget {
  const StaleDataNotice({super.key, this.onRetry});

  static const message = 'Chưa cập nhật được · kéo xuống để thử lại';

  /// Chạm vào dòng để thử lại; `null` thì chỉ hiện chữ.
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    const row = Padding(
      padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(children: [
        Icon(Icons.cloud_off_outlined, size: 16, color: AppColors.inkMuted),
        SizedBox(width: AppSpacing.xs),
        Expanded(child: Text(message, style: AppTextStyles.caption)),
      ]),
    );
    return Semantics(
      key: const Key('stale-data-notice'),
      liveRegion: true,
      button: onRetry != null,
      child: onRetry == null ? row : InkWell(onTap: onRetry, child: row),
    );
  }
}
