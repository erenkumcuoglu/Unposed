-- Davet programı (Eren, 2026-12-03):
--  - Davet edilen profilini tamamlayıp ilk karesini paylaşınca: davet eden 15, davet edilen 10 kredi.
--  - Davet edilenin ilk 90 gününde yaptığı her satın alma, davet edene 5 kredi kazandırır (paket büyüklüğünden bağımsız).
--  - Bonus satın almadan 48 saat sonra yazılır; bu sürede iade olursa hiç yazılmaz.
--  - Rakamların hepsi app_config'te; uygulama güncellemeden değiştirilebilir (ileride kademeli artış).
--  - Üst sınır yok (Eren: büyüten kullanıcıyı engellemeyelim); istismar görülürse moderatör hesap bazında müdahale eder.

insert into public.app_config (key, value, note) values
  ('referral_reward_referrer', '15', 'Davet edilen ilk karesini paylaşınca davet edene verilen kredi'),
  ('referral_reward_referee', '10', 'Davet edilen ilk karesini paylaşınca kendisine verilen kredi'),
  ('referral_purchase_bonus', '5', 'Davet edilenin her satın almasında davet edene verilen kredi (paket büyüklüğünden bağımsız)'),
  ('referral_purchase_days', '90', 'Satın alma bonusunun geçerli olduğu süre: davet edilenin kaydından itibaren gün'),
  ('referral_bonus_delay_hours', '48', 'Satın alma bonusu bu kadar saat sonra yazılır; bu sürede iade olursa yazılmaz')
on conflict (key) do nothing;
update public.app_config set note = 'Eski tek rakamlı davet ödülü; yerine referral_reward_referrer ve referral_reward_referee kullanılır'
where key = 'referral_reward';

-- İlk kare ödülü: iki rakam ayrı.
create or replace function private.reward_referral() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  r public.referrals;
begin
  select * into r from public.referrals where referee = new.user_id and status = 'pending' for update;
  if r.referee is null then
    return new;
  end if;
  update public.referrals set status = 'rewarded', rewarded_at = now() where referee = r.referee;
  perform private.grant_credits(r.referee, coalesce(private.config_int('referral_reward_referee'), 10),
                                'referral', r.referee::text || ':referee');
  perform private.grant_credits(r.referrer, coalesce(private.config_int('referral_reward_referrer'), 15),
                                'referral', r.referee::text || ':referrer');
  return new;
end
$$;

-- ── Satın alma bonusu ────────────────────────────────────────────────────
create table private.referral_bonuses (
  transaction_id text primary key,                 -- davet edilenin satın alma işlemi (defterdeki ref_id)
  referrer       uuid not null references public.profiles (id) on delete cascade,
  referee        uuid references public.profiles (id) on delete set null,
  amount         integer not null check (amount > 0),
  purchased_at   timestamptz not null default now(),
  due_at         timestamptz not null,
  status         text not null default 'pending' check (status in ('pending', 'granted', 'cancelled')),
  reason         text,                             -- iptal nedeni: refund | referrer_inactive
  settled_at     timestamptz
);
create index referral_bonuses_due on private.referral_bonuses (due_at) where status = 'pending';
create index referral_bonuses_referrer on private.referral_bonuses (referrer, status);

-- Satın alma deftere yazılınca: davet edilenin ilk 90 günündeyse bekleyen bonus açılır.
create or replace function private.queue_referral_bonus() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  r public.referrals;
  v_days int := coalesce(private.config_int('referral_purchase_days'), 90);
  v_amount int := coalesce(private.config_int('referral_purchase_bonus'), 5);
  v_delay int := coalesce(private.config_int('referral_bonus_delay_hours'), 48);
begin
  if new.reason <> 'purchase' or new.delta <= 0 or v_amount <= 0 then
    return new;
  end if;
  select * into r from public.referrals where referee = new.user_id;
  if r.referee is null or r.created_at < now() - make_interval(days => v_days) then
    return new;
  end if;
  insert into private.referral_bonuses (transaction_id, referrer, referee, amount, due_at)
  values (new.ref_id, r.referrer, r.referee, v_amount, now() + make_interval(hours => v_delay))
  on conflict (transaction_id) do nothing;
  return new;
