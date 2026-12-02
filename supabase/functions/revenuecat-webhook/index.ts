// RevenueCat web kancası (#18): kredi paketi satın alındığında krediyi bakiyeye yazar.
//
// RevenueCat → Project settings → Integrations → Webhooks:
//   URL: https://<proje>.supabase.co/functions/v1/revenuecat-webhook
//   Authorization header: "Bearer <REVENUECAT_WEBHOOK_AUTH>" (aynı değer bu fonksiyonun gizli ortam değişkeninde)
// Uygulama RevenueCat'e app_user_id olarak Supabase kullanıcı kimliğini verir (Core/Store.swift).
//
// Kurallar:
// - Her olay store_events'e yazılır (event.id tekil: aynı olay iki kez işlenmez).
// - INITIAL_PURCHASE ve NON_RENEWING_PURCHASE (tüketilebilir paket) → grant_purchase_from_store.
//   Kredi defteri işlem kimliğine göre tekil: RevenueCat aynı satın almayı yeniden gönderse de kredi bir kez yazılır.
// - CANCELLATION (tüketilebilir pakette iade) → revoke_purchase_from_store: iade edilen kredi kadar düşülür, bakiye eksiye
//   inmez; aynı kullanıcının ikinci iadesinde hesap askıya alınır ve moderatör kuyruğuna düşer (Eren 2026-12-02).
// - Diğer olaylar: yalnızca kayıt.
// - Hata olursa 500 döner; RevenueCat yeniden dener, işlem tekil olduğu için çift yazma olmaz.
//
// Ortam: REVENUECAT_WEBHOOK_AUTH. SUPABASE_URL ve SUPABASE_SERVICE_ROLE_KEY Supabase tarafından sağlanır.

import { createClient } from 'npm:@supabase/supabase-js@2.49.4'

const AUTH = Deno.env.get('REVENUECAT_WEBHOOK_AUTH') ?? ''
const GRANT = new Set(['INITIAL_PURCHASE', 'NON_RENEWING_PURCHASE'])
const REFUND = new Set(['CANCELLATION'])
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } })

Deno.serve(async (req) => {
  if (req.method !== 'POST') return json(405, { error: 'method' })
  if (!AUTH || req.headers.get('authorization') !== `Bearer ${AUTH}`) return json(401, { error: 'unauthorized' })

  let event: Record<string, any>
  try {
    event = (await req.json())?.event
  } catch {
    return json(400, { error: 'body' })
  }
  if (!event?.id || !event?.type) return json(400, { error: 'event' })

  const db = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, {
    auth: { persistSession: false },
  })

  // Satın alma kullanıcı bağlanmadan önce yapıldıysa app_user_id anonim olabilir: takma adlar arasında Supabase kimliğini ara.
  const candidates = [event.app_user_id, event.original_app_user_id, ...(event.aliases ?? [])]
  const userId = candidates.find((x) => typeof x === 'string' && UUID.test(x)) ?? null

  const { data: existing } = await db.from('store_events').select('processed_at').eq('id', event.id).maybeSingle()
  if (existing?.processed_at) return json(200, { ok: true, duplicate: true })
  if (!existing) {
    const { error } = await db.from('store_events').insert({
      id: event.id,
      type: event.type,
      app_user_id: userId ?? event.app_user_id ?? null,
      product_id: event.product_id ?? null,
      transaction_id: event.transaction_id ?? null,
      environment: event.environment ?? null,
      payload: event,
    })
    if (error && error.code !== '23505') return json(500, { error: error.message })
  }

  if (GRANT.has(event.type)) {
    if (!userId) {
      await db.from('store_events').update({ error: 'no_user_id' }).eq('id', event.id)
      return json(200, { ok: false, error: 'no_user_id' }) // yeniden denemek düzeltmez; elle bakılır
    }
    const { error } = await db.rpc('grant_purchase_from_store', {
      p_user: userId,
      p_product: event.product_id,
      p_transaction: event.transaction_id ?? event.id,
    })
    if (error) {
      await db.from('store_events').update({ error: error.message }).eq('id', event.id)
      return json(500, { error: error.message })
    }
  }

  if (REFUND.has(event.type) && userId) {
    const { error } = await db.rpc('revoke_purchase_from_store', {
      p_user: userId,
      p_transaction: event.transaction_id ?? event.original_transaction_id ?? event.id,
    })
    if (error) {
      await db.from('store_events').update({ error: error.message }).eq('id', event.id)
      return json(500, { error: error.message })
    }
  }

  await db.from('store_events').update({ processed_at: new Date().toISOString(), error: null }).eq('id', event.id)
  return json(200, { ok: true })
})
