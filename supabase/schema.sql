-- Pristal Supabase schema. Run once in Supabase SQL Editor.
-- Never expose the service_role key in frontend code.

create extension if not exists pgcrypto;

create table if not exists public.profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  discord_id text not null unique check (discord_id ~ '^[0-9]{5,25}$'),
  username text not null default 'Игрок',
  avatar_url text,
  minecraft_nick text,
  created_at timestamptz not null default now(),
  xp_total bigint not null default 0 check (xp_total >= 0),
  level integer not null default 1 check (level >= 1),
  xp_in_level integer not null default 0 check (xp_in_level >= 0),
  xp_to_next integer not null default 100 check (xp_to_next > 0),
  prist_balance bigint not null default 0 check (prist_balance >= 0),
  rubles_credited numeric(12,2) not null default 0 check (rubles_credited >= 0)
);

create table if not exists public.badge_definitions (
  code text primary key,
  title text not null,
  description text not null,
  icon text not null,
  rarity text not null default 'common',
  is_time_based boolean not null default false
);

insert into public.badge_definitions(code,title,description,icon,rarity,is_time_based) values
 ('newcomer','Новичок','Выдаётся автоматически при первой регистрации аккаунта Pristal через Discord.','🌱','common',false),
 ('confident_user','Уверенный пользователь','Выдаётся автоматически спустя шесть календарных месяцев после регистрации.','⭐','rare',true)
on conflict (code) do update set title=excluded.title,description=excluded.description,icon=excluded.icon,rarity=excluded.rarity,is_time_based=excluded.is_time_based;

create table if not exists public.user_badges (
  user_id uuid not null references public.profiles(user_id) on delete cascade,
  badge_code text not null references public.badge_definitions(code),
  earned_at timestamptz not null default now(),
  primary key(user_id,badge_code)
);

create table if not exists public.cosmetics (
  id text primary key,
  kind text not null check (kind in ('avatar','background','badge')),
  title text not null,
  description text not null,
  preview text not null,
  price_prist bigint not null check (price_prist >= 0),
  active boolean not null default true,
  sort_order integer not null default 0
);

insert into public.cosmetics(id,kind,title,description,preview,price_prist,sort_order) values
 ('avatar_neon','avatar','Неоновый аватар','Неоновый аватар в фиолетово-бирюзовом стиле.','💠',250,10),
 ('avatar_void','avatar','Пустота','Тёмный космический аватар.','🌌',500,20),
 ('avatar_crown','avatar','Королевская корона','Особый аватар для ценителей стиля.','👑',900,30),
 ('bg_aurora','background','Северное сияние','Переливающийся фон профиля.','🌈',350,40),
 ('bg_nether','background','Незер','Атмосферный фон в стиле Незера.','🔥',500,50),
 ('bg_end','background','Край','Космический фон с атмосферой Края.','🌠',750,60),
 ('badge_spark','badge','Искра','Значок из магазина. Можно приобрести за 150 Prist.','✨',150,70),
 ('badge_veteran','badge','Ветеран','Значок из магазина. Можно приобрести за 500 Prist.','🛡️',500,80),
 ('badge_legend','badge','Легенда','Значок из магазина. Можно приобрести за 1200 Prist.','🏆',1200,90)
on conflict (id) do update set kind=excluded.kind,title=excluded.title,description=excluded.description,preview=excluded.preview,price_prist=excluded.price_prist,sort_order=excluded.sort_order;

create table if not exists public.user_inventory (
  user_id uuid not null references public.profiles(user_id) on delete cascade,
  cosmetic_id text not null references public.cosmetics(id),
  purchased_at timestamptz not null default now(),
  price_paid bigint not null,
  primary key(user_id,cosmetic_id)
);

create table if not exists public.profile_equipped (
  user_id uuid not null references public.profiles(user_id) on delete cascade,
  kind text not null check (kind in ('avatar','background','badge')),
  cosmetic_id text not null references public.cosmetics(id),
  equipped_at timestamptz not null default now(),
  primary key(user_id,kind)
);

create table if not exists public.prist_transactions (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles(user_id) on delete cascade,
  amount bigint not null,
  balance_after bigint not null,
  reason text not null,
  reference text,
  created_at timestamptz not null default now()
);
create unique index if not exists prist_transactions_event_unique
on public.prist_transactions(user_id,reason,reference) where reference is not null;
create index if not exists prist_transactions_user_idx on public.prist_transactions(user_id,created_at desc);

