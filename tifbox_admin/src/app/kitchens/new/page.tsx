'use client';
import { useRouter } from 'next/navigation';
import { rpc } from '@/lib/db';
import { ABOUT, NEW_KITCHEN, NEW_PLACE, PLACE, PRIVATE, slug } from '@/features/kitchen-form';
import { PASSWORD } from '@/features/people';
import { Card, PageHead } from '@/ui/controls';
import { Form, type Field } from '@/ui/form';

const PLACE2: Field[] = PLACE.map((f) => ({ ...f, name: `p_${f.name}` }));
export default function NewKitchen() {
  const router = useRouter();
  return (
    <div style={{ maxWidth: 820 }}>
      <PageHead back={{ href: '/kitchens/', label: 'Kitchens' }} title="Add a kitchen" sub="This makes the kitchen, its first outlet and the sign-in for the kitchen panel." />
      <Card><Form submit="Add kitchen" done="Kitchen added. Set its prices next." initial={{ ...NEW_KITCHEN, ...Object.fromEntries(Object.entries(NEW_PLACE).map(([k, v]) => [`p_${k}`, v])) }}
        fields={[
          { name: 'h1', label: 'Kitchen', type: 'heading' }, ...ABOUT, ...PRIVATE,
          { name: 'h2', label: 'First outlet', type: 'heading' }, ...PLACE2,
          { name: 'h3', label: 'Sign-in for the kitchen panel', type: 'heading' }, { name: 'email', label: 'Email', type: 'email', required: true }, PASSWORD,
        ]}
        onSubmit={async (v) => {
          const id = await rpc<string>('admin_create_vendor', {
            v_name: v.name, v_contact_name: v.contact_name, v_phone: v.phone, v_email: v.email, v_password: v.password, v_business_type: 'kitchen', v_gst_no: v.gst_no ?? '', v_negotiated_price: v.negotiated_price ?? 0,
            v_details: { kitchen_name: v.name, slug: `${slug(v.name)}-${v.phone.slice(-4)}`, banner_url: v.banner_url, description: v.description, is_approved: true, is_verified: v.is_verified, is_veg: v.is_veg, cuisine: v.cuisine, area: v.area, eta: v.eta, starting_price: v.starting_price, active_slots: v.active_slots },
            v_location_data: { ...Object.fromEntries(PLACE.map((f) => [f.name, v[`p_${f.name}`]])), active: true, priority_rank: 0, service_areas: [] },
          });
          router.push(`/kitchens/view/?id=${id}&tab=meals`);
        }} /></Card>
    </div>
  );
}
