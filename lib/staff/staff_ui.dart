// Sign-in, loading and small pieces shared by the rider and kitchen apps.
import 'dart:async';

import 'package:flutter/services.dart';

import '../core/launch.dart';
import '../core/ui.dart';
import '../core/validate.dart';
import '../data/models.dart' show demoOtp;
import 'staff_state.dart';

/// Checks who is signed in, then shows the sign-in page or [home]. While the
/// app is open and signed in it loads again every 30 seconds.
class StaffGate extends StatefulWidget {
  const StaffGate({super.key, required this.state, required this.login, required this.home});
  final StaffState<Object, StaffApi<Object>> state;
  final Widget login;
  final Widget home;

  @override
  State<StaffGate> createState() => _StaffGateState();
}

class _StaffGateState extends State<StaffGate> with WidgetsBindingObserver {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (!widget.state.api.isLive) return;
    scheduleMicrotask(widget.state.start);
    _tick();
  }

  void _tick() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _refresh());
  }

  void _refresh() {
    if (widget.state.loggedIn && widget.state.hasData) widget.state.refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (!widget.state.api.isLive) return;
    if (s == AppLifecycleState.resumed) {
      _refresh();
      _tick();
    } else if (s == AppLifecycleState.paused) {
      _timer?.cancel();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    // Signing out from a page further in must not leave that page open.
    if (!s.loggedIn) WidgetsBinding.instance.addPostFrameCallback((_) => mounted && !s.loggedIn && s.started ? Navigator.of(context).popUntil((r) => r.isFirst) : null);
    if (s.api.isLive && (!s.started || (s.loggedIn && !s.hasData))) {
      return Scaffold(
        body: SafeArea(
          child: s.problem == null
              ? const Center(child: Column(mainAxisSize: MainAxisSize.min, children: [TifboxLogo(size: 56), SizedBox(height: TSpace.xl), TSpinner()]))
              : Center(child: ErrorState(error: s.problem, onRetry: s.start, secondaryLabel: s.loggedIn ? 'Sign out' : null, onSecondary: s.signOut)),
        ),
      );
    }
    return s.loggedIn ? widget.home : widget.login;
  }
}

String? _idCheck(String? v) {
  final s = (v ?? '').trim();
  if (s.isEmpty) return 'Enter your mobile number or username';
  if (RegExp(r'^[+\d\s-]+$').hasMatch(s) && !isMobile(s)) return 'Enter a valid 10-digit mobile number';
  return null;
}

bool isMobile(String v) => mobileDigits(v) != null;

class StaffLogin extends StatefulWidget {
  const StaffLogin({super.key, required this.state, required this.badge, required this.icon, required this.title, required this.message, required this.joinText});
  final StaffState<Object, StaffApi<Object>> state;
  final String badge;
  final IconData icon;
  final String title;
  final String message;

  /// WhatsApp message for someone without an account.
  final String joinText;

  @override
  State<StaffLogin> createState() => _StaffLoginState();
}

class _StaffLoginState extends State<StaffLogin> {
  final _form = GlobalKey<FormState>();
  final _id = TextEditingController();
  final _pw = TextEditingController();
  bool _otpSent = false;
  bool _busy = false;
  bool _sending = false;
  bool _verified = false;
  String? _err;

  @override
  void dispose() {
    _id.dispose();
    _pw.dispose();
    super.dispose();
  }

  Future<void> _try(Future<void> Function() f, {bool sending = false}) async {
    if (_busy || _sending) return;
    setState(() {
      sending ? _sending = true : _busy = true;
      _err = null;
    });
    try {
      await f();
    } on ApiException catch (e) {
      _err = e.message;
      unawaited(HapticFeedback.heavyImpact());
    } finally {
      if (mounted) setState(() => _busy = _sending = false);
    }
  }

  void _password() {
    if (!_form.currentState!.validate()) return;
    _try(() async {
      await widget.state.api.signIn(_id.text, _pw.text);
      await widget.state.signedIn();
    });
  }

  void _send() {
    if (!isMobile(_id.text)) {
      setState(() => _err = 'Enter your 10-digit mobile number first to get a code.');
      return;
    }
    _try(sending: true, () async {
      await widget.state.api.sendOtp(_id.text);
      _verified = false;
      _otpSent = true;
    });
  }

