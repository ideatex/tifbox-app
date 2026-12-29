import 'dart:async';

import 'package:flutter/services.dart';

import '../../core/launch.dart';
import '../../core/ui.dart';
import '../../core/validate.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import 'journey_screen.dart';

String _message(Object e) => e is ApiException ? e.message : 'Something went wrong. Please try again.';

class _AuthScaffold extends StatelessWidget {
  const _AuthScaffold({required this.children, this.title, this.icon, this.heading, this.body, this.bodySpan, this.footer, this.showBack = true});
  final bool showBack;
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
        appBar: TAppBar(title: title, showBack: showBack),
        body: SafeArea(
          top: false,
          child: Column(children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(TSpace.page, TSpace.md, TSpace.page, TSpace.xl),
                child: AutofillGroup(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Reveal(
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        if (icon != null) ...[IconWell(icon!, size: 56), const SizedBox(width: TSpace.lg)],
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(heading!, style: TText.headlineLg),
                            const SizedBox(height: TSpace.xs),
                            bodySpan == null ? Text(body!, style: TText.body.muted) : Text.rich(bodySpan!, style: TText.body.muted),
                          ]),
                        ),
                      ]),
                    ),
                    const SizedBox(height: TSpace.xl),
                    Reveal(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children)),
                  ]),
                ),
              ),
            ),
            if (footer != null) Padding(padding: const EdgeInsets.only(bottom: TSpace.md), child: footer),
          ]),
        ),
      );
}

/// Sign-in: a photo of the food behind a rounded sheet with the form.
class _HeroAuth extends StatelessWidget {
  const _HeroAuth({required this.children, required this.footer});
  final List<Widget> children;
  final Widget footer;

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    // On short phones the form matters more than the photo.
    final hero = h < 720 ? 136.0 : h * .29;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: Column(children: [
          Expanded(
            child: SingleChildScrollView(
              child: Stack(children: [
                SizedBox(
                  height: hero + TSpace.section + TSpace.sm,
                  width: double.infinity,
                  child: Stack(fit: StackFit.expand, children: [
                    const FoodImage(ImageRef.asset('assets/food/thali_dark.jpg')),
                    const DecoratedBox(decoration: BoxDecoration(gradient: TColors.topScrim)),
                    SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: TSpace.section + TSpace.sm),
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: TSpace.lg, vertical: TSpace.md),
                            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(TRadius.lg)),
                            child: const TifboxLogo(size: 44),
                          ),
                        ),
                      ),
                    ),
                  ]),
                ),
                Container(
                  margin: EdgeInsets.only(top: hero),
                  padding: const EdgeInsets.fromLTRB(TSpace.page, TSpace.section, TSpace.page, TSpace.lg),
                  decoration: const BoxDecoration(color: TColors.canvas, borderRadius: BorderRadius.vertical(top: Radius.circular(TRadius.xl))),
                  child: AutofillGroup(child: Reveal(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children))),
                ),
              ]),
            ),
          ),
          SafeArea(top: false, child: Padding(padding: const EdgeInsets.only(bottom: TSpace.sm), child: footer)),
        ]),
      ),
    );
  }
}

// ============================================================ 07 Sign in

/// The only way in: a mobile number and the code sent to it. A number TIFBOX
/// does not know yet gets a new account, and is asked for a name after that.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _phone = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_busy) return;
    if (!_form.currentState!.validate()) {
      HapticFeedback.heavyImpact();
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.appRead.sendCode(_phone.text);
      if (mounted) unawaited(context.push(OtpScreen(phone: mobileText(_phone.text))));
    } catch (e) {
      if (mounted) setState(() => _error = _message(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => _HeroAuth(
        footer: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(padding: const EdgeInsets.symmetric(horizontal: TSpace.page), child: Text('By continuing you agree to our', style: TText.bodySm.muted, textAlign: TextAlign.center)),
          Wrap(alignment: WrapAlignment.center, children: [
            TButton.text('Terms of Service', onPressed: () => openSite(context, '/terms')),
            TButton.text('Privacy Policy', onPressed: () => openSite(context, '/privacy')),
          ]),
        ]),
        children: [
          Text('Sign in or join', style: TText.display),
          const SizedBox(height: TSpace.xxs),
          Text('Enter your mobile number. We send you a 6-digit code by SMS.', style: TText.body.muted),
          const SizedBox(height: TSpace.page),
          Form(
            key: _form,
            child: TTextField(
              label: 'Mobile number',
              hint: '10-digit number',
              prefixText: '+91',
              icon: TIcons.mobile,
              controller: _phone,
              enabled: !_busy,
              errorText: _error,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.done,
              inputFormatters: [MobileFormatter()],
              autofillHints: const [AutofillHints.telephoneNumberNational],
              validator: Check.mobile,
              onChanged: (_) => _error == null ? null : setState(() => _error = null),
              onSubmitted: (_) => _send(),
            ),
          ),
          const SizedBox(height: TSpace.lg),
          TButton('Send code', icon: TIcons.sms, loading: _busy, onPressed: _send),
          if (!context.api.isLive) ...[
            const SizedBox(height: TSpace.md),
            Center(child: Text('Demo: any mobile number works. The code is $demoOtp.', style: TText.bodySm.muted, textAlign: TextAlign.center)),
          ],
        ],
      );
}

