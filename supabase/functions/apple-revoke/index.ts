// Apple ile giriş belirtecinin iptali (App Store 5.1.1(v): hesap silinince Apple belirteci iptal edilir).
//
// Uygulama hesap silmeden hemen önce Apple'dan taze bir yetki kodu alır ve buraya gönderir (Features/Credits/Sheets.swift).
// Bu fonksiyon kodu Apple'da belirtece çevirir ve belirteci iptal eder. Oturum açmış kullanıcı ister (JWT doğrulaması açık).
//
// Ortam (Apple Developer → Certificates, Identifiers & Profiles → Keys → "Sign in with Apple" anahtarı):
//   APPLE_TEAM_ID, APPLE_KEY_ID, APPLE_PRIVATE_KEY (.p8 dosyasının tamamı), APPLE_CLIENT_ID (uygulamanın paket kimliği).

const TEAM = Deno.env.get('APPLE_TEAM_ID') ?? ''
const KEY_ID = Deno.env.get('APPLE_KEY_ID') ?? ''
const PRIVATE_KEY = Deno.env.get('APPLE_PRIVATE_KEY') ?? ''
const CLIENT_ID = Deno.env.get('APPLE_CLIENT_ID') ?? ''

const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } })

const b64url = (bytes: Uint8Array) =>
  btoa(String.fromCharCode(...bytes)).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '')
const enc = (o: unknown) => b64url(new TextEncoder().encode(JSON.stringify(o)))

// Apple'ın istediği istemci sırrı: ES256 imzalı kısa ömürlü JWT.
async function clientSecret(): Promise<string> {
  const pem = PRIVATE_KEY.replace(/-----[^-]+-----/g, '').replace(/\s+/g, '')
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0))
  const key = await crypto.subtle.importKey('pkcs8', der, { name: 'ECDSA', namedCurve: 'P-256' }, false, ['sign'])
  const now = Math.floor(Date.now() / 1000)
  const head = enc({ alg: 'ES256', kid: KEY_ID })
  const body = enc({ iss: TEAM, iat: now, exp: now + 300, aud: 'https://appleid.apple.com', sub: CLIENT_ID })
  const sig = new Uint8Array(await crypto.subtle.sign({ name: 'ECDSA', hash: 'SHA-256' }, key, new TextEncoder().encode(`${head}.${body}`)))
  return `${head}.${body}.${b64url(sig)}`
}

async function post(path: string, params: Record<string, string>) {
  return fetch(`https://appleid.apple.com/auth/${path}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams(params),
  })
}

Deno.serve(async (req) => {
  if (req.method !== 'POST') return json(405, { error: 'method' })
  if (!TEAM || !KEY_ID || !PRIVATE_KEY || !CLIENT_ID) return json(501, { error: 'not_configured' })
  let code = ''
  try {
    code = (await req.json())?.code ?? ''
  } catch { /* boş */ }
  if (!code) return json(400, { error: 'code' })

  const secret = await clientSecret()
  const tokenRes = await post('token', { client_id: CLIENT_ID, client_secret: secret, code, grant_type: 'authorization_code' })
  if (!tokenRes.ok) return json(502, { error: 'token', status: tokenRes.status })
  const tokens = await tokenRes.json()
  const token = tokens.refresh_token ?? tokens.access_token
  const hint = tokens.refresh_token ? 'refresh_token' : 'access_token'
  const revokeRes = await post('revoke', { client_id: CLIENT_ID, client_secret: secret, token, token_type_hint: hint })
  if (!revokeRes.ok) return json(502, { error: 'revoke', status: revokeRes.status })
  return json(200, { revoked: true })
})
