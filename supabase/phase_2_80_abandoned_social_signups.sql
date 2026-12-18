-- Phase 2.80: Abgebrochene Apple-/Google-Anmeldungen hinterlassen kein Konto
-- (ADR-0055).
--
-- Der Fehler: `signInWithIdToken` legt `auth.users` samt Identitaet schon vor
-- dem Namensschritt an. Wer den Namensschritt abbrach (oder die App dort
-- beendete), liess einen Nutzer ohne Profil zurueck. Dessen Apple- bzw.
-- Google-Identitaet war damit belegt: Das Verbinden mit einem bestehenden
-- Konto scheiterte an `identity_already_exists` ("mit einem anderen Konto
-- verbunden"). Gefunden am 17.12.2026 an genau einem solchen Nutzer.
--
-- Zwei Wege raeumen auf, beide mit derselben engen Bedingung
-- (`is_abandoned_social_signup`): kein Profil, kein Passwort, keine
-- `email`-Identitaet, mindestens eine Identitaet und nur `apple`/`google`.
-- Ein Konto mit Profil oder ein Name+PIN-Konto trifft die Bedingung nie -
-- also auch kein Admin (`is_admin` steht im Profil).
--
--   * `abandon_social_signup()`: ruft die App beim Abbruch des Namensschritts
--     mit der Sitzung des Nutzers. Loescht nur `auth.uid()` und nur, wenn die
--     Bedingung zutrifft; sonst `false` ohne Wirkung. Kein Apple-Widerruf:
--     Dafuer braeuchte es ein frisches Apple-Blatt, und ein zweites Blatt
--     beim Abbrechen waere absurd. Die naechste Anmeldung mit derselben
--     Apple-ID legt einfach einen neuen Nutzer an.
--   * `purge_abandoned_social_signups()`: fuer die Faelle, in denen die App
--     nicht mehr dazu kam (beendet, Funkloch). Taeglich per pg_cron, nur fuer
--     Nutzer, die aelter als ein Tag sind - wer gerade im Namensschritt steht,
--     bleibt unberuehrt. Keine Rechte fuer Konten.
--
-- Neu ist die Erweiterung pg_cron (bisher bewusst kein Cron, ADR-0054 - dort
-- war eine Minute zu langsam; hier ist ein Tag genau richtig).
--
-- Der Strukturmarker bleibt bei 72: keine Tabellenaenderung. Setzt Phase 2.78
-- voraus (Kaskade auth.identities -> auth.users dort geprueft).

begin;

do $$
begin
  if not exists (
    select 1 from public.isihunt_schema_state
    where singleton = true and schema_version = 72
  ) then
    raise exception 'Phase 2.72 muss vor Phase 2.80 ausgefuehrt werden';
  end if;
  if not has_table_privilege(current_user, 'auth.identities', 'SELECT') then
    raise exception 'Rolle % darf auth.identities nicht lesen', current_user;
  end if;
  if not has_table_privilege(current_user, 'auth.users', 'DELETE') then
    raise exception 'Rolle % darf auth.users nicht loeschen', current_user;
  end if;
end;
$$;

create extension if not exists pg_cron with schema pg_catalog;

-- Die eine Bedingung fuer beide Wege. Bewusst streng: Lieber bleibt ein
-- verwaister Nutzer liegen, als dass ein echtes Konto verschwindet.
create or replace function public.is_abandoned_social_signup(p_user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (select 1 from auth.users u where u.id = p_user_id)
     and not exists (select 1 from public.profiles p where p.id = p_user_id)
     and not exists (
       select 1 from auth.users u
       where u.id = p_user_id and coalesce(u.encrypted_password, '') <> ''
     )
     and exists (select 1 from auth.identities i where i.user_id = p_user_id)
     and not exists (
       select 1 from auth.identities i
       where i.user_id = p_user_id and i.provider not in ('apple', 'google')
     );
$$;

revoke execute on function public.is_abandoned_social_signup(uuid) from public, anon, authenticated;

create or replace function public.abandon_social_signup()
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := auth.uid();
begin
  if uid is null then raise exception 'Anmeldung erforderlich'; end if;
  -- Sperrt die Zeile gegen ein gleichzeitiges `initialize_profile_progress`.
  perform 1 from auth.users where id = uid for update;
  if not public.is_abandoned_social_signup(uid) then
    return false;
  end if;
  delete from auth.users where id = uid;
  return true;
end;
$$;

revoke execute on function public.abandon_social_signup() from public, anon;
grant execute on function public.abandon_social_signup() to authenticated;

create or replace function public.purge_abandoned_social_signups()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  removed integer;
begin
  with gone as (
    delete from auth.users u
    where u.created_at < now() - interval '1 day'
      and public.is_abandoned_social_signup(u.id)
    returning 1
  )
  select count(*) into removed from gone;
  return removed;
end;
$$;

revoke execute on function public.purge_abandoned_social_signups() from public, anon, authenticated;

-- Gleicher Name ersetzt einen vorhandenen Eintrag: Die Migration darf zweimal
-- laufen.
select cron.schedule(
  'isihunt-purge-abandoned-social-signups',
  '17 3 * * *',
  'select public.purge_abandoned_social_signups()'
);

-- Selbstpruefung: bricht die ganze Transaktion ab, wenn etwas nicht stimmt.
do $$
declare
  admin_id uuid;
  pin_id uuid;
begin
  if not has_function_privilege('authenticated', 'public.abandon_social_signup()', 'EXECUTE') then
    raise exception 'authenticated darf abandon_social_signup nicht ausfuehren';
  end if;
  if has_function_privilege('anon', 'public.abandon_social_signup()', 'EXECUTE') then
    raise exception 'anon darf abandon_social_signup ausfuehren';
  end if;
  if has_function_privilege('authenticated', 'public.purge_abandoned_social_signups()', 'EXECUTE')
     or has_function_privilege('anon', 'public.purge_abandoned_social_signups()', 'EXECUTE') then
    raise exception 'Konten duerfen purge_abandoned_social_signups ausfuehren';
  end if;
  if has_function_privilege('authenticated', 'public.is_abandoned_social_signup(uuid)', 'EXECUTE') then
    raise exception 'Konten duerfen is_abandoned_social_signup ausfuehren';
  end if;

  -- Kein bestehendes Konto mit Profil darf als verwaist gelten.
  select id into admin_id from public.profiles where is_admin limit 1;
  if admin_id is not null and public.is_abandoned_social_signup(admin_id) then
    raise exception 'Admin-Konto gilt als verwaist';
  end if;
  if exists (
    select 1 from public.profiles p where public.is_abandoned_social_signup(p.id)
  ) then
    raise exception 'Ein Konto mit Profil gilt als verwaist';
  end if;
  -- Und kein Name+PIN-Konto, auch ohne Profil.
  select u.id into pin_id from auth.users u
  where coalesce(u.encrypted_password, '') <> '' limit 1;
  if pin_id is not null and public.is_abandoned_social_signup(pin_id) then
    raise exception 'Name+PIN-Konto gilt als verwaist';
  end if;

  if not exists (
    select 1 from cron.job where jobname = 'isihunt-purge-abandoned-social-signups'
  ) then
    raise exception 'Cron-Auftrag fehlt';
  end if;
end;
$$;

commit;
notify pgrst, 'reload schema';
