#!/usr/bin/env bash
# Yerel tohum karelerini üretir ve yerel Supabase deposuna yükler.
# `supabase db reset` sonrasında bir kez çalıştır. Yalnızca yerel yığın içindir (127.0.0.1).
set -euo pipefail
cd "$(dirname "$0")"
API="http://127.0.0.1:54321"
# Yerel yığının herkesçe bilinen demo servis anahtarı (supabase status'tan). Bulut anahtarı buraya yazılmaz.
KEY="$(supabase status -o env 2>/dev/null | sed -n 's/^SERVICE_ROLE_KEY="\(.*\)"$/\1/p')"
[ -n "$KEY" ] || { echo "Yerel Supabase çalışmıyor: önce 'supabase start'"; exit 1; }
OUT="$(mktemp -d)/seed-media"
swift make-seed-images.swift "$OUT" >/dev/null
for i in $(seq 1 13); do
  n=$(printf "%02d" "$i"); id=$(printf "%012d" "$i")
  uid="00000000-0000-4000-8000-$id"; pid="00000000-0000-4000-9000-$id"
  for suffix in "" "_t"; do
    curl -sf -X POST "$API/storage/v1/object/photos/$uid/$pid$suffix.jpg" \
      -H "Authorization: Bearer $KEY" -H "apikey: $KEY" -H "Content-Type: image/jpeg" -H "x-upsert: true" \
      --data-binary "@$OUT/$n$suffix.jpg" >/dev/null
  done
done
echo "13 tohum karesi yüklendi."
