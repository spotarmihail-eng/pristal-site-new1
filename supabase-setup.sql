-- Pristal: Supabase schema, Discord OAuth profile, XP, badges, Prist wallet, cosmetics.
-- Run the whole file in Supabase Dashboard -> SQL Editor.

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  discord_id text unique,
  discord_username text,
  display_name text,
  avatar_url text,
  discord_linked_at timestamptz,
  total_xp bigint not null default 0 check (total_xp >= 0),
  level integer not null default 1 check (level >= 1),
  prist_balance bigint not null default 0 check (prist_balance >= 0),
  rub_balance numeric(12,2) not null default 0 check (rub_balance >= 0),
  rub_credited_total numeric(12,2) not null default 0 check (rub_credited_total >= 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.badge_catalog (
  id text primary key,
  title text not null,
  description text not null,
  badge_type text not null check (badge_type in ('system','shop')),
  price_prist bigint not null default 0 check (price_prist >= 0),
  icon text not null default '✦',
  is_active boolean not null default true
);

create table if not exists public.user_badges (
  user_id uuid not null references public.profiles(id) on delete cascade,
  badge_id text not null references public.badge_catalog(id),
  earned_at timestamptz not null default now(),
  source text not null default 'system',
  is_equipped boolean not null default false,
  primary key(user_id,badge_id)
);
create unique index if not exists user_badges_one_equipped_per_user
  on public.user_badges(user_id) where is_equipped;

create table if not exists public.cosmetic_catalog (
  id text primary key,
  category text not null check (category in ('avatar','background')),
  title text not null,
  description text not null,
  price_prist bigint not null check (price_prist >= 0),
  asset_path text not null,
  preview_css text not null default 'linear-gradient(135deg,#7c3aed,#c084fc)',
  is_active boolean not null default true
);

create table if not exists public.user_cosmetics (
  user_id uuid not null references public.profiles(id) on delete cascade,
  item_id text not null references public.cosmetic_catalog(id),
  purchased_at timestamptz not null default now(),
  primary key(user_id,item_id)
);

create table if not exists public.equipped_cosmetics (
  user_id uuid not null references public.profiles(id) on delete cascade,
  category text not null check (category in ('avatar','background')),
  item_id text not null references public.cosmetic_catalog(id),
  equipped_at timestamptz not null default now(),
  primary key(user_id,category)
);

create table if not exists public.wallet_transactions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  currency text not null check (currency in ('PRIST','RUB','XP')),
  amount numeric(14,2) not null,
  description text not null,
  external_reference text,
  created_at timestamptz not null default now()
);
create unique index if not exists wallet_transactions_external_ref_unique
  on public.wallet_transactions(currency,external_reference)
  where external_reference is not null;

-- Optional ledger for Discord message/event/record IDs imported by a trusted bot or webhook.
create table if not exists public.discord_records (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references public.profiles(id) on delete set null,
  discord_user_id text not null,
  discord_record_id text not null unique,
  record_kind text not null default 'message',
  record_payload jsonb not null default '{}'::jsonb,
  recorded_at timestamptz not null default now(),
  inserted_at timestamptz not null default now()
);

insert into public.badge_catalog(id,title,description,badge_type,price_prist,icon) values
 ('newcomer','Новичок','Выдаётся автоматически за первую привязку Discord-аккаунта к профилю Pristal.','system',0,'🌱'),
 ('confident','Уверенный пользователь','Автоматически заменяет значок «Новичок» спустя 6 месяцев после привязки Discord-аккаунта.','system',0,'💜'),
 ('night_crown','Корона ночи','Покупается в магазине украшений за 500 Prist. Значок показывает, что владелец приобрёл его за внутриигровую валюту.','shop',500,'👑'),
 ('void_mark','Знак Бездны','Покупается в магазине украшений за 750 Prist. Выдаётся после успешной покупки за Prist.','shop',750,'🌌'),
 ('prism_star','Призматическая звезда','Покупается в магазине украшений за 1000 Prist. Особый косметический значок профиля.','shop',1000,'✦')
