-- Phase 2.77: Altfreigaben fuer `anon` (ohne Anmeldung) entziehen
-- (ADR-0050, offener Punkt aus WEB_AUSBAU_PLAN.md Abschnitt 5).
--
-- Bestandsaufnahme am 2026-12-17 mit `verify_anon_access.sql` gegen den
-- echten Server: anon hatte keine Tabellenrechte, aber 21 Funktionen und
-- zwei Realtime-Regeln. Die Online-Duelle standen anon offen, weil das Web
-- Gaeste ohne Konto kannte. Die App gibt es ohne Konto nicht (ADR-0026,
-- AccountFlow), ihre Duellaufrufe laufen ueber die Sitzung des Kontos
-- (SupabaseAccountBackend.makeDuelBackend).
--
-- Bewusst offen fuer anon bleiben:
-- - `get_public_leaderboard`, `get_endless_leaderboard`,
--   `get_duel_leaderboard`: nur lesend. Die App liest sie ueber
--   `publicRest`, das ohne Sitzung (abgelaufen, offline erneuert) mit dem
--   Projektschluessel fragt - ein Entzug liesse die Rangliste dann leer.
-- - `get_server_time`: verraet nichts.
--
-- Warum nicht nur `revoke ... from anon`: Supabase gibt neuen Funktionen
-- anon ausdruecklich frei, aeltere Phasen haben sie teils nur ueber PUBLIC
-- freigegeben. Entzogen wird deshalb PUBLIC und anon; wer vorher als
-- `authenticated` ausfuehren durfte, bekommt das ausdruecklich zurueck. So
-- aendert sich fuer angemeldete Konten nichts.
--
-- Alle Ueberladungen je Name (z. B. zwei Fassungen von `create_duel_room`).
-- Der Strukturmarker bleibt bei 72. Unabhaengig von 2.76.

begin;

do $$
declare
  ziel record;
  durfte_angemeldet boolean;
begin
  for ziel in
    select p.oid, p.oid::regprocedure as signatur
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.proname in (
        -- Online-Duell (nur angemeldet)
        'create_duel_room', 'join_duel_room', 'get_duel_room', 'leave_duel_room',
        'mark_duel_ready', 'set_duel_start_time', 'start_duel_talent_draft',
        'submit_duel_talent_draft', 'submit_duel_result', 'request_duel_rematch',
        'duel_channel_is_authorized',
        -- Aufraeumen: loescht nur Abgelaufenes, gehoert trotzdem nicht offen
        'purge_expired_duel_rooms',
        -- Hilfsfunktionen, laut ihren Migrationen nur fuer authenticated
        'balance_config', 'balance_config_score_capped', 'save_version',
        'daily_key_is_plausible'
      )
  loop
    durfte_angemeldet := has_function_privilege('authenticated', ziel.oid, 'EXECUTE');
    execute format('revoke execute on function %s from public, anon', ziel.signatur);
    if durfte_angemeldet then
      execute format('grant execute on function %s to authenticated', ziel.signatur);
    end if;
    raise notice 'anon entzogen: % (authenticated: %)', ziel.signatur, durfte_angemeldet;
  end loop;
end;
$$;

-- Der Duellkanal braucht eine Teilnehmer-Pruefung ueber
-- `duel_channel_is_authorized`; ohne anon-Recht darauf liefe die Regel fuer
-- anon ohnehin ins Leere. Deshalb die Regeln selbst auf angemeldete Konten
-- beschraenken.
alter policy "Duell-Raum-Teilnehmer duerfen den Kanal nutzen"
  on "realtime"."messages" to authenticated;
alter policy "Duell-Raum-Teilnehmer duerfen im Kanal senden"
  on "realtime"."messages" to authenticated;

-- Selbstpruefung: bricht die ganze Transaktion ab, wenn etwas nicht stimmt.
do $$
declare
  offen text;
begin
  select string_agg(p.oid::regprocedure::text, ', ') into offen
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public'
    and has_function_privilege('anon', p.oid, 'EXECUTE')
    and p.proname not in (
      'get_public_leaderboard', 'get_endless_leaderboard', 'get_duel_leaderboard',
      'get_server_time',
      -- Phase 2.76 (Tagesbestenliste) gibt ihre Lesefunktion wie die
      -- Allzeitliste frei; sie darf vor oder nach dieser Phase kommen.
      'get_daily_leaderboard'
    );
  if offen is not null then
    raise exception 'anon darf noch ausfuehren: %', offen;
  end if;

  if exists (
    select 1 from pg_policies
    where schemaname = 'realtime'
      and policyname like 'Duell-Raum-Teilnehmer%'
      and roles && array['anon', 'public']::name[]
  ) then
    raise exception 'Realtime-Regel gilt noch fuer anon';
  end if;

  if not has_function_privilege('authenticated', 'public.duel_channel_is_authorized(text)', 'EXECUTE') then
    raise exception 'authenticated hat das Recht auf duel_channel_is_authorized verloren';
  end if;
end;
$$;

commit;
notify pgrst, 'reload schema';
