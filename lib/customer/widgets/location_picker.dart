import 'package:flutter/services.dart';
import 'dart:async';

import '../../core/ui.dart';
import '../../core/validate.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../data/places.dart';

/// Finds a place by GPS or by typing it. [onPicked] gets an address with a
/// position and area, still without the flat and building.
class LocationPicker extends StatefulWidget {
  const LocationPicker({super.key, required this.onPicked});
  final ValueChanged<Address> onPicked;

  @override
  State<LocationPicker> createState() => _LocationPickerState();
}

class _LocationPickerState extends State<LocationPicker> {
  final _q = TextEditingController();
  bool _locating = false;
  bool _searching = false;
  LocationProblem? _problem;
  Object? _searchError;
  List<Address>? _hits;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _detect() async {
    if (_locating) return;
    final places = context.appRead.places;
    // The settings screen is the only way forward from these two.
    if (_problem == LocationProblem.blocked || _problem == LocationProblem.serviceOff) await places.openSettings(_problem!);
    if (!mounted) return;
    setState(() {
      _locating = true;
      _problem = null;
    });
    try {
      final a = await places.current();
      if (mounted) widget.onPicked(a);
    } on LocationException catch (e) {
      if (mounted) setState(() => _problem = e.problem);
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _search(String raw) async {
    final q = raw.trim();
    if (q.length < 3 || _searching) return;
    setState(() {
      _searching = true;
      _searchError = null;
      _hits = null;
    });
    try {
      final r = await context.appRead.places.search(q);
      if (mounted) setState(() => _hits = r);
    } catch (e) {
      if (mounted) setState(() => _searchError = e);
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  void _pick(Address a) {
    FocusScope.of(context).unfocus();
    setState(() {
      _hits = null;
      _q.clear();
    });
    widget.onPicked(a);
  }

  @override
  Widget build(BuildContext context) {
    final problem = switch (_problem) {
      null => null,
      LocationProblem.serviceOff => "Your phone's location is off. Tap above to turn it on, or enter your area below.",
      LocationProblem.denied => 'Location permission was not given. Tap above to allow it, or enter your area below.',
      LocationProblem.blocked => 'Location is blocked for TIFBOX. Tap above to open settings, or enter your area below.',
      LocationProblem.unavailable => "We couldn't find your position. Try again near a window, or enter your area below.",
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TCard(
        padding: EdgeInsets.zero,
        child: TListTile(
          icon: TIcons.locate,
          title: _locating ? 'Finding your location…' : 'Detect current location',
          subtitle: "Uses your phone's GPS",
          trailing: _locating ? const TSpinner(size: TIcon.md) : null,
          onTap: _detect,
        ),
      ),
      if (problem != null) ...[const SizedBox(height: TSpace.sm), TNotice(problem, tone: Tone.warning, icon: TIcons.mapPinOff)],
      const SizedBox(height: TSpace.md),
      Row(children: [
        Expanded(
          child: TSearchField(
            controller: _q,
            hint: 'Area or pincode',
            onSubmitted: _search,
            onChanged: (v) {
              if (_hits != null || _searchError != null) {
                setState(() {
                  _hits = null;
                  _searchError = null;
                });
              }
            },
          ),
        ),
        const SizedBox(width: TSpace.sm),
        // Always there, so typing never moves the page.
        ListenableBuilder(
          listenable: _q,
          builder: (_, _) {
            final can = _q.text.trim().length >= 3 && !_searching;
            return Pressable(
              onTap: can ? () => _search(_q.text) : null,
              semanticLabel: 'Search this area',
              child: Container(
                width: 56,
                height: 56,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: can || _searching ? TColors.primary : TColors.disabled, borderRadius: BorderRadius.circular(TRadius.md)),
                child: _searching
                    ? const TSpinner(size: TIcon.md, color: TColors.onPrimary)
                    : Icon(TIcons.arrowRight, size: TIcon.md, color: can ? TColors.onPrimary : TColors.onDisabled),
              ),
            );
          },
        ),
      ]),
      if (_searchError != null) ...[const SizedBox(height: TSpace.sm), TNotice('$_searchError', tone: Tone.error, icon: TIcons.wifiOff)],
      if (_hits case final hits?) ...[
        const SizedBox(height: TSpace.sm),
        if (hits.isEmpty)
          const TNotice('No place found. Try the area name with the city, or a pincode.', icon: TIcons.searchOff)
        else
          TCard(
            padding: const EdgeInsets.symmetric(vertical: TSpace.xs),
            child: Column(children: [
              for (final h in hits)
                TListTile(
                  dense: true,
                  icon: TIcons.mapPin,
                  title: h.locality ?? h.line,
                  subtitle: [h.city, h.pincode].nonNulls.where((x) => x.isNotEmpty).join(' · '),
                  onTap: () => _pick(h),
                ),
            ]),
          ),
      ],
    ]);
  }
}

/// How far to look for kitchens. TIFBOX delivers up to 10 km.
class RadiusPicker extends StatelessWidget {
  const RadiusPicker({super.key, required this.value, required this.onChanged});
  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SectionHeader.flush('Show kitchens within', gap: TSpace.xs),
        Wrap(spacing: TSpace.sm, runSpacing: TSpace.sm, children: [
          for (final r in const [2.0, 5.0, 8.0, 10.0]) TChip('${r.round()} km', selected: value == r, onTap: () => onChanged(r)),
        ]),
      ]);
}

