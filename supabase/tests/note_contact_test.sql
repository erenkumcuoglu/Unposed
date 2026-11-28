-- Notta iletişim bilgisi engeli.
begin;
create extension if not exists pgtap with schema extensions;
select plan(20);
select ok(private.contains_contact(x), 'Engellenir: ' || x) from unnest(array[
  '0532 123 45 67', '5321234567', '+90 (532) 123-45-67', 'ig: erenk', 'insta eren', 'İnstagram hesabım', '1nst4 bak',
  'i n s t a', '@eren', 'bana yaz: eren95', 'eren_k', 'eren.k', 'sıfır beş üç iki bir', 'wp den yaz', 'snap', 'www.site.com'
]) as x;
select ok(not private.contains_contact(x), 'Geçer: ' || x) from unnest(array[
  'Moda sahilde kahve, gelen var mı?', 'Bugün 2 kahve 1 simit', 'saat 9.30''da çıkıyorum',
  'bir kahve bir sohbet bir yürüyüş bir film'
]) as x;
select * from finish();
rollback;
