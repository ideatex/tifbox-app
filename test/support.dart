import 'dart:io';

import 'package:flutter/services.dart';
import 'package:tifbox/core/tokens.dart';

/// Loads the bundled brand fonts and Material Icons into the test engine, so
/// text and icon widths match a real device.
Future<void> loadAppFonts() async {
  Future<void> load(String family, List<String> files) async {
    final l = FontLoader(family);
    for (final f in files) {
      l.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
    }
    await l.load();
  }

  await load(TText.rcbFamily, ['assets/fonts/RadioCanadaBig-SemiBold.ttf', 'assets/fonts/RadioCanadaBig-Bold.ttf']);
  await load(TText.rhtFamily, ['assets/fonts/RedHatText-Regular.ttf', 'assets/fonts/RedHatText-Medium.ttf', 'assets/fonts/RedHatText-SemiBold.ttf', 'assets/fonts/RedHatText-Bold.ttf']);
  await load(TText.monoFamily, ['assets/fonts/SourceCodePro-SemiBold.ttf']);
  await load(TText.fallback.first, ['assets/fonts/NotoSans-Regular.ttf', 'assets/fonts/NotoSans-Bold.ttf']);
  final sdk = Platform.environment['FLUTTER_ROOT'] ?? '';
  final icons = File('$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) await load('MaterialIcons', [icons.path]);
}
