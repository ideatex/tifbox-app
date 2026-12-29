-- For the OLD project (still live). Paste into its SQL editor and run once. Changes no customer, order or kitchen row.
-- Today anyone can sign up as an admin, turn their own account into an admin, or make rider accounts without signing in. This closes that.
-- The new project gets the full version of these rules during the move.
begin;

-- A role is never taken from what the person sends.
create or replace function public.guard_new_profile() returns trigger language plpgsql set search_path = public, pg_temp as $$
begin
  if (session_user = 'supabase_auth_admin' or current_user in ('anon', 'authenticated')) and not coalesce(public.is_admin(auth.uid()), false) then
    new.role := 'customer'; new.wallet_balance := 0;
  end if;
  return new;
end $$;
drop trigger if exists tr_guard_new_profile on public.profiles;
create trigger tr_guard_new_profile before insert on public.profiles for each row execute function public.guard_new_profile();
revoke delete, truncate on public.profiles from anon, authenticated;

-- Admin rules look at the profile, not at what the person wrote about themselves.
do $$ declare p record; begin
  for p in select tablename, policyname from pg_policies where schemaname = 'public' and qual ~ 'user_metadata' loop
    execute format('alter policy %I on public.%I using (public.is_admin(auth.uid()))', p.policyname, p.tablename);
  end loop;
end $$;

-- Visitors who are not signed in may not start these. Signed-in staff still can.
do $$ declare f regprocedure; r text; begin
  for f in select oid from pg_proc where pronamespace = 'public'::regnamespace and proname in (
    'internal_handle_admin_auth_insertion', 'admin_create_delivery_partner', 'vendor_create_customer', 'vendor_create_customer_v2', 'vendor_create_delivery_partner',
    'create_order_serverless', 'client_create_order_v2', 'repair_order_ledger', 'vendor_bulk_update_meal_status', 'vendor_apply_skip_day', 'vendor_resume_skip_day',
    'vendor_hold_subscription', 'vendor_resume_subscription') loop
    execute format('grant execute on function %s to authenticated, service_role', f);
    execute format('revoke all on function %s from public, anon', f);
  end loop;
  for f in select oid from pg_proc where pronamespace = 'public'::regnamespace and proname = 'internal_handle_admin_auth_insertion' loop execute format('revoke all on function %s from authenticated', f); end loop;
end $$;

commit;

-- Afterwards look at this list. Every name in it must be someone you know:
select email, phone, full_name, created_at from public.profiles where role = 'admin' order by created_at;

-- UNDO: drop trigger tr_guard_new_profile on public.profiles; drop function public.guard_new_profile();
