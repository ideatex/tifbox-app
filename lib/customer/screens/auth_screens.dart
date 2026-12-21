import 'dart:async';

import 'package:flutter/services.dart';

import '../../core/ui.dart';
import '../../data/app_state.dart';
import 'shell.dart';

/// After auth: return `true` to the caller (checkout gate) or open the app.
void _finishAuth(BuildContext context, bool returnResult) {
  context.appRead.update(() => context.appRead.loggedIn = true);
  if (returnResult) {
    Navigator.of(context).popUntil((r) => r.settings.name == 'auth-gate' || r.isFirst);
    if (Navigator.of(context).canPop()) Navigator.of(context).pop(true);
  } else {
    context.resetTo(const CustomerShell());
  }
}

/// Opens login as a gate (e.g. before placing an order). Resolves to true
/// when the user is signed in.
Future<bool> ensureLoggedIn(BuildContext context) async {
  if (context.appRead.loggedIn) return true;
  final r = await Navigator.of(context).push<bool>(MaterialPageRoute(settings: const RouteSettings(name: 'auth-gate'), builder: (_) => const LoginScreen(returnResult: true)));
  if (!context.mounted) return r ?? false;
  return r ?? context.appRead.loggedIn;
}

class _AuthScaffold extends StatelessWidget {
  const _AuthScaffold({required this.children, this.title, this.icon, this.heading, this.body, this.bodySpan, this.footer});
  final String? title;
  final IconData? icon;
  final String? heading;
  final String? body;

  /// Rich version of [body], for copy with a highlighted value.
  final InlineSpan? bodySpan;
  final List<Widget> children;
  final Widget? footer;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: TColors.surface,
        appBar: TAppBar(title: title, background: TColors.surface),
        body: SafeArea(
          top: false,
          child: Column(children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(TSpace.page, TSpace.sm, TSpace.page, TSpace.xl),
                child: AutofillGroup(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (icon != null) ...[IconWell(icon!, size: 64, background: TColors.secondaryContainer), const SizedBox(height: TSpace.lg)],
                    if (heading != null) Text(heading!, style: TText.display),
                    if (body != null) ...[const SizedBox(height: TSpace.sm), Text(body!, style: TText.bodyLg.muted)],
                    if (bodySpan != null) ...[const SizedBox(height: TSpace.sm), Text.rich(bodySpan!, style: TText.bodyLg.muted)],
                    SizedBox(height: bodySpan == null ? TSpace.xl : TSpace.xs),
                    ...children,
                  ]),
                ),
              ),
            ),
            if (footer != null) Padding(padding: const EdgeInsets.only(bottom: TSpace.md), child: footer),
          ]),
        ),
      );
}

String? _required(String? v, String msg) => (v == null || v.trim().isEmpty) ? msg : null;

String? _idValidator(String? v) {
  final r = _required(v, 'Enter your mobile number or email');
  if (r != null) return r;
  final s = v!.trim();
  final isPhone = RegExp(r'^[6-9]\d{9}$').hasMatch(s.replaceAll(' ', '').replaceFirst('+91', ''));
  final isEmail = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(s);
  return isPhone || isEmail ? null : 'Enter a valid 10-digit mobile number or email';
}

// ============================================================ 07 Login

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.returnResult = false});
  final bool returnResult;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _id = TextEditingController(text: '9876543210');
  final _pw = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _id.dispose();
    _pw.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!_form.currentState!.validate()) {
      HapticFeedback.heavyImpact();
      return;
    }
    setState(() => _busy = true);
    try {
      await context.api.login();
      if (mounted) _finishAuth(context, widget.returnResult);
    } catch (e) {
      if (mounted) showTSnack(context, '$e', tone: SnackTone.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => _AuthScaffold(
        footer: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text('New to TIFBOX? ', style: TText.body.muted),
          TButton.text('Create an account', onPressed: () => context.push(RegisterScreen(returnResult: widget.returnResult))),
        ]),
        children: [
          // On short phones both sign-in buttons matter more than the logo.
          if (MediaQuery.sizeOf(context).height >= 720) ...const [TifboxLogo(size: 44), SizedBox(height: TSpace.xl)],
          Text('Welcome back', style: TText.display),
          const SizedBox(height: TSpace.sm),
          Text('Sign in with your mobile number or email to manage your daily tiffins and active orders.', style: TText.bodyLg.muted),
          const SizedBox(height: TSpace.xl),
          Form(
            key: _form,
            child: Column(children: [
              TTextField(
                label: 'Mobile Number or Email',
                hint: 'Enter mobile number or email',
                icon: Icons.person_rounded,
                controller: _id,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.telephoneNumber, AutofillHints.email],
                validator: _idValidator,
              ),
              const SizedBox(height: TSpace.lg),
              PasswordField(
                controller: _pw,
                validator: (v) => (v == null || v.length < 8) ? 'Password must be at least 8 characters' : null,
              ),
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [TButton.text('Forgot password?', edge: TButtonEdge.end, onPressed: () => context.push(const ForgotPasswordScreen()))]),
            ]),
          ),
          const SizedBox(height: TSpace.sm),
          TButton('Login to TIFBOX', loading: _busy, onPressed: _login),
          const SizedBox(height: TSpace.md),
          TButton.secondary('Login with Mobile OTP', icon: Icons.sms_rounded, onPressed: () {
            if (_idValidator(_id.text) != null) {
              _form.currentState!.validate();
              return;
            }
            context.push(OtpScreen(phone: _id.text, returnResult: widget.returnResult));
          }),
        ],
      );
}