on conflict (id) do update set title=excluded.title, description=excluded.description, badge_type=excluded.badge_type, price_prist=excluded.price_prist, icon=excluded.icon, is_active=true;

insert into public.cosmetic_catalog(id,category,title,description,price_prist,asset_path,preview_css) values
 ('avatar_aurora','avatar','Аватар «Аврора»','Неоновая фиолетовая рамка с сиянием.',250,'assets/cosmetics/avatar-aurora.svg','linear-gradient(135deg,#581c87,#c084fc)'),
 ('avatar_void','avatar','Аватар «Пустота»','Тёмный космический аватар с фиолетовым ядром.',350,'assets/cosmetics/avatar-void.svg','linear-gradient(135deg,#111827,#7c3aed)'),
 ('avatar_dragon','avatar','Аватар «Дракон»','Редкий драконий стиль для профиля.',500,'assets/cosmetics/avatar-dragon.svg','linear-gradient(135deg,#312e81,#ec4899)'),
 ('bg_nebula','background','Фон «Туманность»','Космическое сияние для карточки профиля.',300,'assets/cosmetics/bg-nebula.svg','radial-gradient(circle at 20% 20%,#c084fc,#312e81 48%,#090512)'),
 ('bg_ender','background','Фон «Эндер»','Тёмный фиолетовый фон с энергетическими вспышками.',450,'assets/cosmetics/bg-ender.svg','radial-gradient(circle at 70% 30%,#7e22ce,#111827 65%,#080611)'),
 ('bg_prism','background','Фон «Призма»','Переливающийся фон для владельцев редких профилей.',600,'assets/cosmetics/bg-prism.svg','linear-gradient(135deg,#4c1d95,#7e22ce,#be185d)')
on conflict (id) do update set category=excluded.category,title=excluded.title,description=excluded.description,price_prist=excluded.price_prist,asset_path=excluded.asset_path,preview_css=excluded.preview_css,is_active=true;

create or replace function public.pristal_touch_updated_at()
returns trigger language plpgsql set search_path = '' as $$
begin
  new.updated_at := now();
  return new;
end;
$$;
drop trigger if exists profiles_touch_updated_at on public.profiles;
create trigger profiles_touch_updated_at before update on public.profiles
for each row execute function public.pristal_touch_updated_at();

create or replace function public.pristal_handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles(id,display_name,avatar_url)
  values (
    new.id,
    coalesce(new.raw_user_meta_data->>'global_name',new.raw_user_meta_data->>'full_name',new.raw_user_meta_data->>'username',new.raw_user_meta_data->>'name'),
    coalesce(new.raw_user_meta_data->>'avatar_url',new.raw_user_meta_data->>'picture')
  ) on conflict (id) do nothing;
  return new;
end;
$$;
drop trigger if exists on_auth_user_created_pristal on auth.users;
create trigger on_auth_user_created_pristal after insert on auth.users
for each row execute function public.pristal_handle_new_user();

-- Backfill profiles for users already present in Supabase Auth.
insert into public.profiles(id,display_name,avatar_url,discord_id,discord_username,discord_linked_at)
select u.id,
       coalesce(u.raw_user_meta_data->>'global_name',u.raw_user_meta_data->>'full_name',u.raw_user_meta_data->>'username',u.raw_user_meta_data->>'name'),
       coalesce(u.raw_user_meta_data->>'avatar_url',u.raw_user_meta_data->>'picture'),
       i.provider_id,
       coalesce(i.identity_data->>'global_name',i.identity_data->>'username'),
       case when i.provider_id is not null then u.created_at else null end
from auth.users u
left join lateral (
  select provider_id,identity_data from auth.identities
  where user_id=u.id and provider='discord'
  order by created_at desc limit 1
) i on true
on conflict (id) do nothing;

insert into public.user_badges(user_id,badge_id,source,is_equipped)
select p.id,'newcomer','discord_link',true
from public.profiles p
where p.discord_id is not null
on conflict (user_id,badge_id) do nothing;

create or replace function public.sync_own_discord_identity()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_discord_id text;
  v_identity jsonb;
