-- Persona üretim hattı (CMS → Unposed → Persona stüdyosu; Eren, 2026-12-01).
--
-- Amaç: karakter bir kez kurulup kilitlenince "özü" sabit kalsın; yeni kareler yalnızca sahne
-- değişkenleriyle (kıyafet, mekan, konu, zaman/ışık, çekim şekli, mood) üretilsin.
--
-- Kilitli kimlik = DNA (yüz, ten, saç rengi/uzunluğu, fizik, işaretler) + ÇAPA KARE (personanın yüzü).
--   Kilitlemek için çapa kare seçilmiş olmalı; kilitliyken çapa değişmez.
-- Referans kareler (persona.refs): her karenin kaynağı kayıtlıdır.
--   generated     : bizim üretim hattımızın ürettiği kare (onay gerekmez)
--   upload_ai     : dışarıda yapay zekâyla üretilmiş; yükleyen gerçek bir kişiye ait olmadığını onaylar
--   upload_person : gerçek bir kişinin fotoğrafı; kişinin adı, onay tarihi ve yazılı onayın varlığı zorunlu
-- Üretim kuyruğu (persona.jobs): panel iş açar, Eren'in Mac'indeki işçi alır, üretir, kareyi geri yükler.
--   İşçi Mac'te çalışır; veritabanına doğrudan bağlanmaz, yalnızca persona-desk'e işçi anahtarıyla gelir.
-- Üretilen kareler (persona.frames): onay bekler; onaylanan kare çapa yapılabilir ya da uygulamaya
--   personanın aktif karesi olarak yayımlanabilir. Reddedilen kare uygulamaya hiç çıkmaz.
-- Silme: persona_purge_images personanın tüm referans ve üretilmiş karelerini, işlerini siler
--   (dosya yolları döner, dosyaları edge function siler) ve kilidi açar. Yalnızca super admin.

-- ── Tablolar ──────────────────────────────────────────────────────────────
create table persona.refs (
  id              uuid primary key,
  persona_id      uuid not null references persona.accounts (user_id) on delete cascade,
  path            text not null unique check (char_length(path) <= 200),
  source          text not null check (source in ('generated', 'upload_ai', 'upload_person')),
  consent_person  text check (char_length(consent_person) <= 120),
  consent_on      date,
  consent_note    text check (char_length(consent_note) <= 300),
  added_by        uuid not null references persona.moderators (id),
  added_at        timestamptz not null default now(),
  constraint refs_person_consent check (
    source <> 'upload_person' or (coalesce(btrim(consent_person), '') <> '' and consent_on is not null))
);
create index refs_persona on persona.refs (persona_id, added_at);

alter table persona.accounts
  add column anchor_ref uuid references persona.refs (id) on delete set null;

create table persona.jobs (
  id           uuid primary key default gen_random_uuid(),
  persona_id   uuid not null references persona.accounts (user_id) on delete cascade,
  kind         text not null check (kind in ('anchor', 'frame')),
  variant_id   uuid references persona.variants (id) on delete set null,
  prompt       text not null check (char_length(prompt) between 1 and 12000),
  negative     text not null default '' check (char_length(negative) <= 2000),
  count        smallint not null check (count between 1 and 4),
  refs         jsonb not null default '[]'::jsonb check (jsonb_typeof(refs) = 'array'),
  status       text not null default 'queued' check (status in ('queued', 'running', 'done', 'failed', 'cancelled')),
  worker       text,
  claimed_at   timestamptz,
  beat_at      timestamptz,
  finished_at  timestamptz,
  error        text check (char_length(error) <= 500),
  created_by   uuid not null references persona.moderators (id),
  created_at   timestamptz not null default now()
);
create index jobs_queue on persona.jobs (status, created_at);
create index jobs_persona on persona.jobs (persona_id, created_at desc);

create table persona.frames (
  id          uuid primary key,
  job_id      uuid not null references persona.jobs (id) on delete cascade,
  persona_id  uuid not null references persona.accounts (user_id) on delete cascade,
  path        text not null unique check (char_length(path) <= 200),
  thumb_path  text not null unique check (char_length(thumb_path) <= 200),
  seed        integer,
  model       text check (char_length(model) <= 120),
  status      text not null default 'pending' check (status in ('pending', 'approved', 'rejected', 'published')),
  decided_by  uuid references persona.moderators (id),
  decided_at  timestamptz,
  photo_id    uuid,
  created_at  timestamptz not null default now()
);
create index frames_persona on persona.frames (persona_id, created_at desc);

