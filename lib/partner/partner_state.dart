import 'package:flutter/widgets.dart';

import '../data/mock_data.dart';
import '../data/models.dart';

/// State for the Delivery Partner app.
class PartnerState extends ChangeNotifier {
  bool loggedIn = false;
  bool online = true;
  String name = 'Ramesh Kumar';
  String phone = '+91 98000 11122';
  String partnerId = 'TFB-DP-2041';
  String vehicle = 'Honda Activa · KA 03 HX 4821';
  double rating = 4.8;
  final List<Delivery> deliveries = List.of(seedDeliveries()); // growable: seed is const
  int tiffinsCollected = 3;

  List<Delivery> get assigned => deliveries.where((d) => d.status == DeliveryStatus.assigned).toList();
  List<Delivery> get active => deliveries.where((d) => d.status == DeliveryStatus.accepted || d.status == DeliveryStatus.pickedUp).toList();
  List<Delivery> get done => deliveries.where((d) => d.status == DeliveryStatus.delivered).toList();
  int get codCollected => done.fold(0, (a, d) => a + d.cod);
  int get codPending => active.fold(0, (a, d) => a + d.cod);
  int get earnings => done.fold(0, (a, d) => a + d.earning);
  Delivery? get next => active.isEmpty ? null : (active..sort((a, b) => b.status.index.compareTo(a.status.index))).first;

  Delivery byId(String id) => deliveries.firstWhere((d) => d.id == id);

  void update(VoidCallback fn) {
    fn();
    notifyListeners();
  }

  void setStatus(String id, DeliveryStatus s, {String? at}) => update(() {
        final i = deliveries.indexWhere((d) => d.id == id);
        deliveries[i] = deliveries[i].copyWith(status: s, completedAt: at);
      });

  void reject(String id) => update(() => deliveries.removeWhere((d) => d.id == id));
}

class PartnerScope extends InheritedNotifier<PartnerState> {
  const PartnerScope({super.key, required PartnerState state, required super.child}) : super(notifier: state);
  static PartnerState of(BuildContext c) => c.dependOnInheritedWidgetOfExactType<PartnerScope>()!.notifier!;
  static PartnerState read(BuildContext c) => c.getInheritedWidgetOfExactType<PartnerScope>()!.notifier!;
}

extension PartnerContext on BuildContext {
  PartnerState get partner => PartnerScope.of(this);
  PartnerState get partnerRead => PartnerScope.read(this);
}
