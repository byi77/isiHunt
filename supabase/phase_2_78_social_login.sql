-- Phase 2.78: Anmeldung mit Apple und Google (SOCIAL_LOGIN_PLAN.md Schritt 1).
--
-- Apple und Google sind zusaetzliche Wege zur selben Supabase-Identitaet; das
-- Profil haengt weiter allein an `auth.users.id`. `initialize_profile_progress`
-- und `is_player_name_available` haengen nur an `auth.uid()` und bleiben,
-- wie sie sind (Phase 2.34).
--
-- Geaendert wird allein `update_profile_identity` (Umbenennen). Bisher schrieb
-- sie bei jedem Konto mit `@` in der Adresse `auth.users.email` auf
-- `<neuer name>@<alte Domain>` um und setzte `user_metadata.alias`. Das ist
-- fuer Name+PIN noetig - die Adresse IST dort der Login (Phase 2.8/2.9). Bei
-- Apple wuerde aus `xyz@privaterelay.appleid.com` aber
-- `neuername@privaterelay.appleid.com`, bei Google aus der echten Adresse
-- eine fremde. Ab jetzt nur noch fuer Konten, die sich mit Passwort anmelden.
--
-- Woran ein Name+PIN-Konto erkannt wird: an einem gesetzten Passwort ODER an
-- einer Identitaet mit Anbieter `email`. Beides entsteht nur ueber
-- `auth.signUp(email:password:)`; Apple und Google legen weder das eine noch
-- das andere an. Bewusst ODER statt UND: Ein Name+PIN-Konto, das die Bedingung
-- verfehlt, waere nach dem naechsten Umbenennen ausgesperrt (sein Login
-- folgte dem neuen Namen nicht) - das schlimmere der beiden Fehlbilder. Nicht
-- `user_metadata.alias`: den kann jeder Nutzer selbst setzen.
--
-- Ob die Bedingung jedes bestehende Name+PIN-Konto trifft, prueft die
-- Selbstpruefung unten gegen die echten Zeilen: Jedes Konto mit
-- `user_metadata.alias` (setzt die App beim Registrieren, Phase 2.6) muss sie
-- erfuellen, sonst bricht die Migration ab. Das Admin-Konto Yavuz bleibt
-- dasselbe; verbindet es Apple oder Google, behaelt es sein Passwort und
-- damit das Umschreiben.
--
-- Die Loeschung mit Apple-Widerruf laeuft ueber die Edge-Funktion
-- `delete-account` und ruft dort das unveraenderte `delete_own_account()`
-- (Phase 2.73) mit der Sitzung des Nutzers.
--
-- Der Strukturmarker bleibt bei 72 wie in Phase 2.73 bis 2.77: keine
-- Tabellenaenderung, nur eine Funktion. Setzt Phase 2.34 voraus, unabhaengig
-- von 2.73 bis 2.77.

begin;

do $$
begin
  if not exists (
    select 1 from public.isihunt_schema_state
    where singleton = true and schema_version = 72
  ) then
    raise exception 'Phase 2.72 muss vor Phase 2.78 ausgefuehrt werden';
  end if;
  if to_regprocedure('public.update_profile_identity(text)') is null then
    raise exception 'Phase 2.34 (update_profile_identity) fehlt';
  end if;
  -- Die Funktion liest `auth.identities` mit den Rechten ihres Eigentuemers.
  if not has_table_privilege(current_user, 'auth.identities', 'SELECT') then
    raise exception 'Rolle % darf auth.identities nicht lesen', current_user;
  end if;
end;
$$;

create or replace function public.update_profile_identity(p_name text)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := auth.uid();
  raw_name text := trim(coalesce(p_name, ''));
  safe_name text;
  alias_name text;
  current_email text;
  email_domain text;
  pin_login boolean;