/// Radio-style address card.
class AddressOptionCard extends StatelessWidget {
  const AddressOptionCard({super.key, required this.address, required this.selected, required this.onTap});
  final Address address;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TSelectCard(
        selected: selected,
        icon: address.icon,
        alignTop: true,
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Flexible(child: Text(address.label, style: TText.titleMd, maxLines: 1, overflow: TextOverflow.ellipsis)),
            if (address.isDefault) ...[const SizedBox(width: TSpace.sm), const TBadge.status('Default', tone: Tone.neutral)],
          ]),
          const SizedBox(height: TSpace.xxs),
          Text(address.full, style: TText.bodySm.muted),
          if (!address.hasPin) ...[const SizedBox(height: TSpace.xs), Text('Tap to set its location', style: TText.label.tint(TColors.warning))],
        ]),
      );
}

/// Add or edit an address. [place] is a spot just found by GPS or search.
/// Returns the saved address.
Future<Address?> showAddressForm(BuildContext context, {Address? existing, Address? place}) => showTSheet<Address>(
      context,
      title: existing == null ? 'Add address' : 'Edit address',
      scrollable: true,
      builder: (_) => _AddressForm(existing: existing, place: place),
    );

class _AddressForm extends StatefulWidget {
  const _AddressForm({this.existing, this.place});
  final Address? existing;
  final Address? place;

  @override
  State<_AddressForm> createState() => _AddressFormState();
}

class _AddressFormState extends State<_AddressForm> {
  final _form = GlobalKey<FormState>();
  late Address? _place = widget.place ?? (widget.existing?.hasPin == true ? widget.existing : null);
  late String _label = widget.existing?.label ?? _freeLabel();
  late final _line = TextEditingController(text: widget.existing?.line);
  late final _landmark = TextEditingController(text: widget.existing?.landmark);
  late bool _default = widget.existing?.isDefault ?? context.appRead.addresses.isEmpty;
  bool _busy = false;
  bool _placeMissing = false;
  String? _error;

  static const _labels = ['Home', 'Office', 'Hostel', 'Other'];

  String _freeLabel() {
    final used = context.appRead.addresses.map((a) => a.label).toSet();
    return _labels.firstWhere((l) => !used.contains(l), orElse: () => 'Other');
  }

  @override
  void dispose() {
    _line.dispose();
    _landmark.dispose();
    super.dispose();
  }

  Future<void> _adjust() async {
    final a = await context.push<Address>(MapPinScreen(start: _place!));
    if (a != null && mounted) setState(() => _place = a);
  }

  Future<void> _save() async {
    final ok = _form.currentState!.validate();
    setState(() => _placeMissing = _place == null);
    if (!ok || _place == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final app = context.appRead, p = _place!;
    try {
      final saved = await app.saveAddress(Address(
        id: widget.existing?.id ?? '',
        label: _label,
        line: tidy(_line.text),
        landmark: tidy(_landmark.text),
        locality: p.locality,
        city: p.city,
        pincode: p.pincode,
        lat: p.lat,
        lng: p.lng,
        phone: widget.existing?.phone ?? app.phone,
        isDefault: _default,
      ));
      if (mounted) Navigator.pop(context, saved);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e is ApiException ? e.message : 'The address was not saved. Please try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Form(
        key: _form,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (_place case final p?) ...[
            Pressable(
              onTap: _adjust,
              semanticLabel: 'Adjust the pin on the map',
              child: SizedBox(
                height: 148,
                child: Stack(children: [
                  Positioned.fill(child: AbsorbPointer(child: TMap(key: ValueKey('${p.lat},${p.lng}'), radius: TRadius.md, pins: [TMapPin(p.lat!, p.lng!, TIcons.home, 'Delivery')]))),
                  const Positioned(left: TSpace.md, bottom: TSpace.md, child: PhotoPill('Adjust pin', icon: TIcons.crosshair)),
                ]),
              ),
            ),
            const SizedBox(height: TSpace.sm),
            Row(children: [
                const IconWell(TIcons.mapPin),
                const SizedBox(width: TSpace.md),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(p.locality ?? 'Location set', style: TText.titleSm),
                    Text([p.city, p.pincode].nonNulls.where((x) => x.isNotEmpty).join(' · '), style: TText.bodySm.muted),
                  ]),
                ),
                TButton.text('Change', edge: TButtonEdge.end, onPressed: () => setState(() => _place = null)),
              ]),
          ] else ...[
            Text('Where is it?', style: TText.label),
            const SizedBox(height: TSpace.sm),
            LocationPicker(onPicked: (a) => setState(() {
              _place = a;
              _placeMissing = false;
            })),
            if (_placeMissing) ...[const SizedBox(height: TSpace.sm), Text('Set the location first, so we can find kitchens that reach you.', style: TText.bodySm.tint(TColors.error))],
          ],
          const SizedBox(height: TSpace.lg),
          TTextField(
            label: 'Flat, building and street',
            hint: 'Flat 4B, Maple Residency, Gaurav Path',
            controller: _line,
            icon: TIcons.building,
            textCapitalization: TextCapitalization.words,
            inputFormatters: [LengthLimitingTextInputFormatter(200)],
            validator: Check.address,
          ),
          const SizedBox(height: TSpace.lg),
          TTextField(label: 'Landmark (Optional)', hint: 'Near the metro station', controller: _landmark, icon: TIcons.signpost, textCapitalization: TextCapitalization.sentences, inputFormatters: [LengthLimitingTextInputFormatter(100)], validator: Check.landmark),
          const SizedBox(height: TSpace.lg),
          Text('Save as', style: TText.label),
          const SizedBox(height: TSpace.sm),
          Wrap(spacing: TSpace.sm, runSpacing: TSpace.sm, children: [for (final l in {..._labels, _label}) TChip(l, selected: _label == l, onTap: () => setState(() => _label = l))]),
          TSwitchTile(inset: false, value: _default, onChanged: (v) => setState(() => _default = v), title: 'Set as default'),
          if (_error != null) ...[TNotice(_error!, tone: Tone.error, icon: TIcons.alert), const SizedBox(height: TSpace.sm)],
          const SizedBox(height: TSpace.sm),
          TButton('Save address', loading: _busy, onPressed: _save),
        ]),
      );
}