end
$$;
create trigger credit_ledger_referral_bonus after insert on public.credit_ledger
  for each row execute function private.queue_referral_bonus();

-- İade (revoke_purchase_from_store store_refunds'a yazar): bekleyen bonus iptal.
create or replace function private.cancel_referral_bonus() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  update private.referral_bonuses set status = 'cancelled', reason = 'refund', settled_at = now()
  where transaction_id = new.transaction_id and status = 'pending';
  return new;
end
$$;
create trigger store_refunds_cancel_bonus after insert on private.store_refunds
  for each row execute function private.cancel_referral_bonus();

-- Süresi gelen bonuslar yazılır (pg_cron 15 dakikada bir). Davet eden askıda ya da banlıysa iptal.
create or replace function private.grant_due_referral_bonuses()
returns integer language plpgsql volatile security definer set search_path = '' as $$
declare
  b record;
  n int := 0;
begin
  for b in select rb.*, p.status as referrer_status from private.referral_bonuses rb
           join public.profiles p on p.id = rb.referrer
           where rb.status = 'pending' and rb.due_at <= now() order by rb.due_at limit 1000 for update of rb skip locked loop
    if b.referrer_status <> 'active' then
      update private.referral_bonuses set status = 'cancelled', reason = 'referrer_inactive', settled_at = now()
      where transaction_id = b.transaction_id;
    else
      perform private.grant_credits(b.referrer, b.amount, 'referral_purchase', b.transaction_id);
      update private.referral_bonuses set status = 'granted', settled_at = now() where transaction_id = b.transaction_id;
      n := n + 1;
    end if;
  end loop;
  return n;
end
$$;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('unposed-referral-bonus', '*/15 * * * *', 'select private.grant_due_referral_bonuses()');
  end if;
end
$$;

-- ── Uygulama: davet özeti ────────────────────────────────────────────────
-- Davet ettiklerinin adı ve durumu, kazanılan ve bekleyen kredi, geçerli kurallar.
create or replace function public.my_referrals()
returns jsonb language sql stable security definer set search_path = '' as $$
  with me as (select private.require_profile() as p),
  mine as (
    select r.*, pr.display_name from public.referrals r
    join public.profiles pr on pr.id = r.referee, me where r.referrer = (me.p).id
  )
  select jsonb_build_object(
    'code', (select (me.p).invite_code from me),
    'rules', jsonb_build_object(
      'referrer', coalesce(private.config_int('referral_reward_referrer'), 15),
      'referee', coalesce(private.config_int('referral_reward_referee'), 10),
      'purchase_bonus', coalesce(private.config_int('referral_purchase_bonus'), 5),
      'purchase_days', coalesce(private.config_int('referral_purchase_days'), 90),
      'delay_hours', coalesce(private.config_int('referral_bonus_delay_hours'), 48)),
    'invited', (select count(*) from mine),
    'joined', (select count(*) from mine where status = 'rewarded'),
    'earned', (select coalesce(sum(l.delta), 0) from public.credit_ledger l, me
               where l.user_id = (me.p).id and ((l.reason = 'referral' and l.ref_id like '%:referrer')
                                                 or l.reason = 'referral_purchase')),
    'pending', (select coalesce(sum(b.amount), 0) from private.referral_bonuses b, me
                where b.referrer = (me.p).id and b.status = 'pending'),
    'people', (select coalesce(jsonb_agg(jsonb_build_object(
                 'name', m.display_name, 'joined', m.status = 'rewarded', 'since', m.created_at,
                 'bonus_until', m.created_at + make_interval(days => coalesce(private.config_int('referral_purchase_days'), 90)),
                 'earned', coalesce((select sum(b.amount) from private.referral_bonuses b
                                     where b.referee = m.referee and b.status = 'granted'), 0)
                   + case when m.status = 'rewarded' then coalesce(private.config_int('referral_reward_referrer'), 15) else 0 end)
               order by m.created_at desc), '[]'::jsonb) from mine m)
  )
$$;

-- ── CMS: davet tablosu (servis anahtarı) ─────────────────────────────────
create or replace function public.mod_referrals(p_limit integer default 50)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'totals', jsonb_build_object(
      'referrals', (select count(*) from public.referrals),
      'joined', (select count(*) from public.referrals where status = 'rewarded'),
      'credits_first_photo', (select coalesce(sum(delta), 0) from public.credit_ledger where reason = 'referral'),
      'credits_purchase_bonus', (select coalesce(sum(delta), 0) from public.credit_ledger where reason = 'referral_purchase'),
      'bonus_pending', (select coalesce(sum(amount), 0) from private.referral_bonuses where status = 'pending'),
      'bonus_cancelled_refund', (select count(*) from private.referral_bonuses where reason = 'refund'),
      'purchases_from_referees', (select count(*) from private.referral_bonuses)),
    'top', (select coalesce(jsonb_agg(x order by (x->>'earned')::int desc), '[]'::jsonb) from (
      select jsonb_build_object('user', jsonb_build_object('id', p.id, 'name', p.display_name, 'status', p.status),
        'invited', count(r.referee), 'joined', count(r.referee) filter (where r.status = 'rewarded'),
        'earned', (select coalesce(sum(l.delta), 0) from public.credit_ledger l where l.user_id = p.id
                   and ((l.reason = 'referral' and l.ref_id like '%:referrer') or l.reason = 'referral_purchase')),
        'referee_purchases', (select count(*) from private.referral_bonuses b where b.referrer = p.id)) as x
      from public.profiles p join public.referrals r on r.referrer = p.id
      group by p.id order by count(r.referee) desc limit least(greatest(p_limit, 1), 200)) s)
  )
