// Persona masası: Omega AppStudio CMS'teki persona sayfasının Unposed'a açılan tek kapısı.
//
// Akış: panel isteği `x-cms-token` başlığında moderatörün CMS oturum anahtarıyla gönderir.
// 1) Bu fonksiyon anahtarı CMS'e doğrulatır: CMS `panel_persona_access('unposed')` rolü ve app yetkisini
//    kendi rol sisteminde denetler (super admin; Unposed atanmış admin ve moderatör). Yetkisizse 403.
// 2) Yetkiliyse Unposed veritabanında yalnızca `persona_*` fonksiyonlarını servis anahtarıyla çağırır.
//    Servis anahtarı yalnızca bu sunucuda durur; tarayıcıya girmez.
// Kare kuralı (uygulamanın kamerasıyla aynı): 1080×1440 ve 360×480 JPEG. Ölçü burada yeniden denetlenir,
// meta veri (EXIF, konum, yorum) dosyadan silinir. Panel kırpma ve küçültmeyi yapar; bu fonksiyon yalnızca
// tam ölçüyü kabul eder.
//
// Ortam değişkenleri: CMS_URL, CMS_ANON_KEY (CMS'in herkese açık anahtarı), PANEL_ORIGINS (virgüllü),
// UNPOSED_PUBLIC_URL (imzalı adreslerin tarayıcıdan açılacak kökü; yerelde gerekli),
// PERSONA_WORKER_KEY (Mac'teki üretim işçisinin anahtarı; yoksa işçi kapısı kapalıdır).
// CMS_KPI_TOKEN (CMS kırılım listesi için özet anahtarı; yoksa segments 503 döner).
// SUPABASE_URL ve SUPABASE_SERVICE_ROLE_KEY Supabase tarafından sağlanır.
//
// İkinci kapı: üretim işçisi (Eren'in Mac'i, karar günlüğü 2026-12-01). `x-worker-key` başlığıyla gelir,
// CMS'e sorulmaz; yalnızca `worker_*` işlemlerini yapabilir: nabız, kuyruktan iş alma, kare yükleme, bitirme.
// İşçi veritabanına doğrudan bağlanmaz ve servis anahtarını hiç görmez.

import { createClient } from 'npm:@supabase/supabase-js@2.49.4'

const SUPABASE_URL = Deno.env.get('SUPABASE_URL')!
const SERVICE_KEY = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!
const PUBLIC_URL = (Deno.env.get('UNPOSED_PUBLIC_URL') ?? SUPABASE_URL).replace(/\/$/, '')
const CMS_URL = (Deno.env.get('CMS_URL') ?? '').replace(/\/$/, '')
const CMS_ANON_KEY = Deno.env.get('CMS_ANON_KEY') ?? ''
const ORIGINS = (Deno.env.get('PANEL_ORIGINS') ?? 'http://localhost:5273,http://127.0.0.1:5273').split(',').map((s) => s.trim())
const WORKER_KEY = Deno.env.get('PERSONA_WORKER_KEY') ?? ''

const db = createClient(SUPABASE_URL, SERVICE_KEY, { auth: { persistSession: false, autoRefreshToken: false } })

const FULL = { w: 1080, h: 1440 }
const THUMB = { w: 360, h: 480 }
const MAX_PHOTO = 2 * 1024 * 1024
const MAX_REF = 4 * 1024 * 1024
const SIGN_SECONDS = 3600

type Mod = { user_id: string; label: string; role: string; email?: string }
class HttpError extends Error {
  constructor(public status: number, public code: string) {
    super(code)
  }
}

function cors(origin: string | null): Record<string, string> {
  const allow = origin && ORIGINS.includes(origin) ? origin : ORIGINS[0]
  return {
    'Access-Control-Allow-Origin': allow,
    'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type, x-cms-token',
    'Access-Control-Allow-Methods': 'POST, OPTIONS',
    Vary: 'Origin',
  }
}

