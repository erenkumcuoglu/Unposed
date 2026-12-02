// Web sitesindeki formlar (unposed.omegadijital.com): KVKK başvurusu, hesap silme talebi, moderasyon itirazı.
// Herkese açık (oturum gerekmez), hız sınırlı (aynı e-postadan günde 3, tümünden saatte 60; sunucuda). IP saklanmaz.
// Kayıtlar private.web_requests tablosuna gider; CMS moderasyon sekmesi mod_web_requests ile okur.
//
// İstek (sitenin gönderdiği gövde): POST, Content-Type: application/json
//   { "tur": "kvkk" | "silme" | "itiraz", "dil": "tr" | "en", "ad": "...", "eposta": "...", "mesaj": "...",
//     "giris": "apple" | "google" (yalnız silme'de zorunlu), "hesap_eposta": "..." (isteğe bağlı),
//     "website": "" (bot tuzağı; dolu gelirse kaydedilmez, yine 200 döner) }
//   Eski alan adları da kabul edilir: kind (kvkk|delete_account|appeal), name, email, message, provider.
// Yanıtlar:
//   200 { "ok": true, "ref": "UNP-123" }
//   400 { "ok": false, "error": "invalid_kind" | "invalid_name" | "invalid_email" | "invalid_account_email" |
//                                "invalid_message" | "invalid_provider" | "body" }
//   429 { "ok": false, "error": "rate_limited" }
//   405 { "ok": false, "error": "method" }   500 { "ok": false, "error": "server" }
// CORS: WEB_FORM_ORIGINS (virgüllü). Varsayılan: https://unposed.omegadijital.com ve yerel deneme (localhost, 127.0.0.1).

import { createClient } from 'npm:@supabase/supabase-js@2.49.4'

const ORIGINS = (Deno.env.get('WEB_FORM_ORIGINS') ?? 'https://unposed.omegadijital.com').split(',').map((s) => s.trim())
const LOCAL = /^http:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/
const KIND: Record<string, string> = { kvkk: 'kvkk', silme: 'delete_account', itiraz: 'appeal',
  delete_account: 'delete_account', appeal: 'appeal' }
const KNOWN = new Set(['invalid_kind', 'invalid_name', 'invalid_email', 'invalid_account_email', 'invalid_message',
  'invalid_provider', 'rate_limited'])

function cors(req: Request): Record<string, string> {
  const origin = req.headers.get('origin') ?? ''
  return {
    'Access-Control-Allow-Origin': ORIGINS.includes(origin) || LOCAL.test(origin) ? origin : ORIGINS[0],
    'Access-Control-Allow-Methods': 'POST, OPTIONS',
    'Access-Control-Allow-Headers': 'content-type',
    Vary: 'Origin',
  }
}

Deno.serve(async (req) => {
  const headers = { ...cors(req), 'Content-Type': 'application/json' }
  const json = (status: number, body: unknown) => new Response(JSON.stringify(body), { status, headers })
  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers })
  if (req.method !== 'POST') return json(405, { ok: false, error: 'method' })

  let body: Record<string, unknown>
  try {
    body = await req.json()
  } catch {
    return json(400, { ok: false, error: 'body' })
  }
  const str = (k: string) => (typeof body?.[k] === 'string' ? (body[k] as string) : '')
  // Bot tuzağı: görünmez alan doldurulmuşsa başarılı gibi yanıt ver, kaydetme.
  if (str('website') !== '') return json(200, { ok: true, ref: 'UNP-0' })

  const db = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, {
    auth: { persistSession: false },
  })
  const { data, error } = await db.rpc('submit_web_form', {
    p_kind: KIND[str('tur') || str('kind')] ?? 'invalid',
    p_name: str('ad') || str('name'),
    p_email: str('eposta') || str('email'),
    p_message: str('mesaj') || str('message'),
    p_provider: str('giris') || str('provider') || null,
    p_lang: str('dil') === 'en' ? 'en' : 'tr',
    p_account_email: str('hesap_eposta') || null,
  })
  if (error) {
    if (KNOWN.has(error.message)) return json(error.message === 'rate_limited' ? 429 : 400, { ok: false, error: error.message })
    console.error('web-form', error.message)
    return json(500, { ok: false, error: 'server' })
  }
  return json(200, { ok: true, ref: data?.ref })
})