$$;

revoke execute on function
  private.queue_referral_bonus(), private.cancel_referral_bonus(), private.grant_due_referral_bonuses()
from public, anon, authenticated;
revoke execute on function public.mod_referrals(integer) from public, anon, authenticated;
grant execute on function public.mod_referrals(integer) to service_role;
revoke execute on function public.my_referrals() from public, anon;
grant execute on function public.my_referrals() to authenticated;

-- ── Güvenlik (hukuk incelemesi, 2026-12-03) ──────────────────────────────
-- Kişi başına kazanç gönderilmez; yalnız toplam ve yoldaki kredi (Eren: "Yalnız toplam", 2026-12-03).
-- Davet edilen ile davet eden arasında engel varsa (iki yönde de) listede ad gizlenir; toplamlar kalır.
-- Hesabını silen davet edilen listeden düşer (referrals satırı hesapla silinir); kazanılmış kredi toplamda kalır.
create or replace function public.my_referrals()
returns jsonb language sql stable security definer set search_path = '' as $$
  with me as (select private.require_profile() as p),
  mine as (
    select r.*, pr.display_name,
           exists (select 1 from public.blocks b, me
                   where (b.blocker = (me.p).id and b.blocked = r.referee)
                      or (b.blocker = r.referee and b.blocked = (me.p).id)) as hidden
    from public.referrals r
    join public.profiles pr on pr.id = r.referee, me
    where r.referrer = (me.p).id and r.status <> 'void'
  )
  select jsonb_build_object(
    'code', (select (me.p).invite_code from me),
    'rules', jsonb_build_object(
      'referrer', coalesce(private.config_int('referral_reward_referrer'), 15),
      'referee', coalesce(private.config_int('referral_reward_referee'), 10),
      'purchase_bonus', coalesce(private.config_int('referral_purchase_bonus'), 5),
      'purchase_days', coalesce(private.config_int('referral_purchase_days'), 90),
      'delay_hours', coalesce(private.config_int('referral_bonus_delay_hours'), 48)),
    'invited', (select count(*) from mine),
    'joined', (select count(*) from mine where status = 'rewarded'),
    'earned', (select coalesce(sum(l.delta), 0) from public.credit_ledger l, me
               where l.user_id = (me.p).id and ((l.reason = 'referral' and l.ref_id like '%:referrer')
                                                 or l.reason = 'referral_purchase')),
    'pending', (select coalesce(sum(b.amount), 0) from private.referral_bonuses b, me
                where b.referrer = (me.p).id and b.status = 'pending'),
    'people', (select coalesce(jsonb_agg(case when m.hidden
                 then jsonb_build_object('name', null, 'hidden', true, 'joined', m.status = 'rewarded', 'bonus_until', null)
                 else jsonb_build_object(
                 'name', m.display_name, 'hidden', false, 'joined', m.status = 'rewarded',
                 'bonus_until', m.created_at + make_interval(days => coalesce(private.config_int('referral_purchase_days'), 90))) end
               order by m.created_at desc), '[]'::jsonb) from mine m)
  )