  void _verify(String code) => _try(() async {
        // A code works once, so a retry after a later failure skips this.
        if (!_verified) await widget.state.api.verifyOtp(_id.text, code);
        _verified = true;
        try {
          await widget.state.signedIn();
        } catch (_) {
          _verified = false;
          _otpSent = false;
          rethrow;
        }
      });

  @override
  Widget build(BuildContext context) {
    final demo = !widget.state.api.isLive;
    final problem = _err ?? widget.state.notice;
    final error = problem == null ? const SizedBox.shrink() : Padding(padding: const EdgeInsets.only(bottom: TSpace.lg), child: TNotice(problem, icon: TIcons.alert, tone: Tone.error));
    return Scaffold(
      body: SingleChildScrollView(
        child: Column(children: [
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(gradient: TColors.brandGradient, borderRadius: BorderRadius.vertical(bottom: Radius.circular(TRadius.xl))),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(TSpace.page, TSpace.lg, TSpace.page, TSpace.xl),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [const TifboxLogo(size: 44, wordmark: false, tile: true), const SizedBox(width: TSpace.sm), TBadge(widget.badge, tone: Tone.peach)]),
                  const SizedBox(height: TSpace.xl),
                  Icon(widget.icon, size: TIcon.xxl, color: TColors.inversePrimary),
                  const SizedBox(height: TSpace.md),
                  Text(widget.title, style: TText.display.tint(Colors.white)),
                  const SizedBox(height: TSpace.sm),
                  Text(widget.message, style: TText.body.tint(TColors.inversePrimary)),
                ]),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(TSpace.page),
            child: AutofillGroup(
              child: _otpSent
                  ? Column(key: const ValueKey('code'), crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Enter the code sent to ${_id.text.trim()}', style: TText.titleMd),
                      Row(children: [
                        TButton.text('Change number', edge: TButtonEdge.start, onPressed: () => setState(() => _otpSent = false)),
                        const Spacer(),
                        TButton.text('Send again', edge: TButtonEdge.end, loading: _sending, onPressed: _send),
                      ]),
                      const SizedBox(height: TSpace.md),
                      OtpInput(demoCode: demo ? demoOtp : null, error: _err, onCompleted: _verify, onChanged: (v) => _err != null && v.length < 6 ? setState(() => _err = null) : null),
                      if (_busy) const Padding(padding: EdgeInsets.only(top: TSpace.xl), child: Center(child: TSpinner())),
                    ])
                  : Form(
                      key: _form,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        error,
                        TTextField(
                          label: 'Mobile number or username',
                          hint: 'As given by TIFBOX',
                          icon: TIcons.user,
                          controller: _id,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.username],
                          validator: _idCheck,
                        ),
                        const SizedBox(height: TSpace.lg),
                        PasswordField(controller: _pw, validator: (v) => (v ?? '').isEmpty ? 'Enter your password' : null),
                        const SizedBox(height: TSpace.xl),
                        TButton('Sign in', loading: _busy, onPressed: _sending ? null : _password),
                        const SizedBox(height: TSpace.md),
                        TButton.secondary('Sign in with a code', icon: TIcons.sms, loading: _sending, onPressed: _busy ? null : _send),
                        const SizedBox(height: TSpace.md),
                        if (demo) Center(child: Text('Demo: any 10-digit mobile number works. The code is $demoOtp.', style: TText.bodySm.muted, textAlign: TextAlign.center)),
                        Center(child: TButton.text('No account or lost password? Message TIFBOX', onPressed: () => openWhatsApp(context, supportWhatsApp, text: widget.joinText))),
                      ]),
                    ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Says so when the screen shows older data because loading failed.
class StaleNotice extends StatelessWidget {
  const StaleNotice(this.state, {super.key});
  final StaffState<Object, StaffApi<Object>> state;

  @override
  Widget build(BuildContext context) => state.problem == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(bottom: TSpace.lg),
          child: TNotice('${state.problem} This may be out of date. Pull down to try again.', icon: TIcons.cloudOff, tone: Tone.warning),
        );
}

