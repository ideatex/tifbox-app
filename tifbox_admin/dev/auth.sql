-- DEVELOPMENT ONLY. Makes a plain PostgreSQL answer like Supabase does.
create or replace function auth.jwt() returns jsonb language sql stable as $$ select coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb $$;
create or replace function auth.uid() returns uuid language sql stable as $$ select coalesce(nullif(current_setting('request.jwt.claim.sub', true), ''), auth.jwt() ->> 'sub')::uuid $$;
create or replace function auth.role() returns text language sql stable as $$ select coalesce(nullif(current_setting('request.jwt.claim.role', true), ''), auth.jwt() ->> 'role') $$;
create schema if not exists dev;
grant usage on schema dev to service_role;
create or replace function dev.login(p_email text, p_password text) returns jsonb language sql security definer set search_path = extensions, public as $$
  select jsonb_build_object('id', id, 'email', email, 'aud', 'authenticated', 'role', 'authenticated', 'app_metadata', '{}'::jsonb, 'user_metadata', coalesce(raw_user_meta_data, '{}'), 'created_at', created_at)
  from auth.users where lower(email) = lower(p_email) and case when encrypted_password like '$2%' then encrypted_password = crypt(p_password, encrypted_password) else false end $$;
revoke all on function dev.login(text, text) from public, anon, authenticated;
grant execute on function dev.login(text, text) to service_role;
-- Sign-in by code, with the same rules as Supabase: new accounts only when asked for, one use, an expiry.
create table if not exists dev.codes (phone text primary key, code text not null, sent_at timestamptz not null default now(), expires_at timestamptz not null);
create or replace function dev.send_code(p_phone text, p_create boolean, p_wait int, p_code text) returns text language plpgsql security definer set search_path = public as $$
declare v text := regexp_replace(p_phone, '[^0-9]', '', 'g');
begin
  if v !~ '^91[6-9][0-9]{9}$' then return 'validation_failed'; end if;
  if exists (select 1 from auth.users where phone = v and banned_until > now()) then return 'user_banned'; end if;
  if not exists (select 1 from auth.users where phone = v) then
    if not p_create then return 'otp_disabled'; end if;
    begin insert into auth.users (instance_id, id, aud, role, phone, raw_app_meta_data, raw_user_meta_data) values ('00000000-0000-0000-0000-000000000000', gen_random_uuid(), 'authenticated', 'authenticated', v, '{"provider":"phone","providers":["phone"]}', '{}');
    exception when others then return 'unexpected_failure'; end;
  end if;
  if exists (select 1 from dev.codes where phone = v and sent_at > now() - make_interval(secs => p_wait)) then return 'over_sms_send_rate_limit'; end if;
  insert into dev.codes values (v, p_code, now(), now() + interval '10 minutes') on conflict (phone) do update set code = excluded.code, sent_at = now(), expires_at = excluded.expires_at;
  return 'ok';
end $$;
create or replace function dev.check_code(p_phone text, p_code text) returns jsonb language plpgsql security definer set search_path = public as $$
declare v text := regexp_replace(p_phone, '[^0-9]', '', 'g');
begin
  -- The row stays: the wait before the next code also counts after this one was used.
  update dev.codes set expires_at = now() where phone = v and code = p_code and expires_at > now();
  if not found then return null; end if;
  update auth.users set phone_confirmed_at = coalesce(phone_confirmed_at, now()), last_sign_in_at = now() where phone = v;
  return (select jsonb_build_object('id', id, 'phone', phone, 'email', coalesce(email, ''), 'aud', 'authenticated', 'role', 'authenticated', 'app_metadata', '{}'::jsonb, 'user_metadata', coalesce(raw_user_meta_data, '{}'), 'created_at', created_at) from auth.users where phone = v);
end $$;
revoke all on function dev.send_code(text, boolean, int, text), dev.check_code(text, text) from public, anon, authenticated;
grant execute on function dev.send_code(text, boolean, int, text), dev.check_code(text, text) to service_role;
do $$ begin if not exists (select 1 from pg_roles where rolname = 'authenticator') then create role authenticator login noinherit; end if; end $$;
alter role authenticator login;
grant anon, authenticated, service_role to authenticator;

-- Files: the caller's own rights decide, as in Supabase.
grant usage on schema dev to anon, authenticated;
create or replace function dev.put_object(p_bucket text, p_name text) returns void language sql set search_path = public, extensions as $$ insert into storage.objects (bucket_id, name) values (p_bucket, p_name) $$;
create or replace function dev.can_read(p_bucket text, p_name text) returns boolean language sql stable set search_path = public, extensions as $$ select exists (select 1 from storage.objects where bucket_id = p_bucket and name = p_name) $$;
grant usage on schema storage to anon, authenticated; grant select, insert on storage.objects to anon, authenticated; grant select on storage.buckets to anon, authenticated;
grant execute on function dev.put_object(text, text), dev.can_read(text, text) to anon, authenticated;

-- What the service key can do in Supabase: add an account, remove files.
create or replace function dev.add_user(p_email text, p_password text, p_app jsonb, p_user jsonb) returns uuid language sql security definer set search_path = extensions, public as $$
  insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at)
  values ('00000000-0000-0000-0000-000000000000', gen_random_uuid(), 'authenticated', 'authenticated', p_email, crypt(p_password, gen_salt('bf', 4)), now(), p_app, p_user, now()) returning id $$;
create or replace function dev.remove_objects(p_bucket text, p_names text[]) returns void language sql security definer set search_path = public set storage.allow_delete_query = 'true' as $$ delete from storage.objects where bucket_id = p_bucket and name = any (p_names) $$;
revoke all on function dev.add_user(text, text, jsonb, jsonb), dev.remove_objects(text, text[]) from public, anon, authenticated;
grant execute on function dev.add_user(text, text, jsonb, jsonb), dev.remove_objects(text, text[]) to service_role;
