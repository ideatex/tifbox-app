import '../../core/ui.dart';
import '../../data/app_state.dart';
import '../screens/checkout_screens.dart';

/// Persistent cart: "2 meals | ₹270 → View cart". Sits above the bottom nav
/// on every tab and at the foot of the kitchen list, kitchen page and search,
/// so a started order is never more than one tap away. Rises in with the
/// first ADD and folds away when the cart empties.
class CartBar extends StatelessWidget {
  const CartBar({super.key, this.docked = false});

  /// True at the very bottom of a screen: adds the system-inset padding that
  /// the bottom nav otherwise provides.
  final bool docked;

  @override
  Widget build(BuildContext context) {
    final cart = context.app.cart;
    final n = cart.itemCount;
    final show = cart.kitchen != null && n > 0;
    final meals = '$n ${n == 1 ? 'meal' : 'meals'}';
    return AnimatedSize(
      duration: TMotion.of(context, TMotion.surfaceEnter),
      curve: TMotion.enterCurve,
      alignment: Alignment.topCenter,
      child: !show
          ? const SizedBox(width: double.infinity)
          : SafeArea(
              top: false,
              bottom: docked,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: TSpace.page, vertical: TSpace.md),
                child: Pressable(
                  scale: .985,
                  semanticLabel: 'View cart, $meals from ${cart.kitchen!.name}, ${rupees(cart.total)}',
                  onTap: () => context.push(const CartScreen()),
                  child: ExcludeSemantics(
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(TSpace.sm, TSpace.sm, TSpace.md, TSpace.sm),
                      decoration: BoxDecoration(color: TColors.primary, borderRadius: BorderRadius.circular(TRadius.md), boxShadow: TShadow.lifted),
                      child: Row(children: [
                        FoodImage(cart.lines.first.$2.image, width: 40, height: 40, radius: TRadius.sm),
                        const SizedBox(width: TSpace.md),
                        Expanded(
                          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              Text('$meals  |  ', style: TText.titleSm.onPrimary),
                              Flexible(child: RollingText(rupees(cart.total), style: TText.titleSm.onPrimary)),
                            ]),
                            Text('From ${cart.kitchen!.name}', style: TText.caption.onPrimary, maxLines: 1, overflow: TextOverflow.ellipsis),
                          ]),
                        ),
                        const SizedBox(width: TSpace.sm),
                        Text('View cart', style: TText.titleSm.onPrimary),
                        const Icon(Icons.chevron_right_rounded, size: TIcon.md, color: Colors.white),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}
