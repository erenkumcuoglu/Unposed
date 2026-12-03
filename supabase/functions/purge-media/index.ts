// Depo temizliği: sırası gelen dosyaları (süresi dolan kare ve sohbet fotoğrafı, silinen hesap) Storage API ile siler.
// Kuyruğu veritabanı doldurur (private.expire_photos, delete_account); raporlanan içerik bekletilir.
// pg_cron 10 dakikada bir çağırır (private.invoke_media_purge → iç belirteç; kurulum gerekmez).
// Servis anahtarıyla ya da cron belirteciyle çağrılabilir.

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

Deno.serve(async (req) => {
  const db = createClient(Deno.env.get('SUPABASE_URL')!, SERVICE_KEY, { auth: { persistSession: false } })
  if (!(await authorized(req, db))) return new Response('unauthorized', { status: 401 })
  let removed = 0
  for (let round = 0; round < 10; round++) {
    const { data, error } = await db.rpc('media_purge_batch', { p_limit: 500 })
    if (error) return new Response(JSON.stringify({ error: error.message, removed }), { status: 500 })
    if (!data?.length) break
    const paths = data.map((r: { path: string }) => r.path)
    const { error: rmError } = await db.storage.from('photos').remove(paths)
    if (rmError) return new Response(JSON.stringify({ error: rmError.message, removed }), { status: 500 })
    // Depoda zaten olmayan dosya da başarılı sayılır; kuyruktan düşer.
    await db.rpc('media_purge_done', { p_ids: data.map((r: { id: number }) => r.id) })
    removed += data.length
  }
  return new Response(JSON.stringify({ removed }), { headers: { 'Content-Type': 'application/json' } })
})