/// Full-screen map: drag it under the pin until the tip sits on the door,
/// then confirm. Returns the place under the pin.
class MapPinScreen extends StatefulWidget {
  const MapPinScreen({super.key, required this.start});
  final Address start;

  @override
  State<MapPinScreen> createState() => _MapPinScreenState();
}

class _MapPinScreenState extends State<MapPinScreen> {
  late Address _at = widget.start;
  bool _reading = false;
  bool _locating = false;
  bool _touched = false;
  int _ask = 0;

  Future<void> _moved(double lat, double lng) async {
    if (lat == _at.lat && lng == _at.lng) {
      setState(() => _reading = false);
      return;
    }
    final me = ++_ask;
    setState(() => _reading = true);
    final a = await context.appRead.places.describe(lat, lng);
    // Only the last spot counts when the map moves again meanwhile.
    if (!mounted || me != _ask) return;
    setState(() {
      _at = a;
      _reading = false;
    });
  }

  Future<void> _locate() async {
    setState(() => _locating = true);
    try {
      final a = await context.appRead.places.current();
      if (mounted) {
        _ask++;
        setState(() {
          _at = a;
          _reading = false;
        });
      }
    } on LocationException catch (e) {
      if (mounted) showTSnack(context, '$e', tone: SnackTone.error);
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const TAppBar(title: 'Set the exact spot'),
        body: Column(children: [
          Expanded(
            child: Stack(children: [
              Positioned.fill(
                child: TMap(
                  label: 'Map. Drag to move the pin',
                  pins: [TMapPin(_at.lat!, _at.lng!, TIcons.home, 'Delivery')],
                  onMoveStart: () => setState(() {
                    _ask++;
                    _touched = _reading = true;
                  }),
                  onMoved: (lat, lng) => unawaited(_moved(lat, lng)),
                ),
              ),
              Positioned(
                top: TSpace.lg,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    opacity: _touched ? 0 : 1,
                    duration: TMotion.of(context, TMotion.surfaceExit),
                    child: const Center(child: MapHint('Move the map to place the pin')),
                  ),
                ),
              ),
              Positioned(
                right: TSpace.lg,
                bottom: TSpace.xl,
                child: _locating ? const Padding(padding: EdgeInsets.all(TSpace.md), child: TSpinner()) : TIconButton(TIcons.locate, tooltip: 'Use my location', color: TColors.primary, onPressed: _locate),
              ),
            ]),
          ),
          StickyBar(
            top: Row(children: [
              const IconWell(TIcons.mapPin),
              const SizedBox(width: TSpace.md),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Deliver near', style: TText.caption.muted),
                  // Two lines are kept free, so the map is not resized while it
                  // is being dragged.
                  SizedBox(
                    height: MediaQuery.textScalerOf(context).scale(42),
                    child: Text(_reading ? 'Finding this place…' : _at.line, style: TText.titleMd, maxLines: 2, overflow: TextOverflow.ellipsis),
                  ),
                ]),
              ),
            ]),
            child: TButton('Confirm this spot', onPressed: _reading ? null : () => Navigator.pop(context, _at)),
          ),
        ]),
      );
}
