
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'ui.dart';

/// Asks for a photo from the camera or the gallery. Null when nothing usable
/// was chosen; the reason has then been shown.
Future<({Uint8List bytes, String type})?> pickPhoto(BuildContext context, {required String title, String? subtitle, bool camera = true}) async {
  final source = !camera
      ? ImageSource.gallery
      : await showTSheet<ImageSource>(context, title: title, subtitle: subtitle, builder: (ctx) => Column(children: [
          TListTile(icon: TIcons.camera, title: 'Take a photo', inset: false, onTap: () => Navigator.pop(ctx, ImageSource.camera)),
          TListTile(icon: TIcons.photos, title: 'Choose from this phone', inset: false, onTap: () => Navigator.pop(ctx, ImageSource.gallery)),
        ]));
  if (source == null) return null;
  final XFile? file;
  try {
    // Large enough for a full-width photo, small enough for a slow network.
    file = await ImagePicker().pickImage(source: source, maxWidth: 1600, maxHeight: 1600, imageQuality: 82);
  } on PlatformException {
    if (context.mounted) showTSnack(context, 'The app has no access to your photos or camera. Allow it in the phone settings.', tone: SnackTone.error);
    return null;
  }
  if (file == null) return null;
  final bytes = await file.readAsBytes();
  if (!context.mounted) return null;
  final type = photoType(bytes);
  if (type == null || bytes.length > 5 * 1024 * 1024) {
    showTSnack(context, type == null ? 'Please choose a JPG or PNG photo.' : 'That photo is too large. Please choose one under 5 MB.', tone: SnackTone.error);
    return null;
  }
  return (bytes: bytes, type: type);
}

/// What the file really is, whatever its name says.
String? photoType(Uint8List b) => b.length < 5
    ? null
    : b[0] == 0x89 && b[1] == 0x50
        ? 'image/png'
        : b[0] == 0xFF && b[1] == 0xD8
            ? 'image/jpeg'
            : null;