// ── Kimlik: CMS'e sor ────────────────────────────────────────────────────
const accessCache = new Map<string, { mod: Mod; until: number }>()
async function moderator(token: string | null): Promise<Mod> {
  if (!token) throw new HttpError(401, 'not_authenticated')
  if (!CMS_URL || !CMS_ANON_KEY) throw new HttpError(500, 'cms_not_configured')
  const hit = accessCache.get(token)
  if (hit && hit.until > Date.now()) return hit.mod
  const res = await fetch(`${CMS_URL}/rest/v1/rpc/panel_persona_access`, {
    method: 'POST',
    headers: { apikey: CMS_ANON_KEY, Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ p_app: 'unposed' }),
  })
  if (res.status === 401) throw new HttpError(401, 'not_authenticated')
  if (!res.ok) throw new HttpError(403, 'forbidden')
  const mod = (await res.json()) as Mod
  if (!mod?.user_id) throw new HttpError(403, 'forbidden')
  accessCache.set(token, { mod, until: Date.now() + 30_000 })
  if (accessCache.size > 500) accessCache.clear()
  const { error } = await db.rpc('persona_touch', { p_mod: mod.user_id, p_label: mod.label, p_role: mod.role })
  if (error) throw new HttpError(500, 'touch_failed')
  return mod
}

async function rpc<T = unknown>(fn: string, args: Record<string, unknown> = {}): Promise<T> {
  const { data, error } = await db.rpc(fn, args)
  if (error) {
    // Sunucu kuralları kısa İngilizce kodlarla döner (ör. 'underage'); Türkçe metin panelde.
    const code = /^[a-z_]+$/.test(error.message) ? error.message : 'server_error'
    if (code === 'server_error') console.error(fn, error)
    throw new HttpError(400, code)
  }
  return data as T
}

// ── JPEG: ölçü ve meta veri ──────────────────────────────────────────────
function b64(data: unknown): Uint8Array {
  if (typeof data !== 'string' || !data) throw new HttpError(400, 'invalid_image')
  const s = data.replace(/^data:image\/[a-z]+;base64,/, '')
  try {
    const bin = atob(s)
    const out = new Uint8Array(bin.length)
    for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i)
    return out
  } catch {
    throw new HttpError(400, 'invalid_image')
  }
}

// APP1-APP15 ve yorum bölümlerini atar (EXIF, konum, XMP, ICC dahil); ölçüyü SOF'tan okur.
function cleanJpeg(buf: Uint8Array): { bytes: Uint8Array; width: number; height: number } {
  if (buf.length < 4 || buf[0] !== 0xff || buf[1] !== 0xd8) throw new HttpError(400, 'not_jpeg')
  const parts: Uint8Array[] = [buf.subarray(0, 2)]
  let i = 2, width = 0, height = 0
  while (i < buf.length) {
    if (buf[i] !== 0xff) throw new HttpError(400, 'invalid_image')
    const marker = buf[i + 1]
    if (marker === 0xd9) { parts.push(buf.subarray(i, i + 2)); break }
    if (marker === 0xda) { parts.push(buf.subarray(i)); break } // tarama verisi: sona kadar olduğu gibi
    const len = (buf[i + 2] << 8) | buf[i + 3]
    const seg = buf.subarray(i, i + 2 + len)
    const isSof = marker >= 0xc0 && marker <= 0xcf && ![0xc4, 0xc8, 0xcc].includes(marker)
    if (isSof) { height = (buf[i + 5] << 8) | buf[i + 6]; width = (buf[i + 7] << 8) | buf[i + 8] }
    const isMeta = (marker >= 0xe1 && marker <= 0xef) || marker === 0xfe
    if (!isMeta) parts.push(seg)
    i += 2 + len
  }
  if (!width || !height) throw new HttpError(400, 'invalid_image')
  const total = parts.reduce((a, p) => a + p.length, 0)
  const bytes = new Uint8Array(total)
  let o = 0
  for (const p of parts) { bytes.set(p, o); o += p.length }
  return { bytes, width, height }
}

function exactJpeg(data: unknown, size: { w: number; h: number }, max: number) {
  const j = cleanJpeg(b64(data))
  if (j.width !== size.w || j.height !== size.h) throw new HttpError(400, `wrong_size_${size.w}x${size.h}`)
  if (j.bytes.length > max) throw new HttpError(400, 'too_large')
  return j.bytes
}

async function upload(bucket: string, path: string, bytes: Uint8Array, type = 'image/jpeg') {
  const { error } = await db.storage.from(bucket).upload(path, bytes, { contentType: type, upsert: false })
  if (error) { console.error('upload', path, error); throw new HttpError(500, 'upload_failed') }
}

async function sign(bucket: string, paths: (string | null | undefined)[]): Promise<Record<string, string>> {
  const list = [...new Set(paths.filter((p): p is string => !!p))]
  if (!list.length) return {}
  const { data, error } = await db.storage.from(bucket).createSignedUrls(list, SIGN_SECONDS)
  if (error || !data) return {}
  const out: Record<string, string> = {}
  for (const d of data) if (d.signedUrl && d.path) out[d.path] = d.signedUrl.replace(SUPABASE_URL.replace(/\/$/, ''), PUBLIC_URL)
  return out
}