/// Runs [f] and shows what went wrong, or [done]. True when it worked.
Future<bool> tryAct(BuildContext context, Future<void> Function() f, {String? done}) async {
  try {
    await f();
    if (done != null && context.mounted) showTSnack(context, done, tone: SnackTone.success);
    return true;
  } on ApiException catch (e) {
    unawaited(HapticFeedback.heavyImpact());
    if (context.mounted) showTSnack(context, e.message, tone: SnackTone.error);
    return false;
  }
}

/// Asks for one of [reasons]. Null when closed.
Future<String?> askReason(BuildContext context, {required String title, required String subtitle, required List<String> reasons}) => showTSheet<String>(
      context,
      title: title,
      subtitle: subtitle,
      scrollable: true,
      builder: (ctx) => Column(children: [for (final r in reasons) TListTile(title: r, inset: false, onTap: () => Navigator.pop(ctx, r))]),
    );

/// A button that shows it is working until [onPressed] is done, and cannot be
/// pressed twice.
class BusyButton extends StatefulWidget {
  const BusyButton(this.label, {super.key, required this.onPressed, this.icon, this.variant = TButtonVariant.primary, this.size = TButtonSize.lg, this.expand = true});
  final String label;
  final Future<void> Function()? onPressed;
  final IconData? icon;
  final TButtonVariant variant;
  final TButtonSize size;
  final bool expand;

  @override
  State<BusyButton> createState() => _BusyButtonState();
}

class _BusyButtonState extends State<BusyButton> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) => TButton(
        widget.label,
        icon: widget.icon,
        variant: widget.variant,
        size: widget.size,
        expand: widget.expand,
        loading: _busy,
        onPressed: widget.onPressed == null
            ? null
            : () async {
                if (_busy) return;
                setState(() => _busy = true);
                try {
                  await widget.onPressed!();
                } finally {
                  if (mounted) setState(() => _busy = false);
                }
              },
      );
}

/// Minus, number, plus: for counting boxes.
class CountField extends StatelessWidget {
  const CountField({super.key, required this.label, required this.value, required this.onChanged, this.max = 999, this.subtitle});
  final String label;
  final String? subtitle;
  final int value;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TText.titleSm),
            if (subtitle != null) Text(subtitle!, style: TText.bodySm.muted),
          ]),
        ),
        TIconButton(TIcons.minus, tooltip: 'One less', background: TColors.surfaceContainer, onPressed: value > 0 ? () => onChanged(value - 1) : null),
        SizedBox(width: 44, child: Text('$value', style: TText.headline, textAlign: TextAlign.center, semanticsLabel: '$label: $value')),
        TIconButton(TIcons.plus, tooltip: 'One more', background: TColors.surfaceContainer, onPressed: value < max ? () => onChanged(value + 1) : null),
      ]);
}

/// A number with its label, in a two-column grid.
class StatTile extends StatelessWidget {
  const StatTile(this.icon, this.label, this.value, this.color, {super.key, this.onTap});
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => TCard(
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          IconWell(icon, color: color, background: color.withValues(alpha: .12)),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(value, style: TText.headline),
            Text(label, style: TText.bodySm.muted, maxLines: 1, overflow: TextOverflow.ellipsis),
          ]),
        ]),
      );
}

class StatGrid extends StatelessWidget {
  const StatGrid(this.children, {super.key});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => GridView(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        physics: const NeverScrollableScrollPhysics(),
        // Fixed height that follows the text size, not the phone width.
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: TSpace.md, crossAxisSpacing: TSpace.md, mainAxisExtent: 88 + MediaQuery.textScalerOf(context).scale(48)),
        children: children,
      );
}

/// A row of choices that scrolls sideways.
class ChipRail extends StatelessWidget {
  const ChipRail({super.key, required this.labels, required this.index, required this.onChanged});
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 60,
        child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(TSpace.page, TSpace.xs, TSpace.page, TSpace.md), children: [
          for (final (i, l) in labels.indexed) ...[if (i > 0) const SizedBox(width: TSpace.sm), TChip(l, selected: i == index, onTap: () => onChanged(i))],
        ]),
      );
}
