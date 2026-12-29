import 'dart:async';

import 'package:flutter/services.dart';

import '../../core/launch.dart';
import '../../core/photo.dart';
import '../../core/ui.dart';
import '../../core/validate.dart';
import '../../data/app_state.dart';

/// Pays one order by UPI: the kitchen's UPI ID, the number of the payment and
/// a screenshot, and then the kitchen's answer.
class UpiPaymentScreen extends StatefulWidget {
  const UpiPaymentScreen({super.key, required this.orderId, this.pick = pickPhoto});
  final String orderId;

  /// Replaced in tests.
  final Future<({Uint8List bytes, String type})?> Function(BuildContext context, {required String title, String? subtitle, bool camera}) pick;

  @override
  State<UpiPaymentScreen> createState() => _UpiPaymentScreenState();
}

class _UpiPaymentScreenState extends State<UpiPaymentScreen> with WidgetsBindingObserver {
  final _form = GlobalKey<FormState>();
  final _reference = TextEditingController();
  UpiPayment? _p;
  ApiException? _failed;
  bool _loaded = false, _busy = false, _proofMissing = false;
  ({Uint8List bytes, String type})? _proof;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
    // The kitchen's answer appears without leaving the screen.
    if (context.appRead.api.isLive) {
      _timer = Timer.periodic(const Duration(seconds: 20), (_) {
        if (_p?.state == UpiState.checking && WidgetsBinding.instance.lifecycleState != AppLifecycleState.paused) unawaited(_load(quiet: true));
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_busy) unawaited(_load(quiet: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _reference.dispose();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    final app = context.appRead, before = _p?.state;
    try {
      final p = await app.api.upiPayment(widget.orderId);
      if (!mounted) return;
      setState(() {
        _p = p;
        _failed = null;
        _loaded = true;
      });
      if (before != null && before != p?.state) unawaited(app.refreshAccount());
    } on ApiException catch (e) {
      if (mounted && !(quiet && _loaded)) setState(() => _failed = e);
    }
  }

  Future<void> _send() async {
    final ok = _form.currentState!.validate();
    setState(() => _proofMissing = _proof == null);
    if (!ok || _proof == null || _busy) return;
    await _do(() => context.appRead.sendUpi(widget.orderId, _reference.text.replaceAll(RegExp(r'\s'), ''), _proof!.bytes, _proof!.type));
  }

  Future<void> _cash() async {
    if (!await showTConfirm(context, title: 'Pay in cash instead?', message: 'Only if you have not paid by UPI yet. You then pay ${rupees(_p!.amount)} to the delivery partner.', confirm: 'Pay in cash', cancel: 'Go back', icon: TIcons.cash) || !mounted) return;
    if (await _do(() => context.appRead.payCashInstead(widget.orderId)) && mounted) {
      showTSnack(context, 'You pay in cash at your door.', tone: SnackTone.success);
      Navigator.pop(context);
    }
  }

  Future<bool> _do(Future<void> Function() f) async {
    setState(() => _busy = true);
    try {
      await f();
      return true;
    } on ApiException catch (e) {
      // A first try may have arrived although its answer did not.
      if (mounted && e.code != 'PAYMENT_IN_CHECK') showTSnack(context, e.message, tone: SnackTone.error);
      return false;
    } finally {
      if (mounted) await _load(quiet: true);
      if (mounted) setState(() => _busy = false);
    }
  }

  void _copy(String text, String what) {
    unawaited(Clipboard.setData(ClipboardData(text: text)));
    showTSnack(context, '$what copied');
  }

  @override
  Widget build(BuildContext context) {
    final p = _p;
    return Scaffold(
      appBar: TAppBar(title: 'Pay by UPI', subtitle: '#${orderRef(widget.orderId)}'),
      body: !_loaded
          ? _failed == null
              ? const Center(child: TSpinner())
              : ErrorState(title: "We couldn't load the payment", message: _failed!.message, onRetry: () {
                  setState(() => _failed = null);
                  unawaited(_load());
                })
          : p == null
              ? const EmptyState(icon: TIcons.cash, title: 'Cash on Delivery', message: 'You pay for this order in cash at your door.')
              : ListView(padding: const EdgeInsets.fromLTRB(TSpace.page, 0, TSpace.page, TSpace.xl), children: [
                  if (p.canSend) ..._pay(p) else _Outcome(p),
                ]),
      bottomNavigationBar: !_loaded
          ? null
          : p != null && p.canSend
              ? StickyBar(child: TButton('Send to the kitchen', loading: _busy, onPressed: p.upiId == null ? null : _send))
              : StickyBar(child: TButton.secondary('Done', onPressed: () => Navigator.pop(context))),
    );
  }

  List<Widget> _pay(UpiPayment p) => [
        if (p.state == UpiState.refused) ...[
          TNotice('${p.reason ?? 'It did not reach the kitchen.'} Check your UPI app, then send the right number and screenshot.', title: 'The kitchen could not find your payment', tone: Tone.error, icon: TIcons.alert),
          const SizedBox(height: TSpace.lg),
        ],
        TCard(
          child: Column(children: [
            BillRow('Pay to', p.payee),
            BillRow('Amount', rupees(p.amount), bold: true),
            if (p.until case final t?) BillRow('Pay before', '${friendlyDate(t)}, ${t.hour % 12 == 0 ? 12 : t.hour % 12}:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'AM' : 'PM'}'),
          ]),
        ),
        const SizedBox(height: TSpace.sm),
        const SectionHeader.flush('1. Pay the kitchen'),
        if (p.upiId case final id?) ...[
          TCard(
            child: Row(children: [
              const IconWell(TIcons.mobile),
              const SizedBox(width: TSpace.md),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('UPI ID', style: TText.bodySm.muted), Text(id, style: TText.titleMd)])),
              TButton.tonal('Copy', size: TButtonSize.sm, onPressed: () => _copy(id, 'UPI ID')),
            ]),
          ),
          const SizedBox(height: TSpace.sm),
          TButton.secondary('Open my UPI app', icon: TIcons.arrowRight, onPressed: () => openUpi(context, p.link!)),
          const SizedBox(height: TSpace.sm),
          Text('Pay exactly ${rupees(p.amount)} once. If your UPI app does not open, copy the ID and pay there.', style: TText.bodySm.muted),
        ] else
          const TNotice('This kitchen does not take UPI payments right now. Please do not pay.', icon: TIcons.alert, tone: Tone.warning),
        const SizedBox(height: TSpace.sm),
        const SectionHeader.flush('2. Tell the kitchen'),
        Form(
          key: _form,
          child: TTextField(
            label: '12-digit UPI reference number',
            hint: 'UTR or UPI transaction ID',
            controller: _reference,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(12)],
            helper: 'Your UPI app shows it with the finished payment.',
            validator: Check.upiReference,
          ),
        ),
        const SizedBox(height: TSpace.lg),
        TCard(
          onTap: _busy
              ? null
              : () async {
                  final f = await widget.pick(context, title: 'Payment screenshot', camera: false);
                  if (f != null && mounted) {
                    setState(() {
                      _proof = f;
                      _proofMissing = false;
                    });
                  }
                },
          border: _proofMissing ? TColors.error : null,
          child: Row(children: [
            if (_proof case final f?) ClipRRect(borderRadius: BorderRadius.circular(TRadius.sm), child: Image.memory(f.bytes, width: 48, height: 64, fit: BoxFit.cover, errorBuilder: (_, _, _) => const IconWell(TIcons.photos))) else const IconWell(TIcons.photos),
            const SizedBox(width: TSpace.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_proof == null ? 'Add the screenshot' : 'Screenshot added', style: TText.titleSm),
                Text(_proofMissing ? 'Choose the screenshot of your payment' : _proof == null ? 'Only this kitchen and TIFBOX can see it' : 'Tap to choose another one', style: _proofMissing ? TText.bodySm.tint(TColors.error) : TText.bodySm.muted),
              ]),
            ),
            const Icon(TIcons.chevronRight, color: TColors.outline),
          ]),
        ),
        if (p.cash) ...[
          const SizedBox(height: TSpace.md),
          Center(child: TButton.text('Pay in cash at the door instead', icon: TIcons.cash, onPressed: _busy ? null : _cash)),
        ],
      ];
}

