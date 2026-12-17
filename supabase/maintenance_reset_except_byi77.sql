-- ACHTUNG: DESTRUKTIV. Niemals automatisch deployen.
--
-- Setzt den Server fuer einen Neustart der Testphase zurueck:
--   * loescht alle Spielerkonten ausser dem einzigen Admin-Konto samt allen Zeilen
--     mit Nutzerbezug (gleiche Tabellen und Reihenfolge wie
--     `delete_own_account`, phase_2_73),
--   * leert Bestenliste, Duelle, Laufbelege, Tagesboni und Bot-Siege fuer alle,
--   * setzt den Spielstand des Admins auf einen frischen Stand zurueck (gleicher
--     Aufbau wie bei der Registrierung, phase_2_34, Version ueber
--     `save_version()`, damit das Skript nicht wieder veraltet).
--
-- Bleibt erhalten: das Admin-Profil (Name, is_admin), Kampagnen, Codes,
-- Kosmetik-Katalog, Admin-Protokoll (Kampagnen und Protokoll frueherer
-- Admin-Konten werden auf den Admin umgeschrieben), Strukturmarker sowie die eigenen
-- Belohnungen des Admins (Einloesungen, Boosts), weil sie zu seinen
-- Admin-Tests gehoeren und nicht zum Spielfortschritt.
--
-- Der Dateiname nennt noch `byi77` (Git-Name des Nutzers); das Admin-Konto
-- heisst in der App anders. Deshalb waehlt das Skript das Konto ueber
-- `is_admin` und verlangt genau eines - bei zwei Admins weiss es nicht,
-- welches bleiben soll.
--
-- Stand: 2026-12-17, Schema 72 (mit oder ohne 2.74/2.75).

begin;

do $$
declare
  admin_id uuid;
  admin_name text;
  admin_count integer;
begin
  select count(*) into admin_count from public.profiles where is_admin;
  if admin_count <> 1 then
    raise exception 'Erwartet genau ein Admin-Profil, gefunden: %', admin_count;
  end if;

  select id, player_name into admin_id, admin_name
  from public.profiles
  where is_admin;

  -- Kampagnen und Protokoll verweisen ohne Kaskade auf ihren Ersteller und
  -- wuerden das Loeschen frueherer Admin-Konten blockieren. Entscheidung des
  -- Nutzers (2026-12-17): umschreiben statt mitloeschen - Codes und Verlauf
  -- bleiben, nur der genannte Ersteller wird zum verbliebenen Admin.
  update public.reward_campaigns
  set created_by = admin_id
  where created_by <> admin_id;
  update public.reward_admin_audit
  set actor_profile_id = admin_id
  where actor_profile_id <> admin_id;

  -- Eingeloeste Codes bleiben verbraucht. `disabled` statt `redeemed`, weil
  -- die Tabellenbedingung fuer `redeemed` einen Einloeser verlangt und das
  -- Loeschen des Profils ihn auf null setzt.
  update public.reward_codes
  set status = 'disabled', redeemed_by = null
  where redeemed_by is not null and redeemed_by <> admin_id;
  -- Ein an ein geloeschtes Konto gebundener offener Code waere sonst fuer
  -- jeden einloesbar.
  update public.reward_codes
  set status = case when status = 'active' then 'disabled' else status end,
      bound_profile_id = null
  where bound_profile_id is not null and bound_profile_id <> admin_id;

  -- Reihenfolge wegen ON DELETE RESTRICT: Versuche vor Boosts, Boosts vor
  -- Einloesungen.
  delete from public.boost_run_attempts where profile_id <> admin_id;
  delete from public.reward_effect_run_attempts where profile_id <> admin_id;
  delete from public.profile_boosts where profile_id <> admin_id;
  delete from public.profile_run_effect_boosts where profile_id <> admin_id;
  delete from public.reward_redemptions where profile_id <> admin_id; -- samt reward_grants
  delete from public.reward_campaign_accounts where profile_id <> admin_id;
  delete from public.reward_code_attempts where profile_id <> admin_id;

  -- Spielfortschritt aller Konten, auch des Admins: Ein stehengebliebener
  -- Tagesbonus oder Bot-Sieg wuerde den frischen Stand am selben Tag sperren.
  delete from public.daily_bonus_claims;
  delete from public.bot_victory_claims;
  delete from public.bot_victory_matches;
  delete from public.duel_invitations;
  delete from public.duel_rooms; -- samt duel_room_participants
  delete from public.duel_match_results;
  delete from public.duel_leaderboard;
  -- Leert auch die Tagesbestenliste (Phase 2.76): Sie hat keine eigene
  -- Tabelle, sondern liest die Laufbelege.
  delete from public.profile_progress_events;
  delete from public.scores;
  delete from public.saves; -- samt sync_codes; Web-Staende gibt es seit ADR-0050 nicht mehr

  delete from public.profile_progress where profile_id <> admin_id;
  delete from public.profiles where id <> admin_id;
  delete from auth.users where id <> admin_id;

  insert into public.profile_progress (profile_id, data, total_xp, updated_at)
  values (
    admin_id,
    jsonb_build_object(
      'version', public.save_version(), 'level', 1, 'xp', 0,
      'talentPoints', 0, 'coins', 0, 'talents', '{}'::jsonb,
      'bestScore', 0, 'bestScoreRecordedAt', null, 'bestCombo', 0,
      'totalScore', 0, 'totalRuns', 0, 'totalPlayTimeMs', 0,
      'totalCoinsEarned', 0, 'coinsSpent', 0,
      'lastLoginBonusKey', null, 'lastDailyKey', null,
      'dailyBestScore', 0, 'totalDailyRuns', 0,
      'pendingDailyKey', null, 'pendingDailyEventId', null,
      'pendingDailyCoins', 0, 'pendingDailyScore', 0,
      'collected', jsonb_build_object(
        'poor', 0, 'common', 0, 'uncommon', 0,
        'rare', 0, 'epic', 0, 'legendary', 0
      ),
      'unlockedAchievements', '[]'::jsonb, 'lastWorldId', 'silberhain',
      'ownedShipShapes', jsonb_build_array('arrow'),
      'ownedShipColors', jsonb_build_array('world'),
      'ownedShipAuras', jsonb_build_array('none'),
      'shipShape', 'arrow', 'shipColor', 'world', 'shipAura', 'none',
      'newCosmeticIds', '[]'::jsonb, 'lastPurchasedCosmetic', null,
      'soundEnabled', true, 'hapticsEnabled', true,
      'playerName', admin_name, 'pendingPlayerName', null
    ),
    0,
    now()
  )
  on conflict (profile_id) do update
  set data = excluded.data, total_xp = 0, updated_at = now();
end;
$$;

commit;
notify pgrst, 'reload schema';

-- Nachweis (read-only): erwartet 1 Profil, 1 Spielstand auf Level 1, 0 sonst.
select
  (select count(*) from public.profiles) as profiles,
  (select count(*) from auth.users) as auth_users,
  (select count(*) from public.profile_progress) as progress,
  (select data->>'level' from public.profile_progress limit 1) as admin_level,
  (select count(*) from public.scores) as scores,
  (select count(*) from public.duel_leaderboard) as duel_leaderboard,
  (select count(*) from public.profile_progress_events) as progress_events,
  (select count(*) from public.saves) as saves;
