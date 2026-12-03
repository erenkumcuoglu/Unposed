// Bildirim gönderimi (Eren onayı k18; tasarım: bildirim-tasarim.md). pg_cron her dakika çağırır
// (private.invoke_function('push-send'), iç belirteçle; kurulum gerekmez). Servis anahtarı ya da cron belirteci.
//
// Kuyruğu veritabanı doldurur (push_outbox: mesaj, beğeni, eşleşme; sıklık sınırları orada). Burası yalnız gönderir:
//   iOS → doğrudan APNs (token tabanlı, ES256 JWT). Android → FCM HTTP v1 (servis hesabı → OAuth erişim belirteci).
// Metinde isim, mesaj içeriği ve fotoğraf yok. Geçersiz belirteç (APNs 410/BadDeviceToken, FCM UNREGISTERED) silinir.
//
// Gizli değerler (Eren girer): APNS_KEY_ID, APNS_TEAM_ID, APNS_PRIVATE_KEY (.p8 içeriği), APNS_TOPIC (paket kimliği),
// FCM_SERVICE_ACCOUNT (Firebase servis hesabı JSON'u). Bir platformun değerleri yoksa o platforma gönderilmez,
// kayıt kuyrukta kalır (7 gün sonra düşer).

import { createClient } from 'npm:@supabase/supabase-js@2.49.4'

const SERVICE_KEY = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!

// Yetki: servis anahtarı ya da pg_cron'un iç belirteci (x-cron-token; Vault'ta, verify_cron_token ile doğrulanır).
async function authorized(req: Request, db: ReturnType<typeof createClient>): Promise<boolean> {
  if (req.headers.get('authorization') === `Bearer ${SERVICE_KEY}`) return true
  const t = req.headers.get('x-cron-token')
  if (!t) return false
  const { data } = await db.rpc('verify_cron_token', { p_token: t })
  return data === true
}
const APNS_KEY_ID = Deno.env.get('APNS_KEY_ID') ?? ''
const APNS_TEAM_ID = Deno.env.get('APNS_TEAM_ID') ?? ''
const APNS_PRIVATE_KEY = Deno.env.get('APNS_PRIVATE_KEY') ?? ''
const APNS_TOPIC = Deno.env.get('APNS_TOPIC') ?? 'social.revolutions.unposed'
const FCM_SA = Deno.env.get('FCM_SERVICE_ACCOUNT') ?? ''

type Device = { token: string; platform: 'ios' | 'android'; env: 'sandbox' | 'production' }
type Item = { id: number; kind: 'message' | 'like' | 'match'; ref: string | null; count: number; devices: Device[] }

const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } })

// Kilit ekranında görünen metin: kim olduğu ve içerik yok.
function text(i: Item): string {
  if (i.kind === 'message') return 'Yeni mesajın var.'
  if (i.kind === 'match') return 'Eşleştiniz. Sohbet 24 saat açık.'
  return i.count > 1 ? `Karen ${i.count} kez beğenildi.` : 'Karen beğenildi.'
}

const b64url = (bytes: Uint8Array) => btoa(String.fromCharCode(...bytes)).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '')
const enc = (o: unknown) => b64url(new TextEncoder().encode(JSON.stringify(o)))
const der = (pem: string) => Uint8Array.from(atob(pem.replace(/-----[^-]+-----/g, '').replace(/\s+/g, '')), (c) => c.charCodeAt(0))

// ── APNs ──
let apnsJwt: { token: string; at: number } | null = null
async function apnsToken(): Promise<string> {
  if (apnsJwt && Date.now() - apnsJwt.at < 45 * 60_000) return apnsJwt.token // Apple: 20-60 dk arası yenile
  const key = await crypto.subtle.importKey('pkcs8', der(APNS_PRIVATE_KEY), { name: 'ECDSA', namedCurve: 'P-256' }, false, ['sign'])
  const head = enc({ alg: 'ES256', kid: APNS_KEY_ID })
  const body = enc({ iss: APNS_TEAM_ID, iat: Math.floor(Date.now() / 1000) })
  const sig = new Uint8Array(await crypto.subtle.sign({ name: 'ECDSA', hash: 'SHA-256' }, key, new TextEncoder().encode(`${head}.${body}`)))
  apnsJwt = { token: `${head}.${body}.${b64url(sig)}`, at: Date.now() }
  return apnsJwt.token
}