create table if not exists public.ruble_credits (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles(user_id) on delete cascade,
  amount numeric(12,2) not null check (amount > 0),
  external_reference text not null unique,
  note text,
  credited_at timestamptz not null default now()
);

create unique index if not exists profiles_minecraft_nick_unique
on public.profiles(lower(minecraft_nick)) where minecraft_nick is not null;
create index if not exists profiles_leaderboard_idx on public.profiles(level desc,xp_total desc);

-- Create a profile and the starter badge on first successful Discord OAuth signup.
create or replace function public.handle_new_pristal_user()
returns trigger language plpgsql security definer set search_path=public,auth
as $pristal$
declare
  discord_snowflake text;
  display_name text;
begin
  discord_snowflake := coalesce(
    new.raw_user_meta_data->>'provider_id',
    new.raw_user_meta_data->>'sub',
    new.raw_user_meta_data->>'id'
  );
  if discord_snowflake is null or discord_snowflake !~ '^[0-9]{5,25}$' then
    raise exception 'discord_snowflake_missing_from_oauth_metadata';
  end if;
  display_name := coalesce(
    nullif(new.raw_user_meta_data->>'full_name',''),
    nullif(new.raw_user_meta_data->>'name',''),
    nullif(new.raw_user_meta_data->>'user_name',''),
    'Игрок'
  );
  insert into public.profiles(user_id,discord_id,username,avatar_url)
  values(new.id,discord_snowflake,display_name,new.raw_user_meta_data->>'avatar_url')
  on conflict(user_id) do update set
    username=excluded.username,
    avatar_url=coalesce(excluded.avatar_url,public.profiles.avatar_url);
  insert into public.user_badges(user_id,badge_code)
  values(new.id,'newcomer') on conflict do nothing;
  return new;
end;
$pristal$;

drop trigger if exists on_auth_user_created_pristal on auth.users;
create trigger on_auth_user_created_pristal after insert on auth.users
for each row execute procedure public.handle_new_pristal_user();

-- Six-month account badge replaces the starter badge.
create or replace function public.sync_pristal_time_badges()
returns void language plpgsql security definer set search_path=public
as $pristal$
begin
  insert into public.user_badges(user_id,badge_code)
  select p.user_id,'confident_user'
  from public.profiles p
  where p.created_at <= now() - interval '6 months'
  on conflict do nothing;
  delete from public.user_badges ub
  using public.profiles p
  where ub.user_id=p.user_id and ub.badge_code='newcomer'
    and p.created_at <= now() - interval '6 months';
end;
$pristal$;

create or replace function public.sync_my_pristal_badges()
returns void language plpgsql security definer set search_path=public,auth
as $pristal$
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  insert into public.user_badges(user_id,badge_code)
  select auth.uid(),'confident_user'
  from public.profiles p
  where p.user_id=auth.uid() and p.created_at <= now() - interval '6 months'
  on conflict do nothing;
  delete from public.user_badges
  where user_id=auth.uid() and badge_code='newcomer'
    and exists(select 1 from public.profiles where user_id=auth.uid() and created_at <= now() - interval '6 months');
end;
$pristal$;

-- Steam-like XP progression. Only a trusted backend may call this function.
create or replace function public.grant_prist_xp(p_user_id uuid,p_amount integer,p_reason text,p_reference text)
returns jsonb language plpgsql security definer set search_path=public
as $pristal$
declare
  p public.profiles%rowtype;
  remaining_xp bigint;
  need_xp integer;
begin
  if p_amount <= 0 or p_amount > 100000 then raise exception 'invalid_xp_amount'; end if;
  if p_reason is null or length(p_reason)>100 then raise exception 'invalid_xp_reason'; end if;
  if p_reference is null or length(p_reference)>160 then raise exception 'reference_required'; end if;
  if exists(select 1 from public.prist_transactions where user_id=p_user_id and reason='xp:'||p_reason and reference=p_reference) then
    return jsonb_build_object('ok',true,'duplicate',true);
  end if;
  select * into p from public.profiles where user_id=p_user_id for update;
  if not found then raise exception 'profile_not_found'; end if;
  remaining_xp := p.xp_in_level + p_amount;
  need_xp := p.xp_to_next;
  while remaining_xp >= need_xp loop
    remaining_xp := remaining_xp - need_xp;
    p.level := p.level + 1;
    need_xp := 100 + ((p.level - 1) * 25);
  end loop;
  update public.profiles set xp_total=xp_total+p_amount,level=p.level,xp_in_level=remaining_xp,xp_to_next=need_xp
  where user_id=p_user_id;
  insert into public.prist_transactions(user_id,amount,balance_after,reason,reference)
  values(p_user_id,0,p.prist_balance,'xp:'||p_reason,p_reference);
  return jsonb_build_object('ok',true,'level',p.level,'xp_in_level',remaining_xp,'xp_to_next',need_xp);
