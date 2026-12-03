// Gece özeti: dünün (İstanbul) toplam sayılarını CMS'e gönderir (cms/docs/ingest-sozlesmesi.md → ingest_kpis_with_token).
// Kişisel veri gitmez. pg_cron her gece 00:15'te çağırır (private.invoke_function('kpi-nightly'), iç belirteçle).
// Servis anahtarıyla ya da cron belirteciyle çağrılır. Gövde isteğe bağlı: { "day": "2026-12-01" } (elle yeniden gönderim; aynı gün üzerine yazılır).
// Ortam (gizli değerler, Eren girer): CMS_URL, CMS_ANON_KEY, CMS_KPI_TOKEN; KPI_ENV (varsayılan prod).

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
const CMS_URL = (Deno.env.get('CMS_URL') ?? '').replace(/\/$/, '')
const CMS_ANON_KEY = Deno.env.get('CMS_ANON_KEY') ?? ''
const CMS_KPI_TOKEN = Deno.env.get('CMS_KPI_TOKEN') ?? ''
const ENV = Deno.env.get('KPI_ENV') === 'dev' ? 'dev' : 'prod'

const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } })

function yesterdayIstanbul(): string {
  const now = new Date(Date.now() + 3 * 3600_000) // Türkiye UTC+3, yaz saati yok
  now.setUTCDate(now.getUTCDate() - 1)
  return now.toISOString().slice(0, 10)
}

Deno.serve(async (req) => {
  let day = yesterdayIstanbul()
  try {
    const b = await req.json()
    if (typeof b?.day === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(b.day)) day = b.day
  } catch { /* gövde yok */ }

  const db = createClient(Deno.env.get('SUPABASE_URL')!, SERVICE_KEY, { auth: { persistSession: false } })
  if (!(await authorized(req, db))) return json(401, { error: 'unauthorized' })
  const { data: metrics, error } = await db.rpc('daily_kpis', { p_day: day })
  if (error) return json(500, { error: error.message })
  if (!CMS_URL || !CMS_ANON_KEY || !CMS_KPI_TOKEN) return json(200, { day, metrics, sent: false, reason: 'not_configured' })

  const res = await fetch(`${CMS_URL}/rest/v1/rpc/ingest_kpis_with_token`, {
    method: 'POST',
    headers: { apikey: CMS_ANON_KEY, Authorization: `Bearer ${CMS_ANON_KEY}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ p_token: CMS_KPI_TOKEN, p_app: 'unposed', p_env: ENV, p_day: day, p_metrics: metrics }),
  })
  const text = await res.text()
  if (!res.ok) return json(502, { day, error: `cms_${res.status}`, detail: text.slice(0, 300) })
  return json(200, { day, sent: true, cms: JSON.parse(text || '{}') })
})
