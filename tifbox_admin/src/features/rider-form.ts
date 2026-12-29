'use client';
import { useQuery } from '@tanstack/react-query';
import { db, get } from '@/lib/db';
import type { Field, Values } from '@/ui/form';
import { useKitchens, useZones } from './shared';

export const RIDER_START: Values = { max_active_orders: 5, vehicle_type: 'Bike' };
export function useRiderFields(): Field[] {
  const zones = useZones(), kitchens = useKitchens();
  const areas = useQuery({ queryKey: ['options', 'areas'], queryFn: () => get<{ area_name: string }[]>(db.from('zone_areas').select('area_name').order('area_name')) }).data ?? [];
  return [
    { name: 'full_name', label: 'Full name', required: true, maxLength: 80, half: true }, { name: 'phone', label: 'Mobile number', type: 'tel', required: true, half: true },
    { name: 'vehicle_type', label: 'Vehicle', type: 'select', half: true, options: ['Bike', 'Scooter', 'Bicycle', 'Car'].map((v) => ({ value: v, label: v })) }, { name: 'license_number', label: 'Licence number', maxLength: 30, half: true },
    { name: 'zone_id', label: 'Zone', type: 'select', half: true, options: zones }, { name: 'max_active_orders', label: 'Orders at once', type: 'number', whole: true, min: 1, max: 100, required: true, half: true },
    { name: 'assigned_areas', label: 'Areas (none means any)', type: 'many', options: [...new Set(areas.map((a) => a.area_name))].map((v) => ({ value: v, label: v })) },
    { name: 'vendor_mapping', label: 'Kitchens (none means any)', type: 'many', options: kitchens },
  ];
}
export const riderPayload = (v: Values, old: Values) => ({ max_active_orders: v.max_active_orders, assigned_areas: v.assigned_areas, vendor_mapping: v.vendor_mapping, delivery_details: { ...old, vehicle_type: v.vehicle_type, license_number: v.license_number, zone_id: v.zone_id } });
