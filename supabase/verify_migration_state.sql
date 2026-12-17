-- Read-only Nachweis fuer den produktiven Migrationsstand.
-- Erwartet genau eine Zeile mit schema_version = 72.
-- Seit 2026-12-17 belegt die Abfrage auch Phase 2.74 (Web-only-RPCs weg) und
-- 2.75 (Tagesauftraege da, Stern-Pruefung weg): Der Strukturmarker bleibt bei
-- beiden auf 72 und kann sie deshalb nicht selbst nachweisen.

do $$
begin
  if not exists (
    select 1
    from public.isihunt_schema_state
    where singleton = true and schema_version = 72
  ) then
    raise exception 'Erwartet schema_version = 72';
  end if;

  if exists (
    select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.proname in (
        'claim_cloud_profile', 'create_sync_code', 'redeem_sync_code', 'get_save',
        'upsert_save', 'rename_best_score', 'purge_expired_sync_codes',
        'progress_world_star_is_valid'
      )
  ) then
    raise exception 'Phase 2.74/2.75: entfernte Funktionen noch vorhanden';
  end if;

  if (
    select count(distinct p.proname) from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.proname in (
        'daily_mission_fnv1a32', 'daily_mission_selection', 'daily_mission_target',
        'progress_daily_mission_is_valid', 'progress_daily_mission_coins'
      )
  ) <> 5 then
    raise exception 'Phase 2.75: Tagesauftrags-Funktionen fehlen';
  end if;
end;
$$;

select singleton, schema_version, migration_name, applied_at
from public.isihunt_schema_state;

select p.proname as routine_name,
       pg_get_function_identity_arguments(p.oid) as arguments
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname in (
    'submit_progress_event', 'submit_endless_round', 'get_endless_leaderboard', 'claim_daily_bonus',
    'sync_profile_cosmetics', 'start_bot_match', 'claim_bot_victory_bonus',
    'bot_match_retention_count', 'prune_bot_victory_claims', 'run_bonus',
    'daily_mission_selection', 'progress_daily_mission_is_valid', 'submit_duel_result', 'submit_duel_talent_draft',
    'request_duel_rematch', 'create_duel_invitation', 'list_duel_invitations',
    'accept_duel_invitation', 'decline_duel_invitation', 'cancel_duel_invitation',
    'duel_participant_slot', 'duel_result_slot', 'start_duel_talent_draft', 'set_duel_start_time', 'get_duel_room',
    'get_duel_lobby_state', 'duel_invitation_participant_token',
    'leave_duel_room', 'record_duel_leaderboard_match', 'get_duel_leaderboard',
    'redeem_reward_code_internal', 'admin_create_reward_campaign_internal',
    'admin_set_reward_campaign_status_internal', 'admin_create_reward_codes_internal',
    'start_boosted_run_internal', 'abandon_boosted_run_internal', 'finish_boosted_run_internal'
  )
order by routine_name, arguments;