end;
$pristal$;

-- Purchase is atomic: price comes from the database, wallet row is locked.
create or replace function public.buy_pristal_cosmetic(p_cosmetic_id text)
returns jsonb language plpgsql security definer set search_path=public,auth
as $pristal$
declare
  uid uuid := auth.uid();
  item public.cosmetics%rowtype;
  current_balance bigint;
  new_balance bigint;
begin
  if uid is null then raise exception 'not_authenticated'; end if;
  select * into item from public.cosmetics where id=p_cosmetic_id and active=true;
  if not found then raise exception 'item_unavailable'; end if;
  if exists(select 1 from public.user_inventory where user_id=uid and cosmetic_id=item.id) then
    raise exception 'already_owned';
  end if;
  select prist_balance into current_balance from public.profiles where user_id=uid for update;
  if current_balance is null then raise exception 'profile_not_found'; end if;
  if current_balance < item.price_prist then raise exception 'insufficient_prist'; end if;
  new_balance := current_balance-item.price_prist;
  update public.profiles set prist_balance=new_balance where user_id=uid;
  insert into public.user_inventory(user_id,cosmetic_id,price_paid) values(uid,item.id,item.price_prist);
  insert into public.prist_transactions(user_id,amount,balance_after,reason,reference)
  values(uid,-item.price_prist,new_balance,'purchase:'||item.title,item.id);
  return jsonb_build_object('ok',true,'balance',new_balance,'item',item.id);
end;
$pristal$;

create or replace function public.equip_pristal_cosmetic(p_cosmetic_id text)
returns jsonb language plpgsql security definer set search_path=public,auth
as $pristal$
declare
  uid uuid := auth.uid();
  item public.cosmetics%rowtype;
begin
  if uid is null then raise exception 'not_authenticated'; end if;
  select c.* into item from public.cosmetics c
  join public.user_inventory i on i.cosmetic_id=c.id and i.user_id=uid
  where c.id=p_cosmetic_id and c.active=true;
  if not found then raise exception 'item_not_owned'; end if;
  insert into public.profile_equipped(user_id,kind,cosmetic_id)
  values(uid,item.kind,item.id)
  on conflict(user_id,kind) do update set cosmetic_id=excluded.cosmetic_id,equipped_at=now();
  return jsonb_build_object('ok',true,'kind',item.kind,'item',item.id);
end;
$pristal$;

-- Payment/admin server must verify a real payment before calling this.
create or replace function public.admin_credit_rubles(p_user_id uuid,p_amount numeric,p_external_reference text,p_note text default null)
returns jsonb language plpgsql security definer set search_path=public
as $pristal$
declare new_total numeric(12,2);
begin
  if p_amount <= 0 or p_amount > 1000000 or p_external_reference is null then raise exception 'invalid_credit'; end if;
  if exists(select 1 from public.ruble_credits where external_reference=p_external_reference) then
    select rubles_credited into new_total from public.profiles where user_id=p_user_id;
    return jsonb_build_object('ok',true,'duplicate',true,'rubles_credited',coalesce(new_total,0));
  end if;
  insert into public.ruble_credits(user_id,amount,external_reference,note)
  values(p_user_id,p_amount,p_external_reference,left(p_note,300));
  update public.profiles set rubles_credited=rubles_credited+p_amount
  where user_id=p_user_id returning rubles_credited into new_total;
  if new_total is null then raise exception 'profile_not_found'; end if;
  return jsonb_build_object('ok',true,'rubles_credited',new_total);
end;
$pristal$;

-- Trusted server-side Prist credit (rewards, verified top-ups or staff grants).
create or replace function public.admin_credit_prist(p_user_id uuid,p_amount bigint,p_external_reference text,p_note text default 'server credit')
returns jsonb language plpgsql security definer set search_path=public
as $pristal$
declare new_balance bigint;
begin
  if p_amount <= 0 or p_amount > 100000000 or p_external_reference is null or length(p_external_reference)>160 then
    raise exception 'invalid_prist_credit';
  end if;
  if exists(select 1 from public.prist_transactions where user_id=p_user_id and reason='admin_credit' and reference=p_external_reference) then
    select prist_balance into new_balance from public.profiles where user_id=p_user_id;
    return jsonb_build_object('ok',true,'duplicate',true,'balance',new_balance);
  end if;
  update public.profiles set prist_balance=prist_balance+p_amount
  where user_id=p_user_id returning prist_balance into new_balance;
  if new_balance is null then raise exception 'profile_not_found'; end if;
  insert into public.prist_transactions(user_id,amount,balance_after,reason,reference)
  values(p_user_id,p_amount,new_balance,'admin_credit',p_external_reference);
  return jsonb_build_object('ok',true,'balance',new_balance);