class _Outcome extends StatelessWidget {
  const _Outcome(this.p);
  final UpiPayment p;

  @override
  Widget build(BuildContext context) {
    final (icon, tone, title, text) = switch (p.state) {
      UpiState.checking => (TIcons.hourglass, Tone.warning, 'The kitchen is checking your payment', 'You get a message as soon as the kitchen has found it. There is nothing more to do.'),
      UpiState.paid => (TIcons.checkCircle, Tone.success, 'Payment received', 'The kitchen has your payment and can start your order.'),
      UpiState.late => (TIcons.clock, Tone.error, 'The time to pay has passed', 'Please do not pay for this order now. It ends by itself. If you already paid, contact TIFBOX support.'),
      _ => (TIcons.block, Tone.error, 'This order has ended', 'Please do not pay for it. If you already paid, TIFBOX returns your money.'),
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Semantics(liveRegion: true, child: TNotice(text, title: title, icon: icon, tone: tone)),
      const SizedBox(height: TSpace.lg),
      TCard(
        child: Column(children: [
          BillRow('Kitchen', p.payee),
          if (p.reference case final r?) BillRow('UPI number', r),
          BillRow('Amount', rupees(p.amount), bold: true),
        ]),
      ),
      if (p.state != UpiState.paid) ...[
        const SizedBox(height: TSpace.md),
        Center(child: TButton.text('Ask TIFBOX for help', icon: TIcons.support, onPressed: () => openWhatsApp(context, supportWhatsApp, text: 'Help with my UPI payment, ${p.note}'))),
      ],
    ]);
  }
}
