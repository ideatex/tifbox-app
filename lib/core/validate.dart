// One place for the rules every form uses. The database checks the same rules
// again (the database file in supabase/migrations), so nothing depends on the app.
import 'package:flutter/services.dart';

/// The 10 digits of an Indian mobile number, however it was typed, or null.
String? mobileDigits(String? v) {
  final s = (v ?? '').replaceAll(RegExp(r'[\s()+.-]'), '');
  return RegExp(r'^(0091|91|0)?[6-9]\d{9}$').hasMatch(s) ? s.substring(s.length - 10) : null;
}

/// "+91 98765 43210", to show a number.
String mobileText(String? v) => switch (mobileDigits(v)) { final d? => '+91 ${d.substring(0, 5)} ${d.substring(5)}', _ => v?.trim() ?? '' };

/// One space between words and none around them.
String tidy(String? v) => (v ?? '').trim().replaceAll(RegExp(r'\s+'), ' ');

/// Each check returns what is wrong in plain words, or null.
abstract final class Check {
  static String? mobile(String? v) => (v ?? '').trim().isEmpty ? 'Enter the mobile number' : mobileDigits(v) == null ? 'Enter a valid 10-digit mobile number' : null;

  /// Any script is fine. Digits, symbols and emoji are not.
  static String? name(String? v) {
    final s = tidy(v);
    if (s.isEmpty) return 'Enter the full name';
    if (s.length > 60) return 'Use 60 letters or fewer';
    if (RegExp(r'''[0-9<>@#$%^&*_=+{}|\\/:;"!?~`(),\[\]\x01-\x1f]''').hasMatch(s) || s.runes.any((r) => r >= 0x1F000 && r <= 0x1FAFF)) return 'Use letters only';
    if (s.replaceAll(RegExp(r"[\s.'’-]"), '').length < 2 || s.toLowerCase() == 'new user') return 'Enter the full name';
    return null;
  }

  /// Optional: nothing typed is fine.
  static String? email(String? v) {
    final s = (v ?? '').trim();
    return s.isEmpty || s.length <= 120 && RegExp(r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}$').hasMatch(s) ? null : 'Enter a valid email, such as name@example.com';
  }

  static String? address(String? v) {
    final s = tidy(v);
    if (s.isEmpty) return 'Enter the flat, building and street';
    if (s.length < 4 || !RegExp(r'[^\s0-9.,/#-]').hasMatch(s)) return 'Add the building and street too';
    return s.length > 200 ? 'Use 200 letters or fewer' : null;
  }

  static String? landmark(String? v) => tidy(v).length > 100 ? 'Use 100 letters or fewer' : null;

  /// Optional where the map already gives it.
  static String? pincode(String? v) => (v ?? '').trim().isEmpty || RegExp(r'^[1-9]\d{5}$').hasMatch(v!.trim()) ? null : 'Enter a 6-digit pincode';

  static String? message(String? v) => tidy(v).length < 10 ? 'Please write a few more words' : (v!.trim().length > 1000 ? 'Use 1,000 letters or fewer' : null);

  /// The number a UPI app shows for a finished payment (UTR).
  static String? upiReference(String? v) => RegExp(r'^\d{12}$').hasMatch((v ?? '').replaceAll(RegExp(r'\s'), '')) ? null : 'Enter all 12 digits';

  static String? upiId(String? v) => RegExp(r'^[a-zA-Z0-9._-]{2,64}@[a-zA-Z][a-zA-Z0-9]{1,31}$').hasMatch((v ?? '').trim()) ? null : 'Enter a valid UPI ID, such as name@bank';

  static String? code(String? v) => RegExp(r'^\d{6}$').hasMatch(v ?? '') ? null : 'Enter all 6 digits';
}

/// Keeps a mobile field to 10 digits. A pasted or autofilled "+91 98765 43210"
/// loses its country code instead of its last digits.
class MobileFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue now) {
    var d = now.text.replaceAll(RegExp(r'\D'), '');
    if (d.length > 10) d = mobileDigits(d) ?? d.substring(0, 10);
    if (d == now.text) return now;
    return TextEditingValue(text: d, selection: TextSelection.collapsed(offset: d.length));
  }
}