$$;

-- Geçersiz sayılan davet bonus doğurmaz.
create or replace function private.queue_referral_bonus() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  r public.referrals;
  v_days int := coalesce(private.config_int('referral_purchase_days'), 90);
  v_amount int := coalesce(private.config_int('referral_purchase_bonus'), 5);
  v_delay int := coalesce(private.config_int('referral_bonus_delay_hours'), 48);
begin
  if new.reason <> 'purchase' or new.delta <= 0 or v_amount <= 0 then
    return new;
  end if;
  select * into r from public.referrals where referee = new.user_id;
  if r.referee is null or r.status = 'void' or r.created_at < now() - make_interval(days => v_days) then
    return new;
  end if;
  -- Miktar ve tarih satın alma anında sabitlenir (sözleşme md. 13.13: satın alma anındaki miktar uygulanır).
  insert into private.referral_bonuses (transaction_id, referrer, referee, amount, due_at)
  values (new.ref_id, r.referrer, r.referee, v_amount, now() + make_interval(hours => v_delay))
  on conflict (transaction_id) do nothing;
  return new;
end
$$;

-- Moderatör: kötüye kullanımda davet ödüllerini iptal (sözleşme md. 13.13-f).
-- p_referee verilirse o davet, verilmezse davet edenin bütün davetleri. Bekleyen bonuslar iptal edilir;
-- p_deduct ise o davetlerden kazanılmış kredi davet edenin bakiyesinden düşülür (eksiye inmez). İşlem günlüğe yazılır.
alter table private.moderation_actions drop constraint moderation_actions_action_check;
alter table private.moderation_actions add constraint moderation_actions_action_check
  check (action in ('dismiss', 'remove_content', 'warn', 'suspend', 'ban', 'reinstate', 'void_referral'));

create or replace function public.mod_void_referral(p_referrer uuid, p_referee uuid default null, p_deduct boolean default false,
                                                    p_note text default null, p_mod uuid default null, p_mod_label text default null)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  v_refs uuid[];
  v_cancelled int;
  v_earned int;
  v_balance int;
  v_take int := 0;
  v_action bigint;
begin
  select array_agg(referee) into v_refs from public.referrals
  where referrer = p_referrer and (p_referee is null or referee = p_referee) and status <> 'void';
  if v_refs is null then
    raise exception 'referral_not_found';
  end if;
  update public.referrals set status = 'void' where referee = any (v_refs);
  update private.referral_bonuses set status = 'cancelled', reason = 'void', settled_at = now()
  where referee = any (v_refs) and status = 'pending';
  get diagnostics v_cancelled = row_count;

  insert into private.moderation_actions (target_user, target_ref, action, note, mod_id, mod_label)
  values (p_referrer, private.ref(p_referrer), 'void_referral', left(p_note, 1000), p_mod, left(p_mod_label, 60))
  returning id into v_action;

  if p_deduct then
    select coalesce(sum(l.delta), 0) into v_earned from public.credit_ledger l
    where l.user_id = p_referrer and ((l.reason = 'referral' and l.ref_id = any (select r::text || ':referrer' from unnest(v_refs) r))
          or (l.reason = 'referral_purchase' and l.ref_id in (select transaction_id from private.referral_bonuses
                                                               where referee = any (v_refs) and status = 'granted')));
    select balance into v_balance from public.wallets where user_id = p_referrer for update;
    v_take := least(v_earned, coalesce(v_balance, 0));
    if v_take > 0 then
      update public.wallets set balance = balance - v_take, updated_at = now() where user_id = p_referrer;
      insert into public.credit_ledger (user_id, delta, reason, ref_id) values (p_referrer, -v_take, 'referral_void', 'mod-' || v_action);
    end if;
  end if;
  perform private.record_identities(p_referrer);
  return jsonb_build_object('voided', cardinality(v_refs), 'bonuses_cancelled', v_cancelled, 'credits_deducted', v_take);
end
$$;
revoke execute on function public.mod_void_referral(uuid, uuid, boolean, text, uuid, text) from public, anon, authenticated;
grant execute on function public.mod_void_referral(uuid, uuid, boolean, text, uuid, text) to service_role;
