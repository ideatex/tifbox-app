import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'widgets/feedback.dart';

/// The contact details the TIFBOX website publishes.
const supportWhatsApp = '+919024345226';
const supportPhone = '+919024345226';
const supportEmail = 'tifboxoffical.info@gmail.com';
const siteUrl = 'https://tifbox.in';
const appVersion = '1.0.0';

/// Opens a page of the TIFBOX website, such as `/terms`.
Future<void> openSite(BuildContext context, String path) => _open(context, Uri.parse('$siteUrl$path'), 'Could not open the page');

Future<void> sendEmail(BuildContext context, String to, {String subject = 'TIFBOX app'}) =>
    _open(context, Uri.parse('mailto:$to?subject=${Uri.encodeComponent(subject)}'), 'No email app found');

/// Opens the dialer.
Future<void> callNumber(BuildContext context, String phone) => _open(context, Uri(scheme: 'tel', path: phone), 'Could not open the dialer');

/// Opens a UPI app with the payment filled in.
Future<void> openUpi(BuildContext context, Uri link) => _open(context, link, 'No UPI app opened. Copy the UPI ID and pay in your UPI app.');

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
