import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;

import '../icons.dart';
import '../tokens.dart';
import 'badges.dart';

/// A marker on a [TMap].
class TMapPin {
  const TMapPin(this.lat, this.lng, this.icon, this.label, {this.color = TColors.primary});
  final double lat;
  final double lng;
  final IconData icon;
  final String label;
  final Color color;
}

/// Street map with TIFBOX pins, drawn from OpenStreetMap. A quiet street
/// pattern shows until the tiles arrive and when the phone is offline.
///
/// With [onMoved] the map can be dragged under a fixed centre pin; without it
/// the map is a picture that fits all [pins].
class TMap extends StatefulWidget {
  const TMap({super.key, required this.pins, this.onMoved, this.onMoveStart, this.padding = const EdgeInsets.all(TSpace.section * 2), this.radius = 0, this.creditTop = false, this.label = 'Map'});
  final List<TMapPin> pins;
  final void Function(double lat, double lng)? onMoved;
  final VoidCallback? onMoveStart;
  final EdgeInsets padding;
  final double radius;

  /// Moves the map credit up when something covers the lower edge.
  final bool creditTop;
  final String label;

  /// Change with `--dart-define=MAP_TILES=…` to use a paid tile service, which
  /// a launch with many customers needs: OpenStreetMap's own server is for
  /// light use.
  static const tileUrl = String.fromEnvironment('MAP_TILES', defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png');

  /// Tests have no network.
  static final bool _tiles = !Platform.environment.containsKey('FLUTTER_TEST');

  @override
  State<TMap> createState() => _TMapState();
}

class _TMapState extends State<TMap> {
  final _map = MapController();
  bool _moving = false;

  @override
  void didUpdateWidget(TMap old) {
    super.didUpdateWidget(old);
    final a = old.pins.first, b = widget.pins.first;
    if (widget.onMoved != null && (a.lat != b.lat || a.lng != b.lng)) {
      final c = _map.camera.center;
      // Follow a new place, but not the echo of the customer's own drag.
      if ((c.latitude - b.lat).abs() + (c.longitude - b.lng).abs() > 1e-6) _map.move(LatLng(b.lat, b.lng), _map.camera.zoom);
    }
  }

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  void _event(MapEvent e) {
    if (e is MapEventMoveStart || e is MapEventFlingAnimationStart) {
      if (!_moving) setState(() => _moving = true);
      widget.onMoveStart?.call();
    } else if (e is MapEventMoveEnd || e is MapEventFlingAnimationEnd || e is MapEventFlingAnimationNotStarted || e is MapEventDoubleTapZoomEnd) {
      if (_moving) setState(() => _moving = false);
      widget.onMoved?.call(e.camera.center.latitude, e.camera.center.longitude);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pick = widget.onMoved != null;
    final points = [for (final p in widget.pins) LatLng(p.lat, p.lng)];
    return Semantics(
      label: widget.label,
      container: true,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(widget.radius),
        child: Stack(children: [
          const Positioned.fill(child: CustomPaint(painter: _Streets())),
          Positioned.fill(
            child: FlutterMap(
              mapController: _map,
              options: MapOptions(
                backgroundColor: Colors.transparent,
                initialCenter: points.first,
                initialZoom: 16,
                minZoom: 4,
                maxZoom: 18,
                initialCameraFit: points.length > 1 ? CameraFit.coordinates(coordinates: points, padding: widget.padding, maxZoom: 16) : null,
                interactionOptions: InteractionOptions(flags: pick ? InteractiveFlag.all & ~InteractiveFlag.rotate : InteractiveFlag.none),
                onMapEvent: pick ? _event : null,
              ),
              children: [
                if (TMap._tiles) TileLayer(urlTemplate: TMap.tileUrl, userAgentPackageName: 'com.tifboxmeals.tifbox', maxNativeZoom: 19),
                if (points.length > 1)
                  PolylineLayer(polylines: [
                    Polyline(points: points, strokeWidth: 3, color: TColors.onSurface, pattern: const StrokePattern.dotted(spacingFactor: 2.4)),
                  ]),
                if (!pick)
                  MarkerLayer(markers: [
                    for (final p in widget.pins) Marker(point: LatLng(p.lat, p.lng), width: 44, height: 52, alignment: Alignment.topCenter, child: MapPin(p.icon, color: p.color)),
                  ]),
              ],
            ),
          ),
          if (pick)
            Center(
              child: IgnorePointer(
                child: Padding(
                  // The tip of the pin, not its middle, marks the spot.
                  padding: const EdgeInsets.only(bottom: 52),
                  child: AnimatedSlide(
                    offset: Offset(0, _moving ? -.25 : 0),
                    duration: TMotion.of(context, TMotion.surfaceExit),
                    curve: Curves.easeOutBack,
                    child: MapPin(widget.pins.first.icon, color: widget.pins.first.color),
                  ),
                ),
              ),
            ),
          Positioned(
            right: TSpace.sm,
            top: widget.creditTop ? TSpace.xs : null,
            bottom: widget.creditTop ? null : TSpace.xs,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: TSpace.xs),
                decoration: BoxDecoration(color: TColors.surface.withValues(alpha: .8), borderRadius: BorderRadius.circular(4)),
                child: Text('© OpenStreetMap', style: TText.micro.muted),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Teardrop marker with a white icon.
class MapPin extends StatelessWidget {
  const MapPin(this.icon, {super.key, this.color = TColors.primary});
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 44,
        height: 52,
        child: CustomPaint(
          painter: _PinPainter(color),
          child: Align(alignment: const Alignment(0, -.5), child: Icon(icon, size: TIcon.md, color: Colors.white)),
        ),
      );
}

class _PinPainter extends CustomPainter {
  const _PinPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size s) {
    final r = s.width / 2 - 2, c = Offset(s.width / 2, r + 2);
    final path = Path()
      ..moveTo(c.dx, s.height)
      ..quadraticBezierTo(c.dx - 4, s.height - 8, c.dx - r * .72, c.dy + r * .7)
      ..arcToPoint(Offset(c.dx + r * .72, c.dy + r * .7), radius: Radius.circular(r), largeArc: true)
      ..quadraticBezierTo(c.dx + 4, s.height - 8, c.dx, s.height)
      ..close();
    canvas
      ..drawShadow(path, TColors.espresso, 3, false)
      ..drawPath(path, Paint()..color = color)
      ..drawPath(
          path,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2);
  }

  @override
  bool shouldRepaint(_PinPainter old) => old.color != color;
}

/// Quiet blocks and roads behind the tiles.
class _Streets extends CustomPainter {
  const _Streets();

  @override
  void paint(Canvas canvas, Size s) {
    canvas
      ..drawRect(Offset.zero & s, Paint()..color = TColors.mapLand)
      ..save()
      ..translate(s.width / 2, s.height / 2)
      ..rotate(-.18);
    final reach = s.longestSide;
    final block = Paint()..color = TColors.mapBlock, park = Paint()..color = TColors.mapPark;
    const w = 86.0, h = 58.0, gap = 14.0;
    var i = 0;
    for (var y = -reach; y < reach; y += h + gap) {
      for (var x = -reach; x < reach; x += w + gap) {
        i++;
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), const Radius.circular(6)), i % 11 == 0 ? park : block);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Streets old) => false;
}

/// Hint floating over a map ("Move the map to place the pin").
class MapHint extends StatelessWidget {
  const MapHint(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => PhotoPill(text, icon: TIcons.crosshair);
}