async function sendApns(d: Device, i: Item): Promise<'ok' | 'dead' | 'fail'> {
  const host = d.env === 'sandbox' ? 'api.sandbox.push.apple.com' : 'api.push.apple.com'
  const res = await fetch(`https://${host}/3/device/${d.token}`, {
    method: 'POST',
    headers: {
      authorization: `bearer ${await apnsToken()}`, 'apns-topic': APNS_TOPIC, 'apns-push-type': 'alert',
      'apns-priority': '10', 'apns-collapse-id': i.kind === 'like' ? 'like' : `${i.kind}-${i.ref ?? ''}`.slice(0, 64),
    },
    body: JSON.stringify({ aps: { alert: { body: text(i) }, sound: 'default' }, kind: i.kind, ref: i.ref }),
  })
  if (res.ok) return 'ok'
  const reason = (await res.json().catch(() => ({})))?.reason ?? ''
  if (res.status === 410 || reason === 'BadDeviceToken' || reason === 'Unregistered') return 'dead'
  console.error('apns', res.status, reason)
  return 'fail'
}

// ── FCM ──
let fcm: { token: string; until: number; project: string } | null = null
async function fcmToken() {
  if (fcm && Date.now() < fcm.until) return fcm
  const sa = JSON.parse(FCM_SA)
  const key = await crypto.subtle.importKey('pkcs8', der(sa.private_key), { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['sign'])
  const now = Math.floor(Date.now() / 1000)
  const head = enc({ alg: 'RS256', typ: 'JWT' })
  const body = enc({ iss: sa.client_email, scope: 'https://www.googleapis.com/auth/firebase.messaging',
                     aud: 'https://oauth2.googleapis.com/token', iat: now, exp: now + 3600 })
  const sig = new Uint8Array(await crypto.subtle.sign('RSASSA-PKCS1-v1_5', key, new TextEncoder().encode(`${head}.${body}`)))
  const res = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST', headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion: `${head}.${body}.${b64url(sig)}` }),
  })
  const t = await res.json()
  if (!res.ok) throw new Error(`fcm_oauth_${res.status}`)
  fcm = { token: t.access_token, until: Date.now() + (t.expires_in - 120) * 1000, project: sa.project_id }
  return fcm
}