begin
  if uid is null then raise exception 'Anmeldung erforderlich'; end if;
  if char_length(raw_name) not between 3 and 16
     or raw_name !~ '^[A-Za-z0-9]+$'
     or length(regexp_replace(raw_name, '[^0-9]', '', 'g')) > 4 then
    raise exception 'Name: 3-16 Zeichen, nur Buchstaben/Zahlen und hoechstens 4 Zahlen';
  end if;
  safe_name := public.normalize_player_name(raw_name);
  alias_name := lower(safe_name);

  if exists (
    select 1 from public.profiles
    where alias_normalized = alias_name and id <> uid
  ) or not public.is_player_name_available(safe_name, uid) then
    raise exception 'Dieser Name ist bereits vergeben';
  end if;

  insert into public.profiles (id, player_name, alias, alias_normalized)
  values (uid, safe_name, alias_name, alias_name)
  on conflict (id) do update
    set player_name = excluded.player_name,
        alias = excluded.alias,
        alias_normalized = excluded.alias_normalized,
        updated_at = now();

  select u.email,
         coalesce(u.encrypted_password, '') <> ''
           or exists (select 1 from auth.identities i where i.user_id = u.id and i.provider = 'email')
    into current_email, pin_login
  from auth.users u where u.id = uid;

  -- Nur der Name+PIN-Login folgt dem Namen; eine Apple- oder Google-Adresse
  -- ist kein Login und bleibt, wie der Anbieter sie geliefert hat.
  if pin_login and current_email is not null and position('@' in current_email) > 0 then
    email_domain := split_part(current_email, '@', 2);
    if split_part(current_email, '@', 1) <> alias_name then
      update auth.users
      set email = alias_name || '@' || email_domain,
          raw_user_meta_data = jsonb_set(
            coalesce(raw_user_meta_data, '{}'::jsonb), '{alias}', to_jsonb(alias_name), true
          )
      where id = uid;
    end if;
  end if;

  update public.profile_progress
  set data = jsonb_set(data, '{playerName}', to_jsonb(safe_name), true), updated_at = now()
  where profile_id = uid;
  update public.scores set player_name = safe_name where player_id = uid;
  return true;
end;
$$;

-- `create or replace` behaelt die Rechte; trotzdem ausdruecklich, damit die
-- Phase allein stimmt (ARCHITECTURE.md 9.8) und anon wie seit 2.77 draussen
-- bleibt.
revoke execute on function public.update_profile_identity(text) from public, anon;
grant execute on function public.update_profile_identity(text) to authenticated;

-- Selbstpruefung: bricht die ganze Transaktion ab, wenn etwas nicht stimmt.
do $$
declare
  verfehlt integer;
  loeschregel "char";
begin
  if not has_function_privilege('authenticated', 'public.update_profile_identity(text)', 'EXECUTE') then
    raise exception 'authenticated darf update_profile_identity nicht mehr ausfuehren';
  end if;
  if has_function_privilege('anon', 'public.update_profile_identity(text)', 'EXECUTE') then
    raise exception 'anon darf update_profile_identity ausfuehren';
  end if;

  -- Jedes bestehende Name+PIN-Konto muss als solches erkannt werden - sonst
  -- sperrte es das naechste Umbenennen aus.
  select count(*) into verfehlt
  from auth.users u
  where u.raw_user_meta_data ? 'alias'
    and coalesce(u.encrypted_password, '') = ''
    and not exists (select 1 from auth.identities i where i.user_id = u.id and i.provider = 'email');
  if verfehlt > 0 then
    raise exception '% Name+PIN-Konto/Konten ohne Passwort und ohne email-Identitaet - Bedingung passt nicht', verfehlt;
  end if;

  -- Offener Punkt aus SOCIAL_LOGIN_PLAN.md Abschnitt 8: Raeumt
  -- `delete from auth.users` (delete_own_account) die Identitaeten mit ab?
  -- Ohne Kaskade scheiterte jede Loeschung an der Fremdschluessel-Regel.
  select c.confdeltype into loeschregel
  from pg_constraint c
  where c.conrelid = 'auth.identities'::regclass
    and c.confrelid = 'auth.users'::regclass
    and c.contype = 'f';
  if loeschregel is null then
    raise notice 'auth.identities hat keinen Fremdschluessel auf auth.users - Identitaeten bleiben beim Loeschen liegen';
  elsif loeschregel <> 'c' then
    raise exception 'auth.identities -> auth.users loescht nicht kaskadierend (%)', loeschregel;
  else
    raise notice 'auth.identities -> auth.users: ON DELETE CASCADE';
  end if;
end;
$$;

commit;
notify pgrst, 'reload schema';