// ============================================================ 08 Registration

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key, this.returnResult = false});
  final bool returnResult;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _phone = TextEditingController();
  bool _agree = true;

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _AuthScaffold(
        title: 'Create Account',
        heading: 'Join TIFBOX',
        body: 'Get fresh, home-style meals from verified neighborhood kitchens delivered daily.',
        footer: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text('Already have an account? ', style: TText.body.muted),
          TButton.text('Sign in', onPressed: () => Navigator.pop(context)),
        ]),
        children: [
          Form(
            key: _form,
            child: Column(children: [
              TTextField(label: 'Full Name', hint: 'Enter your full name', icon: Icons.badge_rounded, textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.name], validator: (v) => _required(v, 'Enter your name')),
              const SizedBox(height: TSpace.lg),
              TTextField(
                label: 'Mobile Number',
                hint: '10-digit mobile number',
                prefixText: '+91',
                icon: Icons.phone_android_rounded,
                controller: _phone,
                keyboardType: TextInputType.phone,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
                autofillHints: const [AutofillHints.telephoneNumberNational],
                validator: (v) => RegExp(r'^[6-9]\d{9}$').hasMatch(v ?? '') ? null : 'Enter a valid 10-digit mobile number',
              ),
              const SizedBox(height: TSpace.lg),
              TTextField(label: 'Email Address', hint: 'you@example.com', icon: Icons.mail_rounded, keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  validator: (v) => (v == null || v.isEmpty || RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v)) ? null : 'Enter a valid email'),
              const SizedBox(height: TSpace.lg),
              PasswordField(hint: 'Minimum 8 characters', validator: (v) => (v == null || v.length < 8) ? 'Use at least 8 characters' : null),
            ]),
          ),
          const SizedBox(height: TSpace.lg),
          TCheckTile(value: _agree, onChanged: (v) => setState(() => _agree = v), child: Text.rich(TextSpan(style: TText.bodySm.muted, children: [
                    const TextSpan(text: "By creating an account, you agree to TIFBOX's "),
                    TextSpan(text: 'Terms of Service', style: TText.bodySm.brand),
                    const TextSpan(text: ' and '),
                    TextSpan(text: 'Privacy Policy', style: TText.bodySm.brand),
                    const TextSpan(text: '.'),
                  ]))),
          const SizedBox(height: TSpace.lg),
          TButton('Create Account & Verify OTP', onPressed: !_agree
              ? null
              : () {
                  if (_form.currentState!.validate()) {
                    context.push(OtpScreen(phone: '+91 ${_phone.text}', returnResult: widget.returnResult));
                  } else {
                    HapticFeedback.heavyImpact();
                  }
                }),
        ],
      );
}

// ============================================================ 09 OTP