create table persona.workers (
  name       text primary key check (char_length(name) between 1 and 60),
  state      text not null default 'idle' check (char_length(state) <= 40),
  detail     text check (char_length(detail) <= 300),
  last_seen  timestamptz not null default now()
);

alter table persona.refs    enable row level security;
alter table persona.jobs    enable row level security;
alter table persona.frames  enable row level security;
alter table persona.workers enable row level security;
revoke all on persona.refs, persona.jobs, persona.frames, persona.workers from public, anon, authenticated;
grant select, insert, update, delete on persona.refs, persona.jobs, persona.frames, persona.workers to service_role;

-- ── Okuma ─────────────────────────────────────────────────────────────────
-- Stüdyo görünümü: DNA, çapa, referanslar, son işler ve kareler, işçi durumu. Dosya yolları döner;
-- imzalı adresleri edge function ekler.
create or replace function public.persona_studio(p_persona uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  a persona.accounts := persona.require(p_persona, false);
begin
  return jsonb_build_object(
    'dna', a.dna,
    'locked_at', a.dna_locked_at,
    'locked_by', (select m.label from persona.moderators m where m.id = a.dna_locked_by),
    'updated_at', a.dna_updated_at,
    'updated_by', (select m.label from persona.moderators m where m.id = a.dna_updated_by),
    'anchor', (select jsonb_build_object('id', r.id, 'path', r.path, 'source', r.source) from persona.refs r where r.id = a.anchor_ref),
    'refs', coalesce((
      select jsonb_agg(jsonb_build_object('id', r.id, 'path', r.path, 'source', r.source, 'consent_person', r.consent_person,
                                          'consent_on', r.consent_on, 'consent_note', r.consent_note, 'added_at', r.added_at,
                                          'by', (select m.label from persona.moderators m where m.id = r.added_by))
                       order by r.added_at)
      from persona.refs r where r.persona_id = p_persona), '[]'::jsonb),
    'variants', coalesce((
      select jsonb_agg(jsonb_build_object('id', v.id, 'inputs', v.inputs, 'prompt', v.prompt, 'created_at', v.created_at,
                                          'by', (select m.label from persona.moderators m where m.id = v.created_by))
                       order by v.created_at desc)
      from (select * from persona.variants where persona_id = p_persona order by created_at desc limit 30) v), '[]'::jsonb),
    'jobs', coalesce((
      select jsonb_agg(jsonb_build_object('id', j.id, 'kind', j.kind, 'count', j.count, 'status', j.status, 'error', j.error,
                                          'created_at', j.created_at, 'claimed_at', j.claimed_at, 'finished_at', j.finished_at,
                                          'place', (select v.inputs ->> 'place' from persona.variants v where v.id = j.variant_id),
                                          'place_free', (select v.inputs ->> 'place_free' from persona.variants v where v.id = j.variant_id),
                                          'ahead', case when j.status = 'queued' then
                                            (select count(*) from persona.jobs q where q.status = 'queued' and q.created_at < j.created_at) end,
                                          'by', (select m.label from persona.moderators m where m.id = j.created_by))
                       order by j.created_at desc)
      from (select * from persona.jobs where persona_id = p_persona order by created_at desc limit 20) j), '[]'::jsonb),
    'frames', coalesce((
      select jsonb_agg(jsonb_build_object('id', f.id, 'job_id', f.job_id, 'kind', (select j.kind from persona.jobs j where j.id = f.job_id),
                                          'path', f.path, 'thumb_path', f.thumb_path, 'seed', f.seed, 'model', f.model,
                                          'status', f.status, 'decided_at', f.decided_at, 'created_at', f.created_at,
                                          'decided_by', (select m.label from persona.moderators m where m.id = f.decided_by))
                       order by f.created_at desc)
      from (select * from persona.frames where persona_id = p_persona and status <> 'rejected' order by created_at desc limit 60) f), '[]'::jsonb),
    'worker', (select jsonb_build_object('name', w.name, 'state', w.state, 'detail', w.detail, 'last_seen', w.last_seen)
               from persona.workers w order by w.last_seen desc limit 1));
end
$$;

-- ── Kilit: çapa kare olmadan kilitlenmez ──────────────────────────────────
create or replace function public.persona_lock_dna(p_persona uuid, p_mod uuid, p_lock boolean)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  a persona.accounts := persona.require(p_persona, false);
begin
  perform persona.require_mod(p_mod);
  if p_lock and a.dna = '{}'::jsonb then
    raise exception 'dna_empty';
  end if;
  if p_lock and a.anchor_ref is null then
    raise exception 'anchor_missing';
  end if;
  update persona.accounts
     set dna_locked_at = case when p_lock then now() end,
         dna_locked_by = case when p_lock then p_mod end,
         dna_updated_at = now(), dna_updated_by = p_mod
   where user_id = p_persona;
  return public.persona_studio(p_persona);
end
$$;

-- ── Referans kareler ──────────────────────────────────────────────────────
create or replace function public.persona_add_ref(p_persona uuid, p_mod uuid, p_id uuid, p_path text, p_source text,
                                                  p_consent_person text, p_consent_on date, p_consent_note text, p_confirmed boolean)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
begin
  perform persona.require_mod(p_mod);
  perform persona.require(p_persona, false);
  if p_source not in ('upload_ai', 'upload_person') then
    raise exception 'bad_request';
  end if;
  -- Onay kutusu her iki yükleme türünde zorunlu: ya "gerçek bir kişi değil" ya da "kişinin yazılı onayı var".
  if p_confirmed is not true then
    raise exception 'consent_required';
  end if;
  if p_source = 'upload_person' and (coalesce(btrim(p_consent_person), '') = '' or p_consent_on is null or p_consent_on > current_date) then
    raise exception 'consent_required';
  end if;
  if (select count(*) from persona.refs where persona_id = p_persona) >= 12 then
    raise exception 'too_many_refs';
  end if;
  insert into persona.refs (id, persona_id, path, source, consent_person, consent_on, consent_note, added_by)
  values (p_id, p_persona, p_path, p_source,
          case when p_source = 'upload_person' then btrim(p_consent_person) end,
          case when p_source = 'upload_person' then p_consent_on end,
          nullif(btrim(coalesce(p_consent_note, '')), ''), p_mod);
  return public.persona_studio(p_persona);
end
$$;

-- Silinecek dosyanın yolunu döner. Kilitliyken çapa kare silinemez.
create or replace function public.persona_remove_ref(p_persona uuid, p_mod uuid, p_ref uuid)
returns text language plpgsql volatile security definer set search_path = '' as $$
declare
  a persona.accounts := persona.require(p_persona, false);
  v_path text;
begin
  perform persona.require_mod(p_mod);
  if a.anchor_ref = p_ref and a.dna_locked_at is not null then
    raise exception 'anchor_locked';
  end if;
  delete from persona.refs where id = p_ref and persona_id = p_persona returning path into v_path;
  if v_path is null then
    raise exception 'not_found';
  end if;
  return v_path;
end
$$;

create or replace function public.persona_set_anchor(p_persona uuid, p_mod uuid, p_ref uuid)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  a persona.accounts := persona.require(p_persona, false);
begin
  perform persona.require_mod(p_mod);
  if a.dna_locked_at is not null then
    raise exception 'dna_locked';
  end if;
  if not exists (select 1 from persona.refs where id = p_ref and persona_id = p_persona) then
    raise exception 'not_found';
  end if;
  update persona.accounts set anchor_ref = p_ref, dna_updated_at = now(), dna_updated_by = p_mod where user_id = p_persona;
  return public.persona_studio(p_persona);
end
$$;

-- Üretilmiş kareyi referansa çevirir (dosyayı edge function kopyalar; p_path yeni yoldur). İstenirse çapa yapar.
create or replace function public.persona_frame_to_ref(p_persona uuid, p_mod uuid, p_frame uuid, p_ref uuid, p_path text, p_anchor boolean)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  a persona.accounts := persona.require(p_persona, false);
begin
  perform persona.require_mod(p_mod);
  if p_anchor and a.dna_locked_at is not null then
    raise exception 'dna_locked';
  end if;
  if not exists (select 1 from persona.frames where id = p_frame and persona_id = p_persona and status <> 'rejected') then
    raise exception 'not_found';
  end if;
  if (select count(*) from persona.refs where persona_id = p_persona) >= 12 then
    raise exception 'too_many_refs';
  end if;
  insert into persona.refs (id, persona_id, path, source, added_by) values (p_ref, p_persona, p_path, 'generated', p_mod);
  update persona.frames set status = case when status = 'published' then status else 'approved' end,
                            decided_by = p_mod, decided_at = now()
   where id = p_frame;
  if p_anchor then
    update persona.accounts set anchor_ref = p_ref, dna_updated_at = now(), dna_updated_by = p_mod where user_id = p_persona;
  end if;
  return public.persona_studio(p_persona);
end
$$;

-- ── İş açma ve iptal ──────────────────────────────────────────────────────
-- anchor: kilitlemeden önce ana komutla çapa adayları (DNA kayıtlı olmalı).
-- frame : kilitli kimlik + çapa + sahne değişkenleri. Varyant geçmişine de yazılır.
-- İşin referans listesi açıldığı anda sabitlenir: önce çapa, sonra diğer referanslar (en çok 4).
create or replace function public.persona_queue_job(p_persona uuid, p_mod uuid, p_kind text, p_inputs jsonb,
                                                    p_prompt text, p_negative text, p_count integer)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  a persona.accounts := persona.require(p_persona, false);
  v_variant uuid;
  v_refs jsonb;
begin
  perform persona.require_mod(p_mod);
  if p_kind not in ('anchor', 'frame') or coalesce(btrim(p_prompt), '') = '' or p_count not between 1 and 4 then
    raise exception 'bad_request';
  end if;
  if (select count(*) from persona.jobs where persona_id = p_persona and status in ('queued', 'running')) >= 3 then
    raise exception 'queue_full';
  end if;
  if p_kind = 'anchor' then
    if a.dna_locked_at is not null then
      raise exception 'dna_locked';
    end if;
    if a.dna = '{}'::jsonb then
      raise exception 'dna_empty';
    end if;
    -- Çapa adayları yüklenmiş referanslardan (varsa) yüz alır; yoksa yalnızca tariften üretilir.
    select coalesce(jsonb_agg(r.path order by r.added_at), '[]'::jsonb) into v_refs
      from (select * from persona.refs where persona_id = p_persona order by added_at limit 3) r;
  else
    if a.dna_locked_at is null then
      raise exception 'dna_not_locked';
    end if;
    if a.anchor_ref is null then
      raise exception 'anchor_missing';
    end if;
    if p_inputs is null or jsonb_typeof(p_inputs) <> 'object' then
      raise exception 'bad_request';
    end if;
    insert into persona.variants (persona_id, inputs, prompt, created_by) values (p_persona, p_inputs, p_prompt, p_mod)
    returning id into v_variant;
    select jsonb_build_array((select path from persona.refs where id = a.anchor_ref))
           || coalesce((select jsonb_agg(r.path order by r.added_at)
                          from (select * from persona.refs where persona_id = p_persona and id <> a.anchor_ref
                                order by added_at limit 3) r), '[]'::jsonb)
      into v_refs;
  end if;
  insert into persona.jobs (persona_id, kind, variant_id, prompt, negative, count, refs, created_by)
  values (p_persona, p_kind, v_variant, p_prompt, coalesce(p_negative, ''), p_count, v_refs, p_mod);
  return public.persona_studio(p_persona);
end
$$;

create or replace function public.persona_cancel_job(p_persona uuid, p_mod uuid, p_job uuid)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
begin
  perform persona.require_mod(p_mod);
  update persona.jobs set status = 'cancelled', finished_at = now()
   where id = p_job and persona_id = p_persona and status in ('queued', 'running');
  return public.persona_studio(p_persona);
end
$$;

-- ── Kare kararı ve yayın ──────────────────────────────────────────────────
create or replace function public.persona_frame_decide(p_persona uuid, p_mod uuid, p_frame uuid, p_status text)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
begin
  perform persona.require_mod(p_mod);
  if p_status not in ('approved', 'rejected', 'pending') then
    raise exception 'bad_request';
  end if;
  update persona.frames set status = p_status, decided_by = p_mod, decided_at = now()
   where id = p_frame and persona_id = p_persona and status <> 'published';
  if not found then
    raise exception 'not_found';
  end if;
  return public.persona_studio(p_persona);
end
$$;

-- Yayın öncesi: karenin yolları (edge function dosyaları uygulamanın kovasına kopyalar, sonra
-- persona_create_photo ve persona_frame_published çağrılır). Yalnızca kilitli personada.
create or replace function public.persona_frame_for_publish(p_persona uuid, p_mod uuid, p_frame uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  a persona.accounts := persona.require(p_persona, true);
  f persona.frames;
begin
  perform persona.require_mod(p_mod);
  if a.dna_locked_at is null then
    raise exception 'dna_not_locked';
  end if;
  select * into f from persona.frames where id = p_frame and persona_id = p_persona;
  if f.id is null or f.status = 'rejected' then
    raise exception 'not_found';
  end if;
  if (select kind from persona.jobs where id = f.job_id) <> 'frame' then
    raise exception 'anchor_not_publishable';
  end if;
  return jsonb_build_object('path', f.path, 'thumb_path', f.thumb_path);
end
$$;

create or replace function public.persona_frame_published(p_persona uuid, p_mod uuid, p_frame uuid, p_photo uuid)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
begin
  perform persona.require_mod(p_mod);
  update persona.frames set status = 'published', photo_id = p_photo, decided_by = p_mod, decided_at = now()
   where id = p_frame and persona_id = p_persona;
  return public.persona_studio(p_persona);
end
$$;

-- ── Silme ─────────────────────────────────────────────────────────────────
-- Personanın bütün referans ve üretilmiş karelerini ve işlerini siler, çapayı kaldırır, kilidi açar.
-- Silinecek dosya yollarını döner (persona-desk kovası). Uygulamada yayımlanmış kareye dokunmaz.
create or replace function public.persona_purge_images(p_persona uuid, p_mod uuid)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  v_paths jsonb;
begin
  perform persona.require_mod(p_mod);
  perform persona.require(p_persona, false);
  select coalesce(jsonb_agg(p), '[]'::jsonb) into v_paths from (
    select path as p from persona.refs where persona_id = p_persona
    union all select path from persona.frames where persona_id = p_persona
    union all select thumb_path from persona.frames where persona_id = p_persona) x;
  update persona.accounts set anchor_ref = null, dna_locked_at = null, dna_locked_by = null,
                              dna_updated_at = now(), dna_updated_by = p_mod
   where user_id = p_persona;
  delete from persona.jobs where persona_id = p_persona;   -- kareler cascade ile gider
  delete from persona.refs where persona_id = p_persona;
  return v_paths;
end
$$;

-- ── İşçi (Mac) ────────────────────────────────────────────────────────────
-- İşçi yalnızca edge function üzerinden, işçi anahtarıyla gelir; p_worker işçinin adıdır.
create or replace function public.persona_worker_beat(p_worker text, p_state text, p_detail text)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
begin
  insert into persona.workers (name, state, detail, last_seen)
  values (left(p_worker, 60), left(coalesce(p_state, 'idle'), 40), left(p_detail, 300), now())
  on conflict (name) do update set state = excluded.state, detail = excluded.detail, last_seen = now();
  -- Bu işçinin üstündeki işlerin nabzı.
  update persona.jobs set beat_at = now() where worker = p_worker and status = 'running';
  -- 20 dakikadır nabzı gelmeyen iş kuyruğa geri döner (işçi kapandı ya da çöktü).
  update persona.jobs set status = 'queued', worker = null, claimed_at = null
   where status = 'running' and coalesce(beat_at, claimed_at) < now() - interval '20 minutes';
  return jsonb_build_object('queued', (select count(*) from persona.jobs where status = 'queued'));
end
$$;

create or replace function public.persona_worker_claim(p_worker text)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  j persona.jobs;
begin
  select * into j from persona.jobs where status = 'queued' order by created_at limit 1 for update skip locked;
  if j.id is null then
    return null;
  end if;
  update persona.jobs set status = 'running', worker = p_worker, claimed_at = now(), beat_at = now(), error = null
   where id = j.id;
  return jsonb_build_object('id', j.id, 'persona_id', j.persona_id, 'kind', j.kind, 'prompt', j.prompt,
                            'negative', j.negative, 'count', j.count, 'refs', j.refs);
end
$$;

create or replace function public.persona_worker_frame(p_worker text, p_job uuid, p_frame uuid, p_path text, p_thumb text,
                                                       p_seed integer, p_model text)
returns void language plpgsql volatile security definer set search_path = '' as $$
declare
  j persona.jobs;
begin
  select * into j from persona.jobs where id = p_job;
  if j.id is null or j.worker is distinct from p_worker or j.status <> 'running' then
    raise exception 'job_not_running';
  end if;
  if (select count(*) from persona.frames where job_id = p_job) >= j.count then
    raise exception 'too_many_frames';
  end if;
  insert into persona.frames (id, job_id, persona_id, path, thumb_path, seed, model)
  values (p_frame, p_job, j.persona_id, p_path, p_thumb, p_seed, left(p_model, 120));
  update persona.jobs set beat_at = now() where id = p_job;
end
$$;

create or replace function public.persona_worker_finish(p_worker text, p_job uuid, p_ok boolean, p_error text)
returns void language plpgsql volatile security definer set search_path = '' as $$
begin
  update persona.jobs set status = case when p_ok then 'done' else 'failed' end, finished_at = now(),
                          error = case when p_ok then null else left(p_error, 500) end
   where id = p_job and worker = p_worker and status = 'running';
end
$$;

-- İşçinin yüklediği karenin hangi personaya ait olduğunu edge function'a söyler (dosya yolu için).
create or replace function public.persona_worker_job(p_worker text, p_job uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  j persona.jobs;
begin
  select * into j from persona.jobs where id = p_job;
  if j.id is null or j.worker is distinct from p_worker or j.status <> 'running' then
    raise exception 'job_not_running';
  end if;
  return jsonb_build_object('persona_id', j.persona_id, 'kind', j.kind, 'count', j.count);
end
$$;

revoke execute on function
  public.persona_studio(uuid), public.persona_lock_dna(uuid, uuid, boolean),
  public.persona_add_ref(uuid, uuid, uuid, text, text, text, date, text, boolean),
  public.persona_remove_ref(uuid, uuid, uuid), public.persona_set_anchor(uuid, uuid, uuid),
  public.persona_frame_to_ref(uuid, uuid, uuid, uuid, text, boolean),
  public.persona_queue_job(uuid, uuid, text, jsonb, text, text, integer), public.persona_cancel_job(uuid, uuid, uuid),
  public.persona_frame_decide(uuid, uuid, uuid, text), public.persona_frame_for_publish(uuid, uuid, uuid),
  public.persona_frame_published(uuid, uuid, uuid, uuid), public.persona_purge_images(uuid, uuid),
  public.persona_worker_beat(text, text, text), public.persona_worker_claim(text),
  public.persona_worker_frame(text, uuid, uuid, text, text, integer, text), public.persona_worker_finish(text, uuid, boolean, text),
  public.persona_worker_job(text, uuid)
from public, anon, authenticated;
grant execute on function
  public.persona_studio(uuid), public.persona_lock_dna(uuid, uuid, boolean),
  public.persona_add_ref(uuid, uuid, uuid, text, text, text, date, text, boolean),
  public.persona_remove_ref(uuid, uuid, uuid), public.persona_set_anchor(uuid, uuid, uuid),
  public.persona_frame_to_ref(uuid, uuid, uuid, uuid, text, boolean),
  public.persona_queue_job(uuid, uuid, text, jsonb, text, text, integer), public.persona_cancel_job(uuid, uuid, uuid),
  public.persona_frame_decide(uuid, uuid, uuid, text), public.persona_frame_for_publish(uuid, uuid, uuid),
  public.persona_frame_published(uuid, uuid, uuid, uuid), public.persona_purge_images(uuid, uuid),
  public.persona_worker_beat(text, text, text), public.persona_worker_claim(text),
  public.persona_worker_frame(text, uuid, uuid, text, text, integer, text), public.persona_worker_finish(text, uuid, boolean, text),
  public.persona_worker_job(text, uuid)
to service_role;
