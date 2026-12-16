-- Phase 2.74: RPCs entfernen, die nur die abgeschaltete Web-Version rief
-- (ADR-0050, Schritt 9 des Web-Rueckbaus).
--
-- ERST EINSPIELEN, WENN DIE WEB-VERSION NACHWEISLICH AUS IST: Pages liefert
-- nur noch `site/` aus (`npm run deploy:check` gruen) und der
-- Abschalt-Service-Worker hat Zeit gehabt, installierte Web-Apps abzuraeumen.
-- Bis dahin galt die Abwaertskompatibilitaet aus ADR-0043.
--
-- Geprueft (Textsuche, 2026-12-16): Keiner der Namen kommt im Swift-Code vor
-- (`native/IsiHuntCore/Sources`, `native/IsiHunt/IsiHunt`); die App nennt
-- ihre RPCs als feste Zeichenketten. Keine andere SQL-Funktion ruft sie auf -
-- `phase_2_32` prueft zwei davon nur einmalig beim Einspielen, die
-- `verify_*.sql`-Abfragen listen vorhandene Signaturen, ohne sie zu
-- verlangen. `claim_cloud_profile` hat die App bewusst nicht uebernommen
-- (AccountFlow.swift).
--
-- `purge_expired_sync_codes` (schema.sql) rief ebenfalls nur der Web-Client
-- "gelegentlich mit auf"; sie war fuer anon freigegeben und loescht nur
-- abgelaufene Codes. Ohne `create_sync_code` entstehen keine neuen mehr.
--
-- Bewusst NICHT entfernt:
-- - Die Tabellen `saves` und `sync_codes` samt Daten. Ob sie weg koennen,
--   ist eine eigene Entscheidung; `delete_own_account` raeumt `saves` weiter.
-- - Die Admin-Funktionen (`get_admin_dashboard`, `admin_boost_user`,
--   `admin_reset_user`): Die App bekommt einen eigenen Admin-Bildschirm (E4).
-- - Die Edge-Funktion `boosted-run`: Bonusrunden aus Belohnungscodes laufen
--   bisher nur ueber sie (ADR-0049).
-- - Anonyme Zugriffsregeln: Welche davon nur Web-Gaeste bedienten, ist
--   ungeprueft (WEB_AUSBAU_PLAN.md, Abschnitt 5).
--
-- Alle Ueberladungen je Name werden entfernt, nicht eine geratene Signatur:
-- Mehrere Phasen haben Parameter ergaenzt, und `drop function` mit falscher
-- Signatur liefe still ins Leere. Der Migrationsmarker bleibt bei 72.

begin;

do $$
declare
  ziel regprocedure;
begin
  for ziel in
    select p.oid::regprocedure
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.proname in (
        'claim_cloud_profile',
        'create_sync_code',
        'redeem_sync_code',
        'get_save',
        'upsert_save',
        'rename_best_score',
        'purge_expired_sync_codes'
      )
  loop
    execute format('drop function %s', ziel);
    raise notice 'entfernt: %', ziel;
  end loop;
end;
$$;

commit;