// ============================================================ 08 Code

class OtpScreen extends StatefulWidget {
  const OtpScreen({super.key, required this.phone});
  final String phone;

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  late int _seconds = context.appRead.otp.waitFor(widget.phone);
  Timer? _timer;
  String _code = '';
  String? _error;
  bool _busy = false;
  bool _resending = false;

  /// A code works once, so a retry after a later failure skips it.
  bool _verified = false;

  @override
  void initState() {
    super.initState();
    _count();
  }

  void _count() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      final s = context.appRead.otp.waitFor(widget.phone);
      if (s != _seconds) setState(() => _seconds = s);
      if (s == 0) t.cancel();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _verify() async {
    if (_busy) return;
    if (!_verified) {
      if (Check.code(_code) case final bad?) {
        setState(() => _error = bad);
        return;
      }
    }
    setState(() => _busy = true);
    final app = context.appRead;
    try {
      if (!_verified) await app.verifyCode(widget.phone, _code);
      _verified = true;
      await app.signedIn();
      if (mounted) unawaited(context.resetTo(app.needsName ? const NameScreen() : const JourneyScreen()));
    } catch (e) {
      if (mounted) setState(() => _error = _message(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    if (_resending) return;
    setState(() => _resending = true);
    final app = context.appRead;
    try {
      await app.sendCode(widget.phone);
      if (!mounted) return;
      setState(() {
        _error = null;
        _seconds = app.otp.waitFor(widget.phone);
      });
      _count();
      showTSnack(context, 'A new code was sent. Older codes no longer work.', tone: SnackTone.success);
    } catch (e) {
      if (mounted) setState(() => _error = _message(e));
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mm = '${_seconds ~/ 60}:${(_seconds % 60).toString().padLeft(2, '0')}';
    return _AuthScaffold(
      title: 'Verification',
      icon: TIcons.sms,
      heading: 'Enter the 6-digit code',
      footer: Padding(padding: const EdgeInsets.symmetric(horizontal: TSpace.page), child: TButton('Verify and continue', loading: _busy, onPressed: _verify)),
      bodySpan: TextSpan(children: [
        const TextSpan(text: 'We sent it by SMS to '),
        TextSpan(text: widget.phone.replaceAll(' ', '\u00A0'), style: TText.titleMd),
        const TextSpan(text: '. It works for 10 minutes.'),
      ]),
      children: [
        Align(alignment: Alignment.centerLeft, child: TButton.text('Change number', edge: TButtonEdge.start, onPressed: _busy ? null : () => Navigator.pop(context))),
        const SizedBox(height: TSpace.lg),
        OtpInput(
          demoCode: context.api.isLive ? null : demoOtp,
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
            // Same height for the clock and the button: nothing jumps.
            SizedBox(
              height: 48,
              child: Center(
                child: _seconds > 0 ? Text('Send again in $mm', style: TText.label.muted) : TButton.text('Send again', icon: TIcons.refresh, loading: _resending, onPressed: _resend),
              ),
            ),
          ]),
        ),
      ],
    );
  }
}

// ============================================================ 09 Name

/// Asked once, right after the first sign-in. Ordering needs it, so there is
/// no way around it; the database refuses orders without a name too.
class NameScreen extends StatefulWidget {
  const NameScreen({super.key});

  @override
  State<NameScreen> createState() => _NameScreenState();
}

class _NameScreenState extends State<NameScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    if (!_form.currentState!.validate()) {
      HapticFeedback.heavyImpact();
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.appRead.saveProfile(name: tidy(_name.text));
      if (mounted) unawaited(context.resetTo(const JourneyScreen()));
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = _message(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => _AuthScaffold(
        title: 'Your name',
        showBack: false,
        icon: TIcons.user,
        heading: 'What is your name?',
        body: 'The kitchen and the delivery partner see it on your tiffin.',
        footer: Padding(
          padding: const EdgeInsets.symmetric(horizontal: TSpace.page),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TButton('Save and continue', loading: _busy, onPressed: _save),
            const SizedBox(height: TSpace.sm),
            TButton.text('Use another number', onPressed: _busy
                ? null
                : () async {
                    await context.appRead.logout();
                    if (context.mounted) unawaited(context.resetTo(const LoginScreen()));
                  }),
          ]),
        ),
        children: [
          Form(
            key: _form,
            child: TTextField(
              label: 'Full name',
              hint: 'First and last name',
              icon: TIcons.idCard,
              controller: _name,
              enabled: !_busy,
              errorText: _error,
              autofocus: true,
              keyboardType: TextInputType.name,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.done,
              inputFormatters: [LengthLimitingTextInputFormatter(60)],
              autofillHints: const [AutofillHints.name],
              validator: Check.name,
              onChanged: (_) => _error == null ? null : setState(() => _error = null),
              onSubmitted: (_) => _save(),
            ),
          ),
        ],
      );
}
