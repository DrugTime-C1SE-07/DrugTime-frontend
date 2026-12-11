import 'package:flutter/services.dart';

/// Nạp Inter thật cho test để đo chữ đúng như trên máy (font mặc định của test là Ahem).
Future<void> loadInterFont() async {
  final fonts = FontLoader('Inter');
  for (final style in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    fonts.addFont(rootBundle.load('assets/fonts/Inter-$style.ttf'));
  }
  await fonts.load();
}
