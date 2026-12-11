-- Phase 2.73: Das eigene Konto endgueltig loeschen (`delete_own_account`).
--
-- Warum: Apple verlangt fuer Apps mit Kontoanlage die Loeschung in der App
-- (App Review Guideline 5.1.1(v)) - eine echte Loeschung, keine blosse
-- Deaktivierung. Die native App ruft diese Funktion aus Optionen > KONTO.
-- Das eingefrorene Web kennt sie nicht und ruft sie nie; fuer das Web aendert
-- sich nichts (ADR-0043: Serveraenderungen nur abwaertskompatibel).
--
-- Was geloescht wird - jede Tabelle mit Nutzerbezug aus `schema.sql` und den
-- Phasen 2.6 bis 2.72, ausdruecklich und in Abhaengigkeitsreihenfolge statt
-- allein ueber ON DELETE CASCADE:
--
--   * Drei Bezuege wuerden die Kaskade abbrechen und brauchen eigene Schritte:
--     - `boost_run_attempts.boost_id` und `profile_boosts.redemption_id` /
--       `profile_run_effect_boosts.redemption_id` sind ON DELETE RESTRICT.
--       RESTRICT prueft sofort, nicht am Ende der Anweisung - kaskadiert
--       `reward_redemptions` vor den Boosts, bricht alles ab.
--     - `reward_codes.redeemed_by` ist ON DELETE SET NULL, aber die
--       Tabellenbedingung verlangt fuer `status = 'redeemed'` einen
--       `redeemed_by`. Ein eingeloester Code wuerde die Loeschung mit einer
--       Check-Verletzung abbrechen.
--   * `scores` (Bestenliste) und `saves` haben keinen Fremdschluessel aufs
--     Profil; ohne eigenen Schritt blieben Name und Bestwert stehen - und der
--     Name bliebe ueber `is_player_name_available` gesperrt.
--   * `duel_match_results.player_results` traegt die Profil-ID als JSON, ohne
--     Fremdschluessel. Die Eintraege des Kontos werden anonymisiert, nicht
--     geloescht: Die Wertungen der Mitspieler sind bereits gebucht.
--
-- Laufende Duellraeume werden wie bei `leave_duel_room` (Phase 2.43)
-- geschlossen: Ablauf auf jetzt, offene Einladungen zurueckgezogen. Danach
-- setzen die Fremdschluessel `host_profile_id`, `guest_profile_id`,
-- `invited_profile_id` und `duel_room_participants.profile_id` auf NULL. Ein
-- dabei unvollstaendiges Match bleibt fuer alle ungewertet - dieselbe Regel
-- wie fuer anonyme Raeume (`record_duel_leaderboard_match`).
--
-- Admin-Konten sind ausgenommen: `reward_admin_audit.actor_profile_id` ist
-- ON DELETE RESTRICT und `reward_campaigns.created_by` ohne Loeschregel - das
-- Protokoll der Belohnungscodes soll nicht mit einem Fingertipp verschwinden.
-- Ein Admin-Konto wird im SQL-Editor bewusst abgebaut, nicht in der App.
--
-- Wiederholbar: Ein zweiter Aufruf mit demselben, noch gueltigen JWT findet
-- nichts mehr und meldet trotzdem Erfolg. Das braucht die App, wenn die
-- Antwort des ersten Aufrufs im Funkloch verloren ging.
--
-- Der Strukturmarker bleibt bewusst bei 72: Der Marker ist an die
-- Schema-Erwartung des eingefrorenen Web-Clients gekoppelt
-- (`BACKEND_SCHEMA_VERSION`, `npm run sql:check`). Den Nachweis fuer diese
-- Phase fuehrt `verify_account_deletion.sql`.
begin;

do $$ begin
  if not exists (select 1 from public.isihunt_schema_state
                 where singleton = true and schema_version = 72) then
    raise exception 'Phase 2.72 muss vor Phase 2.73 ausgefuehrt werden';
  end if;
  -- Die Funktion laeuft mit den Rechten ihres Eigentuemers (der Rolle, die
  -- diese Migration ausfuehrt). Fehlt ihr das Loeschrecht auf auth.users,
  -- soll die Migration scheitern - nicht spaeter jeder Loeschversuch.
  if not has_table_privilege(current_user, 'auth.users', 'DELETE') then
    raise exception 'Rolle % darf auth.users nicht loeschen', current_user;
  end if;
