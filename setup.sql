-- transfer-picker: run once in the Supabase SQL Editor.
-- No policies on the table: only the two functions below can read/write, and only with the secret code.
create table if not exists public.transfer_picks (
  code_hash  text primary key,
  data       jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);
alter table public.transfer_picks enable row level security;
revoke all on public.transfer_picks from anon, authenticated;

create or replace function public.transfer_load(p_code text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare h text; r jsonb;
begin
  if p_code is null or length(p_code) < 6 then raise exception 'code_too_short'; end if;
  h := encode(sha256(convert_to('transfer-picker:' || p_code, 'utf8')), 'hex');
  select data || jsonb_build_object('updatedAt', updated_at) into r from public.transfer_picks where code_hash = h;
  return r;
end $$;

create or replace function public.transfer_save(p_code text, p_data jsonb)
returns timestamptz language plpgsql security definer set search_path = public as $$
declare h text; t timestamptz := now();
begin
  if p_code is null or length(p_code) < 6 then raise exception 'code_too_short'; end if;
  if pg_column_size(p_data) > 20000 then raise exception 'data_too_large'; end if;
  h := encode(sha256(convert_to('transfer-picker:' || p_code, 'utf8')), 'hex');
  insert into public.transfer_picks(code_hash, data, updated_at) values (h, p_data, t)
  on conflict (code_hash) do update set data = excluded.data, updated_at = t;
  return t;
end $$;

revoke all on function public.transfer_load(text), public.transfer_save(text, jsonb) from public;
grant execute on function public.transfer_load(text), public.transfer_save(text, jsonb) to anon, authenticated;
notify pgrst, 'reload schema';
