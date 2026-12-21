import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'widgets/feedback.dart';

/// Opens the dialer.
Future<void> callNumber(BuildContext context, String phone) => _open(context, Uri(scheme: 'tel', path: phone), 'Could not open the dialer');

/// Opens a WhatsApp chat with a prefilled message.
Future<void> openWhatsApp(BuildContext context, String phone, {String text = 'Hi! I found your kitchen on TIFBOX.'}) {
  final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
  return _open(context, Uri.parse('https://wa.me/$digits?text=${Uri.encodeComponent(text)}'), 'WhatsApp is not installed');
}

Future<void> openMaps(BuildContext context, String query) =>
    _open(context, Uri.parse('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(query)}'), 'Could not open maps');

Future<void> _open(BuildContext context, Uri uri, String error) async {
  try {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) showTSnack(context, error, tone: SnackTone.error);
  } catch (_) {
    if (context.mounted) showTSnack(context, error, tone: SnackTone.error);
  }
}