end $$;

create or replace function public.delete_own_account()
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := auth.uid();
begin
  if uid is null then raise exception 'Anmeldung erforderlich'; end if;

  if exists (select 1 from public.profiles where id = uid and is_admin)
     or exists (select 1 from public.reward_campaigns where created_by = uid)
     or exists (select 1 from public.reward_admin_audit where actor_profile_id = uid) then
    raise exception 'Admin-Konten werden nicht in der App geloescht';
  end if;

  -- Sperrt das Profil gegen gleichzeitige Buchungen: Ein paralleles
  -- `submit_progress_event` wartet auf die Fremdschluesselpruefung und
  -- scheitert danach am geloeschten Profil, statt eine Waise zu erzeugen.
  perform 1 from public.profiles where id = uid for update;

  -- Laufende Duellraeume schliessen wie `leave_duel_room`.
  update public.duel_invitations as i
  set status = 'cancelled', responded_at = now()
  where i.status = 'pending'
    and i.room_code in (
      select r.code
      from public.duel_rooms as r
      where r.expires_at > now()
        and (r.host_profile_id = uid or r.guest_profile_id = uid
             or exists (select 1 from public.duel_room_participants as p
                        where p.room_code = r.code and p.profile_id = uid))
    );

  update public.duel_rooms as r
  set expires_at = least(r.expires_at, now())
  where r.expires_at > now()
    and (r.host_profile_id = uid or r.guest_profile_id = uid
         or exists (select 1 from public.duel_room_participants as p
                    where p.room_code = r.code and p.profile_id = uid));

  update public.duel_match_results as m
  set player_results = (
    select jsonb_agg(
             case when e.entry->>'profileId' = uid::text
                  then jsonb_set(e.entry, '{profileId}', 'null'::jsonb)
                  else e.entry end
             order by e.ord)
    from jsonb_array_elements(m.player_results) with ordinality as e(entry, ord)
  )
  where m.player_results @> jsonb_build_array(jsonb_build_object('profileId', uid::text));

  -- Eingeloeste Codes bleiben verbraucht. `disabled` statt `redeemed`, weil
  -- die Tabellenbedingung fuer `redeemed` einen Einloeser verlangt.
  update public.reward_codes
  set status = 'disabled', redeemed_by = null
  where redeemed_by = uid;
  -- Ein an dieses Konto gebundener, noch offener Code wuerde durch SET NULL
  -- fuer jeden einloesbar.
  update public.reward_codes
  set status = case when status = 'active' then 'disabled' else status end,
      bound_profile_id = null
  where bound_profile_id = uid;

  -- Reihenfolge wegen ON DELETE RESTRICT: Versuche vor Boosts, Boosts vor
  -- Einloesungen.
  delete from public.boost_run_attempts where profile_id = uid;
  delete from public.reward_effect_run_attempts where profile_id = uid;
  delete from public.profile_boosts where profile_id = uid;
  delete from public.profile_run_effect_boosts where profile_id = uid;
  delete from public.reward_redemptions where profile_id = uid; -- samt reward_grants
  delete from public.reward_campaign_accounts where profile_id = uid;
  delete from public.reward_code_attempts where profile_id = uid;

  delete from public.daily_bonus_claims where profile_id = uid;
  delete from public.bot_victory_claims where profile_id = uid;
  delete from public.bot_victory_matches where profile_id = uid;
  delete from public.duel_leaderboard where profile_id = uid;
  delete from public.duel_invitations where inviter_id = uid or invitee_id = uid;
  delete from public.profile_progress_events where profile_id = uid;
  delete from public.profile_progress where profile_id = uid;

  delete from public.scores where player_id = uid;
  -- Anonyme Web-Staende tragen eine eigene ID; nur ein Stand unter der
  -- Konto-ID gehoert sicher diesem Konto. Codes kaskadieren (sync_codes).
  delete from public.saves where id = uid;

  delete from public.profiles where id = uid;
  -- Zuletzt die Anmeldung selbst: Danach ist der Name fuer eine neue
  -- Registrierung frei. Sitzungen und Identitaeten verwaltet Supabase Auth.
  delete from auth.users where id = uid;

  return true;
end;
$$;

revoke execute on function public.delete_own_account() from public, anon;
grant execute on function public.delete_own_account() to authenticated;

commit;
notify pgrst, 'reload schema';
