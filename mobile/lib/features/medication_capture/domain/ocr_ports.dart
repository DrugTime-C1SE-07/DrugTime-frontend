import 'dart:typed_data';
import 'ocr_models.dart';

abstract interface class OcrTextReader {
  Future<String> recognize(Uint8List jpeg,
      {required bool Function() isCurrent,
      required void Function() onRecognizing});
}

abstract interface class OcrMatchingRepository {
  /// Gửi bằng phiên đang đăng nhập (token lấy và refresh ở [ApiClient]).
  Future<OcrMatchResult> match(String text, {int limit = 5});
}