const uuid = (v: unknown) => {
  if (typeof v !== 'string' || !/^[0-9a-f-]{36}$/i.test(v)) throw new HttpError(400, 'invalid_id')
  return v.toLowerCase()
}

// ── Okuma yardımcıları (imzalı adreslerle) ───────────────────────────────
type Persona = { id: string; photo: null | { path: string; thumb_path: string; [k: string]: unknown }; [k: string]: unknown }
async function personas() {
  const list = await rpc<Persona[]>('persona_list')
  const urls = await sign('photos', list.flatMap((p) => [p.photo?.thumb_path, p.photo?.path]))
  return list.map((p) => ({ ...p, photo: p.photo ? { ...p.photo, thumb_url: urls[p.photo.thumb_path], url: urls[p.photo.path] } : null }))
}

type Conv = { other_thumb: string | null; [k: string]: unknown }
async function inbox(personaId?: string) {
  const list = await rpc<Conv[]>('persona_inbox', { p_persona: personaId ?? null })
  const urls = await sign('photos', list.map((c) => c.other_thumb))
  return list.map((c) => ({ ...c, other_thumb_url: c.other_thumb ? urls[c.other_thumb] : null }))
}

type Thread = {
  other: { photo: null | { path: string; thumb_path: string } }
  messages: { media_path: string | null }[]
  [k: string]: unknown
}
async function thread(id: string, markRead: boolean) {
  const t = await rpc<Thread>('persona_thread', { p_conversation: id, p_mark_read: markRead })
  const ph = t.other?.photo
  const urls = await sign('photos', [ph?.path, ph?.thumb_path, ...t.messages.map((m) => m.media_path)])
  return {
    ...t,
    other: { ...t.other, photo: ph ? { ...ph, url: urls[ph.path], thumb_url: urls[ph.thumb_path] } : null },
    messages: t.messages.map((m) => ({ ...m, media_url: m.media_path ? urls[m.media_path] : null })),
  }
}

async function listFolder(prefix: string, limit = 24) {
  const { data } = await db.storage.from('persona-desk').list(prefix, { limit, sortBy: { column: 'created_at', order: 'desc' } })
  const files = (data ?? []).filter((f) => f.id)
  const urls = await sign('persona-desk', files.map((f) => `${prefix}/${f.name}`))
  return files.map((f) => ({ name: f.name, created_at: f.created_at, url: urls[`${prefix}/${f.name}`] }))
}

function toB64(bytes: Uint8Array): string {
  let s = ''
  for (let i = 0; i < bytes.length; i += 0x8000) s += String.fromCharCode(...bytes.subarray(i, i + 0x8000))
  return btoa(s)
}

// Kareyi uygulamanın kovasına koyar ve personanın aktif karesi yapar (elle yükleme ve onaylı üretim aynı yol).
async function publishPhoto(persona: string, m: string, full: Uint8Array, thumb: Uint8Array) {
  const id = crypto.randomUUID()
  const paths = [`${persona}/${id}.jpg`, `${persona}/${id}_t.jpg`]
  await upload('photos', paths[0], full)
  await upload('photos', paths[1], thumb)
  try {
    await rpc('persona_create_photo', { p_persona: persona, p_mod: m, p_photo_id: id })
  } catch (e) {
    await db.storage.from('photos').remove(paths)
    throw e
  }
  // Tutarlılık için kare geçmişi: yalnızca panelde görünür; uygulamanın kovasından bağımsız.
  await db.storage.from('persona-desk').upload(`${persona}/history/${id}_t.jpg`, thumb, { contentType: 'image/jpeg' })
  return { id }
}

// Stüdyo görünümüne imzalı adresler eklenir (çapa, referanslar, üretilen kareler).
type StudioRaw = {
  anchor: null | { id: string; path: string }
  refs: { id: string; path: string }[]
  frames: { id: string; path: string; thumb_path: string }[]
  [k: string]: unknown
}
async function studio(s: StudioRaw) {
  const urls = await sign('persona-desk', [s.anchor?.path, ...s.refs.map((r) => r.path), ...s.frames.flatMap((f) => [f.path, f.thumb_path])])
  return {
    ...s,
    anchor: s.anchor ? { ...s.anchor, url: urls[s.anchor.path] } : null,
    refs: s.refs.map((r) => ({ ...r, url: urls[r.path] })),
    frames: s.frames.map((f) => ({ ...f, url: urls[f.path], thumb_url: urls[f.thumb_path] })),
  }
}

