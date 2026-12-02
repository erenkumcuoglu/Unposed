// Depo temizliği: sırası gelen dosyaları (süresi dolan kare ve sohbet fotoğrafı, silinen hesap) Storage API ile siler.
// Kuyruğu veritabanı doldurur (private.expire_photos, delete_account); raporlanan içerik bekletilir.
// pg_cron 10 dakikada bir çağırır (private.invoke_media_purge; Vault'ta adres ve servis anahtarı gerekir).
// Yalnızca servis anahtarıyla çağrılabilir.

import { createClient } from 'npm:@supabase/supabase-js@2.49.4'

const SERVICE_KEY = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!

Deno.serve(async (req) => {
  if (req.headers.get('authorization') !== `Bearer ${SERVICE_KEY}`) return new Response('unauthorized', { status: 401 })
  const db = createClient(Deno.env.get('SUPABASE_URL')!, SERVICE_KEY, { auth: { persistSession: false } })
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