begin
  if v_user_id is null then raise exception 'Нужно войти через Discord.'; end if;
  select i.provider_id,i.identity_data into v_discord_id,v_identity
  from auth.identities i
  where i.user_id=v_user_id and i.provider='discord'
  order by i.created_at desc limit 1;
  if v_discord_id is null then raise exception 'Discord identity не найдена. Повтори вход через Discord.'; end if;
  update public.profiles set
    discord_id=v_discord_id,
    discord_username=coalesce(v_identity->>'global_name',v_identity->>'username',discord_username),
    avatar_url=coalesce(v_identity->>'avatar_url',v_identity->>'picture',
      case when v_identity ? 'avatar' and v_identity->>'avatar' is not null
        then 'https://cdn.discordapp.com/avatars/'||v_discord_id||'/'||v_identity->>'avatar'||'.png?size=256'
        else avatar_url end),
    discord_linked_at=coalesce(discord_linked_at,now())
  where id=v_user_id;
  insert into public.user_badges(user_id,badge_id,source,is_equipped)
  values(v_user_id,'newcomer','discord_link',true)
  on conflict(user_id,badge_id) do nothing;
  return jsonb_build_object('discord_id',v_discord_id,'username',coalesce(v_identity->>'global_name',v_identity->>'username'));
end;
$$;

create or replace function public.refresh_own_badges()
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_linked_at timestamptz;
begin
  if v_user_id is null then raise exception 'Нужно войти.'; end if;
  select discord_linked_at into v_linked_at from public.profiles where id=v_user_id;
  if v_linked_at is not null and v_linked_at <= now() - interval '6 months' then
    update public.user_badges set badge_id='confident',source='elapsed_6_months',earned_at=now()
    where user_id=v_user_id and badge_id='newcomer';
    insert into public.user_badges(user_id,badge_id,source,is_equipped)
    values(v_user_id,'confident','elapsed_6_months',not exists(select 1 from public.user_badges where user_id=v_user_id and is_equipped))
    on conflict(user_id,badge_id) do nothing;
  end if;
  return true;
end;
$$;