end;
$pristal$;

-- Preserve simple Minecraft nickname linking, with uniqueness enforced in the database.
create or replace function public.set_my_minecraft_nick(p_nick text)
returns jsonb language plpgsql security definer set search_path=public,auth
as $pristal$
declare clean_nick text;
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  clean_nick := nullif(trim(coalesce(p_nick,'')),'');
  if clean_nick is not null and clean_nick !~ '^[A-Za-z0-9_]{3,16}$' then raise exception 'invalid_minecraft_nick'; end if;
  update public.profiles set minecraft_nick=clean_nick where user_id=auth.uid();
  return jsonb_build_object('ok',true,'minecraft_nick',clean_nick);
exception when unique_violation then
  raise exception 'minecraft_nick_already_linked';
end;
$pristal$;

alter table public.profiles enable row level security;
alter table public.badge_definitions enable row level security;
alter table public.user_badges enable row level security;
alter table public.cosmetics enable row level security;
alter table public.user_inventory enable row level security;
alter table public.profile_equipped enable row level security;
alter table public.prist_transactions enable row level security;
alter table public.ruble_credits enable row level security;

drop policy if exists "Profiles are publicly readable" on public.profiles;
create policy "Users can read own profile" on public.profiles for select to authenticated using (auth.uid()=user_id);
drop policy if exists "Users can update own display profile" on public.profiles;
create policy "Users can update own display profile" on public.profiles for update to authenticated
using (auth.uid()=user_id) with check (auth.uid()=user_id);
create policy "Badge catalogue readable" on public.badge_definitions for select using (true);
create policy "Earned badges readable" on public.user_badges for select using (true);
create policy "Cosmetics catalogue readable" on public.cosmetics for select using (active=true);
create policy "Own inventory readable" on public.user_inventory for select to authenticated using (auth.uid()=user_id);
create policy "Own equipped cosmetics readable" on public.profile_equipped for select to authenticated using (auth.uid()=user_id);
create policy "Own transactions readable" on public.prist_transactions for select to authenticated using (auth.uid()=user_id);
create policy "Own ruble credits readable" on public.ruble_credits for select to authenticated using (auth.uid()=user_id);

revoke all on public.user_badges,public.user_inventory,public.profile_equipped,public.prist_transactions,public.ruble_credits from anon,authenticated;
grant select on public.profiles to authenticated;
grant select on public.badge_definitions,public.cosmetics to anon,authenticated;
grant select on public.user_badges,public.user_inventory,public.profile_equipped,public.prist_transactions,public.ruble_credits to authenticated;
grant update(username,avatar_url) on public.profiles to authenticated;

revoke all on function public.grant_prist_xp(uuid,integer,text,text) from public,anon,authenticated;
grant execute on function public.grant_prist_xp(uuid,integer,text,text) to service_role;
revoke all on function public.admin_credit_prist(uuid,bigint,text,text) from public,anon,authenticated;
grant execute on function public.admin_credit_prist(uuid,bigint,text,text) to service_role;
revoke all on function public.admin_credit_rubles(uuid,numeric,text,text) from public,anon,authenticated;
grant execute on function public.admin_credit_rubles(uuid,numeric,text,text) to service_role;
revoke all on function public.buy_pristal_cosmetic(text) from public,anon;
grant execute on function public.buy_pristal_cosmetic(text) to authenticated;
revoke all on function public.equip_pristal_cosmetic(text) from public,anon;
grant execute on function public.equip_pristal_cosmetic(text) to authenticated;
revoke all on function public.sync_my_pristal_badges() from public,anon;
grant execute on function public.sync_my_pristal_badges() to authenticated;
revoke all on function public.sync_pristal_time_badges() from public,anon,authenticated;
grant execute on function public.sync_pristal_time_badges() to service_role;
revoke update(minecraft_nick) on public.profiles from authenticated;
revoke all on function public.set_my_minecraft_nick(text) from public,anon;
grant execute on function public.set_my_minecraft_nick(text) to authenticated;

-- Optional daily job if pg_cron is enabled:
-- select cron.schedule('pristal-time-badges-daily','15 3 * * *','select public.sync_pristal_time_badges()');