// ── İşçi kapısı (Mac'teki üretim işçisi) ─────────────────────────────────
function sameSecret(a: string, b: string) {
  const x = new TextEncoder().encode(a), y = new TextEncoder().encode(b)
  let diff = x.length ^ y.length
  for (let i = 0; i < Math.max(x.length, y.length); i++) diff |= (x[i] ?? 0) ^ (y[i] ?? 0)
  return diff === 0
}

async function handleWorker(key: string, b: Body): Promise<unknown> {
  if (!WORKER_KEY) throw new HttpError(503, 'worker_not_configured')
  if (!sameSecret(key, WORKER_KEY)) throw new HttpError(401, 'not_authenticated')
  const worker = (str(b.worker) ?? 'mac').replace(/[^\w .-]/g, '').slice(0, 60) || 'mac'
  switch (b.action) {
    case 'worker_beat':
      return rpc('persona_worker_beat', { p_worker: worker, p_state: str(b.state) ?? 'idle', p_detail: str(b.detail) })
    case 'worker_claim': {
      const job = await rpc<null | { refs: string[]; [k: string]: unknown }>('persona_worker_claim', { p_worker: worker })
      if (!job) return null
      const urls = await sign('persona-desk', job.refs)
      return { ...job, ref_urls: job.refs.map((p) => urls[p]).filter(Boolean) }
    }
    case 'worker_frame': {
      const job = uuid(b.job_id)
      const j = await rpc<{ persona_id: string }>('persona_worker_job', { p_worker: worker, p_job: job })
      const full = exactJpeg(b.full, FULL, MAX_PHOTO)
      const thumb = exactJpeg(b.thumb, THUMB, MAX_PHOTO)
      const id = crypto.randomUUID()
      const paths = [`${j.persona_id}/gen/${id}.jpg`, `${j.persona_id}/gen/${id}_t.jpg`]
      await upload('persona-desk', paths[0], full)
      await upload('persona-desk', paths[1], thumb)
      try {
        await rpc('persona_worker_frame', {
          p_worker: worker, p_job: job, p_frame: id, p_path: paths[0], p_thumb: paths[1],
          p_seed: Number.isInteger(b.seed) ? b.seed : null, p_model: str(b.model),
        })
      } catch (e) {
        await db.storage.from('persona-desk').remove(paths)
        throw e
      }
      return { id }
    }
    case 'worker_finish':
      return rpc('persona_worker_finish', { p_worker: worker, p_job: uuid(b.job_id), p_ok: b.ok === true, p_error: str(b.error) })
    default:
      throw new HttpError(400, 'unknown_action')
  }
}

// ── İşlemler ─────────────────────────────────────────────────────────────
function requireAdmin(mod: Mod) {
  if (!['super_admin', 'admin'].includes(mod.role)) throw new HttpError(403, 'forbidden')
}

type Body = Record<string, unknown>
const str = (v: unknown) => (typeof v === 'string' ? v : null)

