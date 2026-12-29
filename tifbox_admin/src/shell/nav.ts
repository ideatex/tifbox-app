import { Bell, Bike, Boxes, CalendarDays, ChartColumn, ChefHat, ClipboardList, Clock, CreditCard, Gift, History, House, Landmark, LifeBuoy, MapPin, Package, Settings, ShieldCheck, Star, Tag, Truck, Users, Utensils, Wallet, type LucideIcon } from 'lucide-react';

export interface NavItem { href: string; label: string; icon: LucideIcon; count?: 'orders' | 'support' | 'payLater' | 'upi' }
export const NAV: { title: string; items: NavItem[] }[] = [
  { title: 'Daily work', items: [
    { href: '/', label: 'Today', icon: House },
    { href: '/orders/', label: 'Orders', icon: ClipboardList, count: 'orders' },
    { href: '/deliveries/', label: 'Deliveries', icon: Truck },
    { href: '/subscriptions/', label: 'Running plans', icon: CalendarDays },
    { href: '/support/', label: 'Support', icon: LifeBuoy, count: 'support' },
  ] },
  { title: 'People', items: [
    { href: '/customers/', label: 'Customers', icon: Users },
    { href: '/kitchens/', label: 'Kitchens', icon: ChefHat },
    { href: '/riders/', label: 'Riders', icon: Bike },
    { href: '/boxes/', label: 'Tiffin boxes', icon: Boxes },
  ] },
  { title: 'Money', items: [
    { href: '/payments/', label: 'Payments', icon: CreditCard, count: 'upi' },
    { href: '/payouts/', label: 'Kitchen payouts', icon: Landmark },
    { href: '/wallet/', label: 'Wallet', icon: Wallet },
    { href: '/pay-later/', label: 'Pay later', icon: Clock, count: 'payLater' },
  ] },
  { title: 'What we sell', items: [
    { href: '/meals/', label: 'Meals', icon: Utensils },
    { href: '/plans/', label: 'Plans', icon: Package },
    { href: '/areas/', label: 'Areas and prices', icon: MapPin },
    { href: '/coupons/', label: 'Coupons', icon: Tag },
  ] },
  { title: 'Customers hear', items: [
    { href: '/messages/', label: 'App messages', icon: Bell },
    { href: '/reviews/', label: 'Reviews', icon: Star },
    { href: '/referrals/', label: 'Referrals', icon: Gift },
  ] },
  { title: 'Business', items: [
    { href: '/reports/', label: 'Reports', icon: ChartColumn },
    { href: '/settings/', label: 'Settings', icon: Settings },
    { href: '/team/', label: 'Admin team', icon: ShieldCheck },
    { href: '/activity/', label: 'Activity log', icon: History },
  ] },
];