create or replace function public.purchase_cosmetic(p_item_id text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_item public.cosmetic_catalog%rowtype;
  v_balance bigint;
begin
  if v_user_id is null then raise exception 'Войди через Discord, чтобы совершить покупку.'; end if;
  select * into v_item from public.cosmetic_catalog where id=p_item_id and is_active for share;
  if not found then raise exception 'Товар не найден.'; end if;
  if exists(select 1 from public.user_cosmetics where user_id=v_user_id and item_id=p_item_id) then raise exception 'Этот предмет уже куплен.'; end if;
  select prist_balance into v_balance from public.profiles where id=v_user_id for update;
  if v_balance is null then raise exception 'Профиль не найден.'; end if;
  if v_balance < v_item.price_prist then raise exception 'Недостаточно Prist. Нужно: %.',v_item.price_prist; end if;
  update public.profiles set prist_balance=prist_balance-v_item.price_prist where id=v_user_id;
  insert into public.user_cosmetics(user_id,item_id) values(v_user_id,p_item_id);
  insert into public.wallet_transactions(user_id,currency,amount,description)
  values(v_user_id,'PRIST',-v_item.price_prist,'Покупка: '||v_item.title);
  return jsonb_build_object('ok',true,'balance',v_balance-v_item.price_prist);
end;
$$;

create or replace function public.purchase_badge(p_badge_id text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_badge public.badge_catalog%rowtype;
  v_balance bigint;
begin
  if v_user_id is null then raise exception 'Войди через Discord, чтобы купить значок.'; end if;
  select * into v_badge from public.badge_catalog where id=p_badge_id and badge_type='shop' and is_active for share;
  if not found then raise exception 'Покупаемый значок не найден.'; end if;
  if exists(select 1 from public.user_badges where user_id=v_user_id and badge_id=p_badge_id) then raise exception 'Этот значок уже есть в коллекции.'; end if;
  select prist_balance into v_balance from public.profiles where id=v_user_id for update;
  if v_balance is null then raise exception 'Профиль не найден.'; end if;
  if v_balance < v_badge.price_prist then raise exception 'Недостаточно Prist. Нужно: %.',v_badge.price_prist; end if;
  update public.profiles set prist_balance=prist_balance-v_badge.price_prist where id=v_user_id;
  insert into public.user_badges(user_id,badge_id,source,is_equipped) values(v_user_id,p_badge_id,'shop_purchase',false);
  insert into public.wallet_transactions(user_id,currency,amount,description)
  values(v_user_id,'PRIST',-v_badge.price_prist,'Покупка значка: '||v_badge.title);
  return jsonb_build_object('ok',true,'balance',v_balance-v_badge.price_prist);
end;
$$;

create or replace function public.equip_cosmetic(p_item_id text)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_category text;
begin
  if v_user_id is null then raise exception 'Нужно войти.'; end if;
  select category into v_category from public.cosmetic_catalog where id=p_item_id and is_active;
  if v_category is null then raise exception 'Предмет не найден.'; end if;
  if not exists(select 1 from public.user_cosmetics where user_id=v_user_id and item_id=p_item_id) then raise exception 'Сначала купи предмет.'; end if;
  insert into public.equipped_cosmetics(user_id,category,item_id)
  values(v_user_id,v_category,p_item_id)
  on conflict(user_id,category) do update set item_id=excluded.item_id,equipped_at=now();
  return true;
end;
$$;

create or replace function public.equip_badge(p_badge_id text)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare v_user_id uuid := auth.uid();
begin
  if v_user_id is null then raise exception 'Нужно войти.'; end if;
  if not exists(select 1 from public.user_badges where user_id=v_user_id and badge_id=p_badge_id) then raise exception 'У тебя нет этого значка.'; end if;
  update public.user_badges set is_equipped=false where user_id=v_user_id;
  update public.user_badges set is_equipped=true where user_id=v_user_id and badge_id=p_badge_id;
  return true;
end;
$$;

-- These three functions can only be called by a trusted server/Edge Function using the service_role key.
create or replace function public.admin_grant_prist(p_user_id uuid,p_amount bigint,p_description text,p_external_reference text default null)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare v_balance bigint;
begin
  if p_amount <= 0 then raise exception 'Сумма должна быть положительной.'; end if;
  if p_external_reference is not null and exists(select 1 from public.wallet_transactions where currency='PRIST' and external_reference=p_external_reference) then
    select prist_balance into v_balance from public.profiles where id=p_user_id; return v_balance;
  end if;
  update public.profiles set prist_balance=prist_balance+p_amount where id=p_user_id returning prist_balance into v_balance;
  if v_balance is null then raise exception 'Профиль не найден.'; end if;
  insert into public.wallet_transactions(user_id,currency,amount,description,external_reference)
  values(p_user_id,'PRIST',p_amount,coalesce(p_description,'Начисление Prist'),p_external_reference);
  return v_balance;
end;
$$;

create or replace function public.admin_grant_xp(p_user_id uuid,p_amount bigint,p_description text default 'Опыт Pristal')
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare v_xp bigint; v_level integer;
begin
  if p_amount <= 0 then raise exception 'Количество XP должно быть положительным.'; end if;
  update public.profiles set
    total_xp=total_xp+p_amount,
    level=floor((total_xp+p_amount)::numeric/100)::integer+1
  where id=p_user_id
  returning total_xp,level into v_xp,v_level;
  if v_xp is null then raise exception 'Профиль не найден.'; end if;
  insert into public.wallet_transactions(user_id,currency,amount,description)
  values(p_user_id,'XP',p_amount,p_description);
  return jsonb_build_object('total_xp',v_xp,'level',v_level,'progress_xp',mod(v_xp,100));
end;
$$;

create or replace function public.admin_credit_rubles(p_user_id uuid,p_amount numeric,p_external_reference text,p_description text default 'Пополнение баланса')
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare v_balance numeric(12,2); v_total numeric(12,2);
begin
  if p_amount <= 0 then raise exception 'Сумма должна быть положительной.'; end if;
  if p_external_reference is null or length(trim(p_external_reference))=0 then raise exception 'Нужен уникальный ID платежа.'; end if;
  if exists(select 1 from public.wallet_transactions where currency='RUB' and external_reference=p_external_reference) then
    select rub_balance,rub_credited_total into v_balance,v_total from public.profiles where id=p_user_id;
    return jsonb_build_object('rub_balance',v_balance,'rub_credited_total',v_total,'already_processed',true);
  end if;
  update public.profiles set rub_balance=rub_balance+p_amount,rub_credited_total=rub_credited_total+p_amount
  where id=p_user_id returning rub_balance,rub_credited_total into v_balance,v_total;
  if v_balance is null then raise exception 'Профиль не найден.'; end if;
  insert into public.wallet_transactions(user_id,currency,amount,description,external_reference)
  values(p_user_id,'RUB',p_amount,p_description,p_external_reference);
  return jsonb_build_object('rub_balance',v_balance,'rub_credited_total',v_total,'already_processed',false);
end;
$$;

-- Enable RLS and keep client-side write access deliberately narrow.
alter table public.profiles enable row level security;
alter table public.badge_catalog enable row level security;
alter table public.user_badges enable row level security;
alter table public.cosmetic_catalog enable row level security;
alter table public.user_cosmetics enable row level security;
alter table public.equipped_cosmetics enable row level security;
alter table public.wallet_transactions enable row level security;
alter table public.discord_records enable row level security;

revoke all on public.profiles,public.badge_catalog,public.user_badges,public.cosmetic_catalog,public.user_cosmetics,public.equipped_cosmetics,public.wallet_transactions,public.discord_records from anon,authenticated;
grant select on public.badge_catalog,public.cosmetic_catalog to anon,authenticated;
grant select on public.profiles,public.user_badges,public.user_cosmetics,public.equipped_cosmetics,public.wallet_transactions,public.discord_records to authenticated;
grant update(display_name) on public.profiles to authenticated;
-- Trusted Edge Functions/bots may read and write the protected records; never expose this role to the browser.
grant all on public.profiles,public.badge_catalog,public.user_badges,public.cosmetic_catalog,public.user_cosmetics,public.equipped_cosmetics,public.wallet_transactions,public.discord_records to service_role;

drop policy if exists "profiles_select_own" on public.profiles;
create policy "profiles_select_own" on public.profiles for select to authenticated using ((select auth.uid())=id);
drop policy if exists "profiles_update_own_display_name" on public.profiles;
create policy "profiles_update_own_display_name" on public.profiles for update to authenticated using ((select auth.uid())=id) with check ((select auth.uid())=id);
drop policy if exists "badge_catalog_read_active" on public.badge_catalog;
create policy "badge_catalog_read_active" on public.badge_catalog for select to anon,authenticated using (is_active);
drop policy if exists "user_badges_select_own" on public.user_badges;
create policy "user_badges_select_own" on public.user_badges for select to authenticated using ((select auth.uid())=user_id);
drop policy if exists "cosmetic_catalog_read_active" on public.cosmetic_catalog;
create policy "cosmetic_catalog_read_active" on public.cosmetic_catalog for select to anon,authenticated using (is_active);
drop policy if exists "user_cosmetics_select_own" on public.user_cosmetics;
create policy "user_cosmetics_select_own" on public.user_cosmetics for select to authenticated using ((select auth.uid())=user_id);
drop policy if exists "equipped_cosmetics_select_own" on public.equipped_cosmetics;
create policy "equipped_cosmetics_select_own" on public.equipped_cosmetics for select to authenticated using ((select auth.uid())=user_id);
drop policy if exists "wallet_transactions_select_own" on public.wallet_transactions;
create policy "wallet_transactions_select_own" on public.wallet_transactions for select to authenticated using ((select auth.uid())=user_id);
drop policy if exists "discord_records_select_own" on public.discord_records;
create policy "discord_records_select_own" on public.discord_records for select to authenticated using ((select auth.uid())=user_id);

-- No direct client-side writes to ownership, balances, XP, transaction ledger or Discord record log.
revoke all on function public.sync_own_discord_identity() from public,anon;
revoke all on function public.refresh_own_badges() from public,anon;
revoke all on function public.purchase_cosmetic(text) from public,anon;
revoke all on function public.purchase_badge(text) from public,anon;
revoke all on function public.equip_cosmetic(text) from public,anon;
revoke all on function public.equip_badge(text) from public,anon;
grant execute on function public.sync_own_discord_identity() to authenticated;
grant execute on function public.refresh_own_badges() to authenticated;
grant execute on function public.purchase_cosmetic(text) to authenticated;
grant execute on function public.purchase_badge(text) to authenticated;
grant execute on function public.equip_cosmetic(text) to authenticated;
grant execute on function public.equip_badge(text) to authenticated;

revoke all on function public.admin_grant_prist(uuid,bigint,text,text) from public,anon,authenticated;
revoke all on function public.admin_grant_xp(uuid,bigint,text) from public,anon,authenticated;
revoke all on function public.admin_credit_rubles(uuid,numeric,text,text) from public,anon,authenticated;
grant execute on function public.admin_grant_prist(uuid,bigint,text,text) to service_role;
grant execute on function public.admin_grant_xp(uuid,bigint,text) to service_role;
grant execute on function public.admin_credit_rubles(uuid,numeric,text,text) to service_role;

comment on table public.discord_records is 'Discord message/event/record IDs; write access is reserved for trusted bot or server integrations.';
comment on column public.profiles.discord_id is 'Discord account ID from the authenticated Supabase Discord identity.';
comment on column public.profiles.total_xp is 'Total Pristal XP; one account level per 100 XP.';
comment on column public.profiles.rub_credited_total is 'Lifetime total of real rubles credited after verified payment.';


-- Новогодний опрос 2026 и достижение Pristal 2026.
create table if not exists public.new_year_2026_feedback (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  liked text not null check (char_length(btrim(liked)) between 10 and 3000),
  improve text not null check (char_length(btrim(improve)) between 10 and 3000),
  submitted_at timestamptz not null default now()
);
alter table public.new_year_2026_feedback enable row level security;
drop policy if exists "Users can read own New Year feedback" on public.new_year_2026_feedback;
create policy "Users can read own New Year feedback"
  on public.new_year_2026_feedback for select to authenticated
  using (auth.uid() = user_id);

insert into public.badge_catalog(id,title,description,badge_type,price_prist,icon)
values (
  'pristal_2026',
  'Pristal 2026',
  'Особое достижение за участие в новогоднем опросе Pristal: поделись, что понравилось в проекте за год и что стоит улучшить.',
  'system', 0, '🎄'
)
on conflict (id) do update set
  title=excluded.title,
  description=excluded.description,
  badge_type='system',
  price_prist=0,
  icon=excluded.icon,
  is_active=true;

create or replace function public.submit_new_year_2026_survey(p_liked text, p_improve text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
begin
  if v_user_id is null then
    raise exception 'Войди через Discord, чтобы отправить ответ.';
  end if;
  if char_length(btrim(coalesce(p_liked,''))) < 10 or char_length(btrim(p_liked)) > 3000 then
    raise exception 'Напиши минимум 10 символов о том, что понравилось (максимум 3000).';
  end if;
  if char_length(btrim(coalesce(p_improve,''))) < 10 or char_length(btrim(p_improve)) > 3000 then
    raise exception 'Напиши минимум 10 символов о том, что нужно улучшить (максимум 3000).';
  end if;

  insert into public.new_year_2026_feedback(user_id,liked,improve)
  values(v_user_id,btrim(p_liked),btrim(p_improve))
  on conflict(user_id) do update set
    liked=excluded.liked,
    improve=excluded.improve,
    submitted_at=now();

  insert into public.user_badges(user_id,badge_id,source,is_equipped)
  values(v_user_id,'pristal_2026','new_year_2026_survey',false)
  on conflict(user_id,badge_id) do nothing;

  return jsonb_build_object('success',true,'achievement','Pristal 2026');
end;
$$;
revoke all on function public.submit_new_year_2026_survey(text,text) from public;
grant execute on function public.submit_new_year_2026_survey(text,text) to authenticated;
