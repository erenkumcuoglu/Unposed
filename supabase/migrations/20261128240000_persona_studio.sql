-- Persona stüdyosu (CMS → Unposed → Persona stüdyosu sekmesi; yalnızca admin ve super admin).
-- Karakter DNA'sı: personanın görsel kimliğinin yapılandırılmış, kilitlenebilir tarifi (JSON).
-- Kilitliyken değiştirilemez (sunucu reddeder: 'dna_locked'); kilidi açmak edge function'da super admin'e
-- ayrılmıştır. Varyant geçmişi: üretilen her günlük kare komutu girdileriyle saklanır, aynı sahnenin
-- tekrarı önlenir ve ileride otomatik öneri / onay kuyruğuna temel olur.

alter table persona.accounts
  add column dna jsonb not null default '{}'::jsonb
    check (jsonb_typeof(dna) = 'object' and octet_length(dna::text) <= 32768),
  add column dna_locked_at timestamptz,
  add column dna_locked_by uuid references persona.moderators (id),
  add column dna_updated_at timestamptz,
  add column dna_updated_by uuid references persona.moderators (id);

create table persona.variants (
  id          uuid primary key default gen_random_uuid(),
  persona_id  uuid not null references persona.accounts (user_id) on delete cascade,
  inputs      jsonb not null check (jsonb_typeof(inputs) = 'object' and octet_length(inputs::text) <= 8192),
  prompt      text not null check (char_length(prompt) between 1 and 12000),
  created_by  uuid not null references persona.moderators (id),
  created_at  timestamptz not null default now()
);
create index variants_persona on persona.variants (persona_id, created_at desc);
alter table persona.variants enable row level security;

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
    'variants', coalesce((
      select jsonb_agg(jsonb_build_object('id', v.id, 'inputs', v.inputs, 'prompt', v.prompt, 'created_at', v.created_at,
                                          'by', (select m.label from persona.moderators m where m.id = v.created_by))
                       order by v.created_at desc)
      from (select * from persona.variants where persona_id = p_persona order by created_at desc limit 30) v), '[]'::jsonb));
end
$$;

create or replace function public.persona_set_dna(p_persona uuid, p_mod uuid, p_dna jsonb)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  a persona.accounts := persona.require(p_persona, false);
begin
  perform persona.require_mod(p_mod);
  if a.dna_locked_at is not null then
    raise exception 'dna_locked';
  end if;
  if p_dna is null or jsonb_typeof(p_dna) <> 'object' then
    raise exception 'invalid_dna';
  end if;
  update persona.accounts set dna = p_dna, dna_updated_at = now(), dna_updated_by = p_mod where user_id = p_persona;
  return public.persona_studio(p_persona);
end
$$;

create or replace function public.persona_lock_dna(p_persona uuid, p_mod uuid, p_lock boolean)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  a persona.accounts := persona.require(p_persona, false);
begin
  perform persona.require_mod(p_mod);
  if p_lock and a.dna = '{}'::jsonb then
    raise exception 'dna_empty';
  end if;
  update persona.accounts
     set dna_locked_at = case when p_lock then now() end,
         dna_locked_by = case when p_lock then p_mod end,
         dna_updated_at = now(), dna_updated_by = p_mod
   where user_id = p_persona;
  return public.persona_studio(p_persona);
end
$$;

create or replace function public.persona_save_variant(p_persona uuid, p_mod uuid, p_inputs jsonb, p_prompt text)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  a persona.accounts := persona.require(p_persona, false);
begin
  perform persona.require_mod(p_mod);
  if a.dna_locked_at is null then
    raise exception 'dna_not_locked';
  end if;
  if p_inputs is null or jsonb_typeof(p_inputs) <> 'object' or coalesce(btrim(p_prompt), '') = '' then
    raise exception 'bad_request';
  end if;
  insert into persona.variants (persona_id, inputs, prompt, created_by) values (p_persona, p_inputs, p_prompt, p_mod);
  return public.persona_studio(p_persona);
end
$$;

revoke execute on function public.persona_studio(uuid), public.persona_set_dna(uuid, uuid, jsonb),
  public.persona_lock_dna(uuid, uuid, boolean), public.persona_save_variant(uuid, uuid, jsonb, text)
  from public, anon, authenticated;
grant execute on function public.persona_studio(uuid), public.persona_set_dna(uuid, uuid, jsonb),
  public.persona_lock_dna(uuid, uuid, boolean), public.persona_save_variant(uuid, uuid, jsonb, text)
  to service_role;