class OtpScreen extends StatefulWidget {
  const OtpScreen({super.key, required this.phone, this.returnResult = false, this.forReset = false});
  final String phone;
  final bool returnResult;
  final bool forReset;

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  int _seconds = 30;
  Timer? _timer;
  String _code = '';
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  void _start() {
    _timer?.cancel();
    setState(() => _seconds = 30);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_seconds <= 1) t.cancel();
      if (mounted) setState(() => _seconds--);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _verify() async {
    if (_code.length < 6) {
      setState(() => _error = 'Enter all 6 digits');
      return;
    }
    setState(() => _busy = true);
    await Future<void>.delayed(const Duration(milliseconds: 700));
    if (!mounted) return;
    setState(() => _busy = false);
    // Demo rule: 000000 is rejected so the error state can be seen.
    if (_code == '000000') {
      setState(() => _error = 'Incorrect code. 2 attempts left.');
      return;
    }
    if (widget.forReset) {
      context.replace(const ResetPasswordScreen());
    } else {
      _finishAuth(context, widget.returnResult);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mm = '00:${_seconds.clamp(0, 59).toString().padLeft(2, '0')}';
    return _AuthScaffold(
      title: 'Verification',
      icon: Icons.sms_rounded,
      heading: 'Enter 6-digit OTP',
      footer: Padding(padding: const EdgeInsets.symmetric(horizontal: TSpace.page), child: TButton('Verify & Continue', loading: _busy, onPressed: _verify)),
      bodySpan: TextSpan(children: [
        const TextSpan(text: 'We sent a verification code to '),
        TextSpan(text: widget.phone.replaceAll(' ', '\u00A0'), style: TText.titleMd),
        const TextSpan(text: '. '),
      ]),
      children: [
        Align(alignment: Alignment.centerLeft, child: TButton.text('Change number', edge: TButtonEdge.start, onPressed: () => Navigator.pop(context))),
        const SizedBox(height: TSpace.lg),
        OtpInput(
          error: _error,
          onChanged: (v) => setState(() {
            _code = v;
            if (_error != null && v.length < 6) _error = null;
          }),
          onCompleted: (v) {
            _code = v;
            _verify();
          },
        ),
        const SizedBox(height: TSpace.xl),
        Center(
          child: Column(children: [
            Text("Didn't receive the code?", style: TText.body.muted),
            AnimatedSwitcher(
              duration: TMotion.stateChange,
              child: _seconds > 0
                  ? Padding(key: const ValueKey('t'), padding: const EdgeInsets.symmetric(vertical: TSpace.md), child: Text('Resend OTP ($mm)', style: TText.label.muted))
                  : TButton.text('Resend OTP', key: const ValueKey('r'), icon: Icons.refresh_rounded, onPressed: () {
                      _start();
                      showTSnack(context, 'A new code was sent to ${widget.phone}', tone: SnackTone.success);
                    }),
            ),
            const SizedBox(height: TSpace.sm),
            Text('Tip: any 6 digits work in this demo; 000000 shows the error state.', style: TText.bodySm.muted, textAlign: TextAlign.center),
          ]),
        ),
      ],
    );
  }
}

// ============================================================ 10 Forgot password

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _id = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _id.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _AuthScaffold(
        title: 'Forgot Password',
        icon: Icons.lock_reset_rounded,
        heading: 'Find your account',
        body: "Enter your registered mobile number or email address. We'll send a verification code to reset your password.",
        footer: Padding(
          padding: const EdgeInsets.symmetric(horizontal: TSpace.page),
          child: TButton('Send Reset Code', loading: _busy, onPressed: () async {
            if (!_form.currentState!.validate()) return;
            setState(() => _busy = true);
            await Future<void>.delayed(const Duration(milliseconds: 700));
            if (!context.mounted) return;
            setState(() => _busy = false);
            context.push(OtpScreen(phone: _id.text, forReset: true));
          }),
        ),
        children: [
          Form(
            key: _form,
            child: TTextField(label: 'Mobile Number or Email', hint: 'Enter mobile number or email', icon: Icons.contact_mail_rounded, controller: _id, validator: _idValidator),
          ),
        ],
      );
}

// ============================================================ 11 Reset password

class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _a = TextEditingController();
  final _b = TextEditingController();

  @override
  void initState() {
    super.initState();
    _a.addListener(() => setState(() {}));
    _b.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _a.dispose();
    _b.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final longEnough = _a.text.length >= 8;
    final hasNum = RegExp(r'\d').hasMatch(_a.text);
    final match = _a.text.isNotEmpty && _a.text == _b.text;
    final ok = longEnough && match;
    Widget rule(bool v, String t) => Padding(
          padding: const EdgeInsets.only(bottom: TSpace.sm),
          child: Row(children: [
            AnimatedSwitcher(
              duration: TMotion.stateChange,
              child: Icon(v ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded, key: ValueKey(v), size: TIcon.md, color: v ? TColors.success : TColors.outline),
            ),
            const SizedBox(width: TSpace.sm),
            Text(t, style: TText.bodySm.tint(v ? TColors.success : TColors.onSurfaceVariant)),
          ]),
        );
    return _AuthScaffold(
      title: 'Reset Password',
      heading: 'Create new password',
      body: 'Your new password must be at least 8 characters long and different from your previous password.',
      footer: Padding(
        padding: const EdgeInsets.symmetric(horizontal: TSpace.page),
        child: TButton('Update Password & Login', onPressed: ok
            ? () {
                showTSnack(context, 'Password updated', tone: SnackTone.success);
                _finishAuth(context, false);
              }
            : null),
      ),
      children: [
        PasswordField(label: 'New Password', hint: 'Enter new password', controller: _a),
        const SizedBox(height: TSpace.lg),
        PasswordField(label: 'Confirm Password', hint: 'Re-enter new password', controller: _b, icon: Icons.verified_user_rounded),
        const SizedBox(height: TSpace.lg),
        rule(longEnough, 'At least 8 characters'),
        rule(hasNum, 'Contains a number (recommended)'),
        rule(match, 'Passwords match'),
      ],
    );
  }
}