async function handle(mod: Mod, b: Body): Promise<unknown> {
  const m = mod.user_id
  switch (b.action) {
    case 'bootstrap': {
      const { data: cities, error: citiesErr } = await db.rpc('persona_cities')
      if (citiesErr) throw citiesErr
      return { me: { ...mod, can_report: ['super_admin', 'admin'].includes(mod.role) }, cities: cities ?? [], personas: await personas() }
    }
    case 'list':
      return personas()
    case 'inbox':
      return inbox(b.persona_id ? uuid(b.persona_id) : undefined)
    case 'thread':
      return thread(uuid(b.conversation_id), b.mark_read !== false)

    case 'create': {
      // Persona yaratımı Persona stüdyosunda (karar günlüğü 2026-11-28): yalnızca admin ve super admin.
      requireAdmin(mod)
      const email = `${crypto.randomUUID()}@persona.unposed.invalid`
      const { data, error } = await db.auth.admin.createUser({ email, email_confirm: true, app_metadata: { provider: 'persona' } })
      if (error || !data.user) throw new HttpError(500, 'create_failed')
      try {
        await rpc('persona_create', {
          p_user: data.user.id, p_mod: m, p_name: str(b.name), p_birth_year: Number(b.birth_year),
          p_gender: str(b.gender), p_city: Number(b.city_id), p_area: str(b.area), p_blueprint: b.blueprint ?? {},
        })
      } catch (e) {
        await db.auth.admin.deleteUser(data.user.id)
        throw e
      }
      return { id: data.user.id }
    }
    case 'update_profile':
      return rpc('persona_update_profile', { p_persona: uuid(b.persona_id), p_mod: m, p_name: str(b.name), p_birth_year: Number(b.birth_year), p_gender: str(b.gender) })
    case 'set_city':
      return rpc('persona_set_city', { p_persona: uuid(b.persona_id), p_mod: m, p_city: Number(b.city_id), p_area: str(b.area) })
    case 'set_blueprint':
      return rpc('persona_set_blueprint', { p_persona: uuid(b.persona_id), p_mod: m, p_blueprint: b.blueprint })
    case 'set_active':
      return rpc('persona_set_active', { p_persona: uuid(b.persona_id), p_mod: m, p_active: b.active === true })
    case 'set_note':
      return rpc('persona_set_note', { p_conversation: uuid(b.conversation_id), p_mod: m, p_note: str(b.note) })
    case 'like':
      return rpc('persona_like', { p_persona: uuid(b.persona_id), p_mod: m, p_photo_id: uuid(b.photo_id) })
    case 'block':
      return rpc('persona_block', { p_persona: uuid(b.persona_id), p_mod: m, p_user: uuid(b.user_id) })

    case 'likers': {
      const list = await rpc<{ photo: null | { path: string; thumb_path: string } }[]>('persona_likers', { p_persona: uuid(b.persona_id) })
      const urls = await sign('photos', list.flatMap((l) => [l.photo?.thumb_path, l.photo?.path]))
      return list.map((l) => ({ ...l, photo: l.photo ? { ...l.photo, thumb_url: urls[l.photo.thumb_path], url: urls[l.photo.path] } : null }))
    }

    case 'send': {
      const persona = uuid(b.persona_id), other = uuid(b.other_id)
      const id = crypto.randomUUID()
      let media = false
      if (b.image) {
        const bytes = exactJpeg(b.image, FULL, MAX_PHOTO)
        await upload('photos', `${persona}/m_${id}.jpg`, bytes)
        media = true
      }
      try {
        return await rpc('persona_send', { p_persona: persona, p_mod: m, p_other: other, p_message_id: id, p_body: str(b.body), p_with_media: media })
      } catch (e) {
        if (media) await db.storage.from('photos').remove([`${persona}/m_${id}.jpg`])
        throw e
      }
    }

    case 'upload_photo': {
      const persona = uuid(b.persona_id)
      return publishPhoto(persona, m, exactJpeg(b.full, FULL, MAX_PHOTO), exactJpeg(b.thumb, THUMB, MAX_PHOTO))
    }
    case 'history':
      return listFolder(`${uuid(b.persona_id)}/history`, 12)

    // ── Referans kareler: kaynağı ve (gerçek kişiyse) yazılı onayı kayıtlı (karar günlüğü 2026-12-01).
    case 'add_ref': {
      requireAdmin(mod)
      const persona = uuid(b.persona_id)
      const raw = b64(b.image)
      const isPng = raw[0] === 0x89 && raw[1] === 0x50
      const bytes = isPng ? raw : cleanJpeg(raw).bytes
      if (bytes.length > MAX_REF) throw new HttpError(400, 'too_large')
      const source = b.source === 'upload_person' ? 'upload_person' : b.source === 'upload_ai' ? 'upload_ai' : null
      if (!source || b.confirmed !== true) throw new HttpError(400, 'consent_required')
      const consentOn = str(b.consent_on)
      if (consentOn && !/^\d{4}-\d{2}-\d{2}$/.test(consentOn)) throw new HttpError(400, 'consent_required')
      const id = crypto.randomUUID()
      const path = `${persona}/ref/${id}.${isPng ? 'png' : 'jpg'}`
      await upload('persona-desk', path, bytes, isPng ? 'image/png' : 'image/jpeg')
      try {
        return await studio(await rpc('persona_add_ref', {
          p_persona: persona, p_mod: m, p_id: id, p_path: path, p_source: source,
          p_consent_person: str(b.consent_person), p_consent_on: consentOn, p_consent_note: str(b.consent_note), p_confirmed: true,
        }))
      } catch (e) {
        await db.storage.from('persona-desk').remove([path])
        throw e
      }
    }
    case 'remove_ref': {
      requireAdmin(mod)
      const persona = uuid(b.persona_id)
      const path = await rpc<string>('persona_remove_ref', { p_persona: persona, p_mod: m, p_ref: uuid(b.ref_id) })
      await db.storage.from('persona-desk').remove([path])
      return studio(await rpc('persona_studio', { p_persona: persona }))
    }
    case 'set_anchor':
      requireAdmin(mod)
      return studio(await rpc('persona_set_anchor', { p_persona: uuid(b.persona_id), p_mod: m, p_ref: uuid(b.ref_id) }))

    // ── Üretim kuyruğu ve üretilen kareler
    case 'queue_job': {
      requireAdmin(mod)
      const kind = b.kind === 'anchor' ? 'anchor' : b.kind === 'frame' ? 'frame' : null
      if (!kind) throw new HttpError(400, 'bad_request')
      const count = Math.min(Math.max(Number(b.count) || (kind === 'anchor' ? 4 : 2), 1), 4)
      return studio(await rpc('persona_queue_job', {
        p_persona: uuid(b.persona_id), p_mod: m, p_kind: kind, p_inputs: kind === 'frame' ? b.inputs : null,
        p_prompt: str(b.prompt), p_negative: str(b.negative) ?? '', p_count: count,
      }))
    }
    case 'cancel_job':
      requireAdmin(mod)
      return studio(await rpc('persona_cancel_job', { p_persona: uuid(b.persona_id), p_mod: m, p_job: uuid(b.job_id) }))
    case 'frame_decide': {
      requireAdmin(mod)
      const status = ['approved', 'rejected', 'pending'].includes(b.status as string) ? b.status : null
      if (!status) throw new HttpError(400, 'bad_request')
      return studio(await rpc('persona_frame_decide', { p_persona: uuid(b.persona_id), p_mod: m, p_frame: uuid(b.frame_id), p_status: status }))
    }
    case 'frame_to_ref': {
      // Üretilmiş kare referansa (istenirse çapaya) çevrilir: dosya kopyalanır, kaynak "generated" yazılır.
      requireAdmin(mod)
      const persona = uuid(b.persona_id), frame = uuid(b.frame_id)
      const s = await rpc<{ frames: { id: string; path: string }[] }>('persona_studio', { p_persona: persona })
      const f = s.frames.find((x) => x.id === frame)
      if (!f) throw new HttpError(400, 'not_found')
      const id = crypto.randomUUID()
      const path = `${persona}/ref/${id}.jpg`
      const { error } = await db.storage.from('persona-desk').copy(f.path, path)
      if (error) throw new HttpError(500, 'upload_failed')
      try {
        return await studio(await rpc('persona_frame_to_ref', { p_persona: persona, p_mod: m, p_frame: frame, p_ref: id, p_path: path, p_anchor: b.anchor === true }))
      } catch (e) {
        await db.storage.from('persona-desk').remove([path])
        throw e
      }
    }
    case 'frame_publish': {
      // Onaylanan kare personanın uygulamadaki aktif karesi olur (Profil ve kare'den yüklemeyle aynı yol).
      requireAdmin(mod)
      const persona = uuid(b.persona_id), frame = uuid(b.frame_id)
      const p = await rpc<{ path: string; thumb_path: string }>('persona_frame_for_publish', { p_persona: persona, p_mod: m, p_frame: frame })
      const [full, thumb] = await Promise.all([p.path, p.thumb_path].map(async (path) => {
        const { data, error } = await db.storage.from('persona-desk').download(path)
        if (error || !data) throw new HttpError(500, 'upload_failed')
        return new Uint8Array(await data.arrayBuffer())
      }))
      const { id } = await publishPhoto(persona, m, exactJpeg(toB64(full), FULL, MAX_PHOTO), exactJpeg(toB64(thumb), THUMB, MAX_PHOTO))
      return studio(await rpc('persona_frame_published', { p_persona: persona, p_mod: m, p_frame: frame, p_photo: id }))
    }
    case 'purge_images': {
      // Personanın bütün referans ve üretilmiş kareleri: kayıtlar, dosyalar ve işler. Yalnızca super admin.
      if (mod.role !== 'super_admin') throw new HttpError(403, 'forbidden')
      const persona = uuid(b.persona_id)
      const paths = await rpc<string[]>('persona_purge_images', { p_persona: persona, p_mod: m })
      const { data: legacy } = await db.storage.from('persona-desk').list(`${persona}/ref`, { limit: 100 })
      const all = [...paths, ...(legacy ?? []).filter((f) => f.id).map((f) => `${persona}/ref/${f.name}`)]
      for (let i = 0; i < all.length; i += 100) await db.storage.from('persona-desk').remove(all.slice(i, i + 100))
      return studio(await rpc('persona_studio', { p_persona: persona }))
    }

    case 'report':
      requireAdmin(mod)
      return rpc('persona_report', { p_days: Number(b.days) === 30 ? 30 : 7 })

    // ── Persona stüdyosu: okumak herkese (Personalar'da okunur özet), yazmak admin'e; kilidi açmak super admin'e.
    case 'studio_get':
      return studio(await rpc('persona_studio', { p_persona: uuid(b.persona_id) }))
    case 'set_dna':
      requireAdmin(mod)
      return studio(await rpc('persona_set_dna', { p_persona: uuid(b.persona_id), p_mod: m, p_dna: b.dna }))
    case 'lock_dna': {
      const lock = b.lock === true
      if (lock) requireAdmin(mod)
      else if (mod.role !== 'super_admin') throw new HttpError(403, 'forbidden')
      return studio(await rpc('persona_lock_dna', { p_persona: uuid(b.persona_id), p_mod: m, p_lock: lock }))
    }
    case 'save_variant':
      requireAdmin(mod)
      return studio(await rpc('persona_save_variant', { p_persona: uuid(b.persona_id), p_mod: m, p_inputs: b.inputs, p_prompt: str(b.prompt) }))

    // ── Moderasyon (CMS Moderasyon sekmesi; Eren 2026-12-02). Moderatör ve üstü (izleyici moderator()'da 403);
    // her işlem moderatörün kimliği (m) ve adıyla (mod.label) kaydedilir. İşlem türü gövdede action_kind.
    case 'mod_reports': {
      const status = ['open', 'actioned', 'dismissed'].includes(b.status as string) ? b.status : 'open'
      const list = await rpc<{ evidence: { media_paths: string[] }[] }[]>('mod_reports', {
        p_status: status, p_limit: Math.min(Math.max(Number(b.limit) || 50, 1), 200),
        p_before: typeof b.before === 'string' ? b.before : null,
      })
      const urls = await sign('photos', list.flatMap((r) => r.evidence.flatMap((e) => e.media_paths)))
      return list.map((r) => ({
        ...r,
        evidence: r.evidence.map((e) => ({ ...e, media_urls: e.media_paths.map((p) => urls[p] ?? null) })),
      }))
    }
    case 'mod_user_history':
      return rpc('mod_user_history', { p_user: uuid(b.user_id) })
    case 'mod_flagged':
      return rpc('mod_flagged')
    case 'mod_act': {
      const kinds = ['dismiss', 'remove_content', 'warn', 'suspend', 'ban', 'reinstate']
      const action = kinds.includes(b.action_kind as string) ? b.action_kind : null
      if (!action) throw new HttpError(400, 'invalid_action')
      return rpc('mod_act', {
        p_action: action, p_report: b.report_id ? uuid(b.report_id) : null, p_user: b.user_id ? uuid(b.user_id) : null,
        p_note: str(b.note), p_mod: m, p_mod_label: mod.label, p_reset_credits: b.reset_credits === true,
      })
    }
    case 'mod_appeals': {
      const status = ['open', 'accepted', 'rejected'].includes(b.status as string) ? b.status : 'open'
      return rpc('mod_appeals', { p_status: status, p_limit: 100 })
    }
    case 'mod_decide_appeal':
      if (!Number.isInteger(b.appeal_id)) throw new HttpError(400, 'bad_request')
      return rpc('mod_decide_appeal', { p_appeal: b.appeal_id, p_accept: b.accept === true, p_response: str(b.response), p_mod: m })
    case 'mod_stats':
      return rpc('mod_stats', { p_days: Math.min(Math.max(Number(b.days) || 30, 1), 400) })
    case 'mod_web_requests': {
      const status = ['open', 'in_progress', 'done', 'rejected'].includes(b.status as string) ? b.status : 'open'
      const kind = ['kvkk', 'delete_account', 'appeal'].includes(b.kind as string) ? b.kind : null
      return rpc('mod_web_requests', { p_status: status, p_kind: kind, p_limit: 200 })
    }
    case 'mod_handle_web_request': {
      if (!Number.isInteger(b.request_id)) throw new HttpError(400, 'bad_request')
      const status = ['open', 'in_progress', 'done', 'rejected'].includes(b.status as string) ? b.status : null
      if (!status) throw new HttpError(400, 'invalid_status')
      return rpc('mod_handle_web_request', { p_id: b.request_id, p_status: status, p_note: str(b.note), p_mod: m })
    }
    // CMS Kullanıcılar raporu (karar günlüğü 2026-11-28): izleyici zaten panel_persona_access'te reddedilir.
    case 'users': {
      const pick = <T extends string>(v: unknown, ok: readonly T[]) => (ok.includes(v as T) ? (v as T) : null)
      return rpc('persona_users', {
        p_search: str(b.search),
        p_gender: pick(b.gender, ['k', 'e', 'x'] as const),
        p_city: Number.isInteger(b.city_id) ? b.city_id : null,
        p_paying: typeof b.paying === 'boolean' ? b.paying : null,
        p_status: pick(b.status, ['active', 'suspended', 'banned'] as const),
        p_sort: pick(b.sort, ['name', 'age', 'gender', 'city', 'joined', 'last_seen', 'purchased', 'balance'] as const) ?? 'joined',
        p_desc: b.desc !== false,
        p_limit: Math.min(Math.max(Number(b.limit) || 50, 1), 500),
        p_offset: Math.max(Number(b.offset) || 0, 0),
        p_age_group: pick(b.age_group, ['18-24', '25-34', '35-44', '45+'] as const),
      })
    }
    // Kırılım (CMS, Eren 2026-12-04): CMS'ten hesap listesi özet anahtarıyla gelir, birleştirme burada, panele yalnız sayılar.
    // İzleyici moderator()'da 403 alır.
    case 'segments': {
      const kind = b.kind === 'active' ? 'active' : 'funnel'
      const by = ['gender', 'age', 'city'].includes(b.by as string) ? b.by : null
      if (!by) throw new HttpError(400, 'bad_request')
      const token = Deno.env.get('CMS_KPI_TOKEN') ?? ''
      if (!token) throw new HttpError(503, 'segments_not_configured')
      const res = await fetch(`${CMS_URL}/rest/v1/rpc/segment_members_with_token`, {
        method: 'POST',
        headers: { apikey: CMS_ANON_KEY, Authorization: `Bearer ${CMS_ANON_KEY}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({
          p_token: token, p_app: 'unposed', p_env: b.env === 'dev' ? 'dev' : 'prod',
          p_days: Math.min(Math.max(Number(b.days) || 30, 1), 400), p_kind: kind, p_funnel: str(b.funnel),
        }),
      })
      if (!res.ok) {
        console.error('segment_members_with_token', res.status, await res.text())
        throw new HttpError(502, 'cms_unreachable')
      }
      const src = (await res.json()) as { steps?: { ord: number; name: string; label: string | null }[]; members: unknown[]; unknown: number | number[] }
      const out = await rpc<Record<string, unknown>>('segment_breakdown', {
        p_members: src.members, p_by: by, p_kind: kind, p_nsteps: kind === 'funnel' ? (src.steps?.length ?? 1) : 1,
      })
      return { ...out, kind, steps: src.steps ?? null, unknown_installs: src.unknown }
    }

    default:
      throw new HttpError(400, 'unknown_action')
  }
}

Deno.serve(async (req) => {
  const headers = cors(req.headers.get('origin'))
  if (req.method === 'OPTIONS') return new Response('ok', { headers })
  const json = (status: number, body: unknown) =>
    new Response(JSON.stringify(body), { status, headers: { ...headers, 'Content-Type': 'application/json' } })
  if (req.method !== 'POST') return json(405, { error: 'method_not_allowed' })
  try {
    const workerKey = req.headers.get('x-worker-key')
    if (workerKey !== null) {
      const body = (await req.json().catch(() => null)) as Body | null
      if (!body || typeof body.action !== 'string' || !body.action.startsWith('worker_')) throw new HttpError(400, 'invalid_request')
      return json(200, { data: (await handleWorker(workerKey, body)) ?? null })
    }
    const mod = await moderator(req.headers.get('x-cms-token'))
    const body = (await req.json().catch(() => null)) as Body | null
    if (!body || typeof body.action !== 'string' || body.action.startsWith('worker_')) throw new HttpError(400, 'invalid_request')
    return json(200, { data: (await handle(mod, body)) ?? null })
  } catch (e) {
    if (e instanceof HttpError) return json(e.status, { error: e.code })
    console.error(e)
    return json(500, { error: 'server_error' })
  }
})