async function sendFcm(d: Device, i: Item): Promise<'ok' | 'dead' | 'fail'> {
  const f = await fcmToken()
  const res = await fetch(`https://fcm.googleapis.com/v1/projects/${f.project}/messages:send`, {
    method: 'POST', headers: { Authorization: `Bearer ${f.token}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ message: {
      token: d.token,
      notification: { body: text(i) },
      data: { kind: i.kind, ref: i.ref ?? '' },
      android: { priority: 'high', notification: { channel_id: i.kind, tag: i.kind === 'like' ? 'like' : `${i.kind}-${i.ref ?? ''}` } },
    } }),
  })
  if (res.ok) return 'ok'
  const err = await res.json().catch(() => ({}))
  const code = err?.error?.details?.find?.((x: { errorCode?: string }) => x.errorCode)?.errorCode ?? err?.error?.status
  if (res.status === 404 || code === 'UNREGISTERED' || code === 'INVALID_ARGUMENT') return 'dead'
  console.error('fcm', res.status, code)
  return 'fail'
}

async function apnsSelfTest() {
  const missing = [['APNS_KEY_ID', APNS_KEY_ID], ['APNS_TEAM_ID', APNS_TEAM_ID], ['APNS_PRIVATE_KEY', APNS_PRIVATE_KEY]]
    .filter(([, v]) => !v).map(([k]) => k)
  if (missing.length) return { ok: false, missing, topic: APNS_TOPIC }
  let token: string
  try {
    apnsJwt = null
    token = await apnsToken()
  } catch {
    return { ok: false, error: 'private_key_unreadable', topic: APNS_TOPIC }
  }
  const fake = '0'.repeat(64)
  const out: Record<string, { status: number; reason: string }> = {}
  for (const [env, host] of [['sandbox', 'api.sandbox.push.apple.com'], ['production', 'api.push.apple.com']]) {
    try {
      const res = await fetch(`https://${host}/3/device/${fake}`, {
        method: 'POST',
        headers: { authorization: `bearer ${token}`, 'apns-topic': APNS_TOPIC, 'apns-push-type': 'alert', 'apns-priority': '10' },
        body: JSON.stringify({ aps: { alert: { body: 'test' } } }),
      })
      out[env] = { status: res.status, reason: (await res.json().catch(() => ({})))?.reason ?? '' }
    } catch (e) {
      out[env] = { status: 0, reason: `network: ${String(e).slice(0, 80)}` }
    }
  }
  const good = Object.values(out).some((r) => r.reason === 'BadDeviceToken')
  return { ok: good, topic: APNS_TOPIC, results: out,
    meaning: good ? 'Anahtar, ekip ve paket kimliği doğru (sahte belirteç reddedildi).'
                  : 'InvalidProviderToken: anahtar ya da ekip yanlış; TopicDisallowed/BadTopic: paket kimliği yanlış.' }
}

Deno.serve(async (req) => {
  const apnsReady = !!(APNS_KEY_ID && APNS_TEAM_ID && APNS_PRIVATE_KEY)
  const fcmReady = !!FCM_SA
  const db = createClient(Deno.env.get('SUPABASE_URL')!, SERVICE_KEY, { auth: { persistSession: false } })
  if (!(await authorized(req, db))) return json(401, { error: 'unauthorized' })

  // Öz denetim (gerçek cihaz olmadan APNs anahtarını sınar): kuyruğa dokunmaz, sahte belirtece birer istek atar.
  // BadDeviceToken = anahtar, ekip ve konu doğru; InvalidProviderToken = anahtar ya da ekip yanlış;
  // TopicDisallowed / BadTopic = paket kimliği yanlış. Gizli değer döndürülmez ve loglanmaz.
  const body = await req.json().catch(() => ({}))
  if (body?.selftest === true) return json(200, await apnsSelfTest())
  const { data, error } = await db.rpc('push_batch', { p_limit: 200 })
  if (error) return json(500, { error: error.message })
  const items = (data ?? []) as Item[]
  const done: number[] = []
  const dead: string[] = []
  let sent = 0
  for (const i of items) {
    // Cihazlarının hiçbiri gönderilebilir platformda değilse kayıt kuyrukta kalır (anahtar girilince gider).
    // Biri bile gönderilebiliyorsa kayıt kapanır: aynı bildirim ikinci kez gitmez.
    const ready = (d: Device) => (d.platform === 'ios' ? apnsReady : fcmReady)
    const pending = i.devices.length > 0 && !i.devices.some(ready)
    for (const d of i.devices) {
      if (!ready(d)) continue
      try {
        const r = d.platform === 'ios' ? await sendApns(d, i) : await sendFcm(d, i)
        if (r === 'ok') sent++
        if (r === 'dead') dead.push(d.token)
      } catch (e) {
        console.error('push', d.platform, String(e))
      }
    }
    if (!pending) done.push(i.id)
  }
  if (done.length || dead.length) {
    const { error: e2 } = await db.rpc('push_done', { p_ids: done, p_dead_tokens: dead })
    if (e2) return json(500, { error: e2.message })
  }
  return json(200, { items: items.length, sent, done: done.length, dead: dead.length, apns: apnsReady, fcm: fcmReady })
})
