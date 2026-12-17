-- Phase 2.79: Duell-Einladung per Push (DUELL_PUSH_PLAN.md mit den
-- Entscheidungen des Nutzers vom 17.12.2026).
--
-- Was neu ist:
--   * Duell-Liste (`duel_list_members`): Nur wer einmal "Ja" gesagt hat,
--     bekommt Push-Einladungen und wird bei der Zufallssuche gezogen. Eine
--     fehlende Zeile heisst "nie gefragt" - dann zeigt die App einmal die
--     Karte.
--   * Geraete-Tokens (`duel_push_devices`) mit Umgebung je Token: Ein
--     Sandbox-Token an den Produktionsserver liefert `BadDeviceToken`, die
--     Edge-Funktion waehlt den Server deshalb je Token. Die Zeitzone kommt
--     vom Geraet und entscheidet Nachtruhe und Tagesgrenze.
--   * Push-Einladungen (`duel_push_invitations`): Eine Push-Einladung IST
--     eine normale `duel_invitations`-Zeile aus `create_duel_invitation`
--     (Phase 2.55: Raum, Sperren, Kapazitaet bleiben in einer Hand), nur mit
--     einer Frist von `answerWindowSeconds` statt 90 s. Annehmen und Ablehnen
--     laufen ueber die bestehenden `accept_duel_invitation` (2.65,
--     idempotent) und `decline_duel_invitation` (2.39). Die Frist gilt damit
--     serverseitig: `accept_duel_invitation` prueft `expires_at` gegen die
--     Serveruhr; die Uhr des Geraets kommt nirgends vor.
--   * Limits: Gezaehlt wird in `duel_push_invitations` je Kalendertag des
--     Empfaengers (`recipient_day`). Ein eigener Zaehler muesste zuruecksetzen
--     und koennte von der Wahrheit abweichen; die Zeilen sind die Wahrheit.
--     Sie haengen bewusst nicht per Kaskade an `duel_invitations`: Raeumt
--     jemand alte Raeume (`purge_expired_duel_rooms`), duerfen die
--     Tageslimits nicht mitverschwinden.
--   * Waehrend der Frist kann der Herausforderer nicht zuruecknehmen:
--     `cancel_duel_invitation` lehnt fuer eine laufende Push-Einladung ab
--     ("Die Einladung laeuft noch"). Ablehnen durch den Eingeladenen bleibt
--     moeglich - das ist kein Stornieren.
--
-- Nachtruhe: 22 bis 8 Uhr in der Zeitzone des zuletzt gemeldeten Geraets
-- des Empfaengers. Ohne Zeitzone gilt Europe/Berlin: Die Tagesbestenliste
-- rechnet schon in Berlin (Phase 2.76), die App spricht Deutsch. UTC laege
-- fuer die meisten Spieler eine bis zwei Stunden daneben.
--
-- Versand: Nicht aus der Datenbank (kein pg_net, kein Cron). Die App des
-- Herausforderers ruft nach der Einladung die Edge-Funktion `duel-push`
-- mit ihrer Sitzung. Die Funktion prueft mit `claim_duel_push_delivery`
-- (nur service_role), ob die Einladung diesem Herausforderer gehoert, noch
-- offen ist und noch nicht verschickt wurde - hoechstens ein Versand je
-- Einladung, auch bei Wiederholung. Begruendung im Kopf der Funktion.
--
-- Rechte: anon bekommt nichts (Phase 2.77). Tabellen nur ueber Funktionen.
-- Konto loeschen: `profiles` kaskadiert auf alle drei Tabellen;
-- `delete_own_account` (2.73) loescht `duel_invitations` ausdruecklich, die
-- Push-Zeilen verlieren dabei nur ihren Verweis und gehen mit dem Profil.
--
-- Die Zahlen stehen ein zweites Mal in `DuelPushConfig.swift`;
-- `npm run sql:check` vergleicht beide. Der Strukturmarker bleibt bei 72.
-- Setzt Phase 2.55 (create_duel_invitation), 2.65 (accept) und 2.39
-- (decline/cancel) voraus, unabhaengig von 2.73 bis 2.78.

begin;

do $$
begin
  if not exists (
    select 1 from public.isihunt_schema_state
    where singleton = true and schema_version = 72
  ) then
    raise exception 'Phase 2.72 muss vor Phase 2.79 ausgefuehrt werden';
  end if;
  if to_regprocedure('public.create_duel_invitation(text, text)') is null then
    raise exception 'Phase 2.55 (create_duel_invitation) fehlt';
  end if;
  if to_regprocedure('public.accept_duel_invitation(uuid)') is null then
    raise exception 'Phase 2.65 (accept_duel_invitation) fehlt';
  end if;
  if to_regprocedure('public.cancel_duel_invitation(uuid)') is null
     or to_regprocedure('public.decline_duel_invitation(uuid)') is null then
    raise exception 'Phase 2.39 (decline/cancel_duel_invitation) fehlt';
  end if;
end;
$$;

-- Die eine Stelle fuer die Zahlen auf dem Server.
create or replace function public.duel_push_settings()
returns jsonb
language sql
immutable
as $$
  select '{
    "answerWindowSeconds": 30,
    "maxInvitesPerRecipientPerDay": 6,
    "maxInvitesPerChallengerPerDay": 2,
    "quietStartHour": 22,
    "quietEndHour": 8,
    "fallbackTimeZone": "Europe/Berlin",
    "maxDevicesPerAccount": 5
  }'::jsonb
$$;

revoke execute on function public.duel_push_settings() from public, anon, authenticated;

-- Tabellen ------------------------------------------------------------------

create table if not exists public.duel_list_members (
  profile_id  uuid primary key references public.profiles (id) on delete cascade,
  opted_in    boolean not null,
  answered_at timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create index if not exists duel_list_members_opted_in_idx
  on public.duel_list_members (profile_id) where opted_in;

create table if not exists public.duel_push_devices (
  token           text primary key check (token ~ '^[0-9a-f]{64,200}$'),
  profile_id      uuid not null references public.profiles (id) on delete cascade,
  environment     text not null check (environment in ('sandbox', 'production')),
  time_zone       text,
  app_version     text check (app_version is null or char_length(app_version) <= 32),
  created_at      timestamptz not null default now(),
  last_seen_at    timestamptz not null default now(),
  disabled_at     timestamptz,
  disabled_reason text
);

create index if not exists duel_push_devices_active_idx
  on public.duel_push_devices (profile_id, last_seen_at desc) where disabled_at is null;

create table if not exists public.duel_push_invitations (
  id                  uuid primary key default gen_random_uuid(),
  invitation_id       uuid unique references public.duel_invitations (id) on delete set null,
  inviter_id          uuid not null references public.profiles (id) on delete cascade,
  invitee_id          uuid not null references public.profiles (id) on delete cascade,
  mode                text not null check (mode in ('random', 'targeted')),
  search_id           uuid,
  recipient_day       date not null,
  created_at          timestamptz not null default now(),
  expires_at          timestamptz not null,
  status              text not null default 'pending'
    check (status in ('pending', 'accepted', 'declined', 'expired', 'cancelled')),
  settled_at          timestamptz,
  delivery_claimed_at timestamptz,
  delivered_devices   integer,
  delivery_result     jsonb,
  constraint duel_push_invitations_search_matches_mode
    check ((mode = 'random') = (search_id is not null)),
  constraint duel_push_invitations_distinct_players check (inviter_id <> invitee_id)
);

create index if not exists duel_push_invitations_invitee_day_idx
  on public.duel_push_invitations (invitee_id, recipient_day);
create index if not exists duel_push_invitations_pair_day_idx
  on public.duel_push_invitations (inviter_id, invitee_id, recipient_day);
create index if not exists duel_push_invitations_search_idx
  on public.duel_push_invitations (inviter_id, search_id) where search_id is not null;

alter table public.duel_list_members enable row level security;
alter table public.duel_push_devices enable row level security;
alter table public.duel_push_invitations enable row level security;
-- Supabase gibt neuen Tabellen anon und authenticated per Voreinstellung
-- frei; gelesen und geschrieben wird hier nur ueber die Funktionen.
revoke all on public.duel_list_members from public, anon, authenticated;
revoke all on public.duel_push_devices from public, anon, authenticated;
revoke all on public.duel_push_invitations from public, anon, authenticated;

-- Interne Regeln -------------------------------------------------------------

-- Zeitzone des Empfaengers: die des zuletzt gesehenen aktiven Geraets.
create or replace function public.duel_push_time_zone(p_profile_id uuid)
returns text
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    (select d.time_zone
     from public.duel_push_devices as d
     where d.profile_id = p_profile_id and d.disabled_at is null and d.time_zone is not null
     order by d.last_seen_at desc
     limit 1),
    public.duel_push_settings()->>'fallbackTimeZone'
  )
$$;

-- Nachtruhe, auch ueber Mitternacht (22 bis 8 Uhr).
create or replace function public.duel_push_is_quiet(p_zone text, p_at timestamptz)
returns boolean
language plpgsql
stable
set search_path = public
as $$
declare
  settings jsonb := public.duel_push_settings();
  local_hour integer := extract(hour from (p_at at time zone p_zone))::integer;
  quiet_start integer := (settings->>'quietStartHour')::integer;
  quiet_end integer := (settings->>'quietEndHour')::integer;
begin
  if quiet_start <= quiet_end then
    return local_hour >= quiet_start and local_hour < quiet_end;
  end if;
  return local_hour >= quiet_start or local_hour < quiet_end;
end;
$$;

-- Warum jemand gerade keine Push-Einladung bekommt; NULL = er darf.
-- Dieselbe Reihenfolge und dieselben Kennungen wie
-- `DuelPushRules.blockReason` in der App.
create or replace function public.duel_push_block_reason(
  p_inviter_id uuid,
  p_invitee_id uuid,
  p_at timestamptz
)
returns text
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  settings jsonb := public.duel_push_settings();
  zone text;
  local_day date;
begin
  if not exists (
    select 1 from public.duel_list_members as m
    where m.profile_id = p_invitee_id and m.opted_in
  ) then
    return 'not_listed';
  end if;
  if not exists (
    select 1 from public.duel_push_devices as d
    where d.profile_id = p_invitee_id and d.disabled_at is null
  ) then
    return 'no_device';
  end if;
  zone := public.duel_push_time_zone(p_invitee_id);
  if public.duel_push_is_quiet(zone, p_at) then return 'quiet_hours'; end if;
  local_day := (p_at at time zone zone)::date;
  if (select count(*) from public.duel_push_invitations as pi
      where pi.invitee_id = p_invitee_id and pi.recipient_day = local_day)
     >= (settings->>'maxInvitesPerRecipientPerDay')::integer then
    return 'recipient_limit';
  end if;
  if (select count(*) from public.duel_push_invitations as pi
      where pi.invitee_id = p_invitee_id and pi.inviter_id = p_inviter_id
        and pi.recipient_day = local_day)
     >= (settings->>'maxInvitesPerChallengerPerDay')::integer then
    return 'challenger_limit';
  end if;
  return null;
end;
$$;

-- Legt die Einladung ueber `create_duel_invitation` an und kuerzt ihre Frist.
-- Der Aufrufer muss die Empfaengerzeile in `duel_list_members` gesperrt
-- haben, damit zwei Herausforderer ein Tageslimit nicht gleichzeitig
-- unterlaufen.
create or replace function public.create_duel_push_invitation_internal(
  p_inviter_id uuid,
  p_invitee_id uuid,
  p_world_id text,
  p_mode text,
  p_search_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  settings jsonb := public.duel_push_settings();
  invitee_name text;
  created jsonb;
  new_invitation_id uuid;
  push_expires_at timestamptz := now() + make_interval(secs => (settings->>'answerWindowSeconds')::integer);
  zone text := public.duel_push_time_zone(p_invitee_id);
begin
  if p_inviter_id is distinct from auth.uid() then raise exception 'Anmeldung erforderlich'; end if;
  select p.player_name into invitee_name from public.profiles as p where p.id = p_invitee_id;
  if invitee_name is null or invitee_name = '' then raise exception 'Spieler nicht gefunden'; end if;

  created := public.create_duel_invitation(p_world_id, invitee_name);
  -- Ohne eigenen, frischen Raum kaeme der Herausforderer nach der Annahme
  -- nicht hinein (create_duel_invitation haengt sonst an einen offenen Raum
  -- an und liefert kein Token). Dann lieber gar nicht einladen.
  if coalesce(created->>'participantToken', '') = '' then
    raise exception 'Du bist bereits in einem aktiven Duell';
  end if;
  new_invitation_id := (created->>'invitationId')::uuid;

  update public.duel_invitations
  set expires_at = push_expires_at
  where id = new_invitation_id;

  insert into public.duel_push_invitations (
    invitation_id, inviter_id, invitee_id, mode, search_id, recipient_day, expires_at
  ) values (
    new_invitation_id, p_inviter_id, p_invitee_id, p_mode, p_search_id,
    (now() at time zone zone)::date, push_expires_at
  );

  return created || jsonb_build_object(
    'expiresAt', push_expires_at,
    'expiresAtMs', floor(extract(epoch from push_expires_at) * 1000),
    'serverNowMs', floor(extract(epoch from clock_timestamp()) * 1000),
    'inviteeName', invitee_name,
    'mode', p_mode
  );
end;
$$;

revoke execute on function public.duel_push_time_zone(uuid) from public, anon, authenticated;
revoke execute on function public.duel_push_is_quiet(text, timestamptz) from public, anon, authenticated;
revoke execute on function public.duel_push_block_reason(uuid, uuid, timestamptz)
  from public, anon, authenticated;
revoke execute on function public.create_duel_push_invitation_internal(uuid, uuid, text, text, uuid)
  from public, anon, authenticated;

-- Duell-Liste ----------------------------------------------------------------

create or replace function public.get_duel_list_membership()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  uid uuid := auth.uid();
  listed boolean;
begin
  if uid is null then raise exception 'Anmeldung erforderlich'; end if;
  select m.opted_in into listed from public.duel_list_members as m where m.profile_id = uid;
  return jsonb_build_object('answered', listed is not null, 'optedIn', coalesce(listed, false));
end;
$$;

create or replace function public.set_duel_list_membership(p_opted_in boolean)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := auth.uid();
begin
  if uid is null then raise exception 'Anmeldung erforderlich'; end if;
  if p_opted_in is null then raise exception 'Ungueltige Auswahl'; end if;
  insert into public.duel_list_members (profile_id, opted_in)
  values (uid, p_opted_in)
  on conflict (profile_id) do update
    set opted_in = excluded.opted_in, updated_at = now();
  return jsonb_build_object('answered', true, 'optedIn', p_opted_in);
end;
$$;

-- Geraete ---------------------------------------------------------------------

-- Bei jedem Start nach der Anmeldung (Apple: Tokens nicht zwischenspeichern,
-- sie wechseln). Ein Token gehoert dem zuletzt angemeldeten Konto.
create or replace function public.register_duel_push_device(
  p_token text,
  p_environment text,
  p_app_version text,
  p_time_zone text
)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := auth.uid();
  settings jsonb := public.duel_push_settings();
  zone text;
begin
  if uid is null then raise exception 'Anmeldung erforderlich'; end if;
  if p_token is null or p_token !~ '^[0-9a-f]{64,200}$' then
    raise exception 'Ungueltiges Geraete-Token';
  end if;
  if p_environment is null or p_environment not in ('sandbox', 'production') then
    raise exception 'Ungueltige Push-Umgebung';
  end if;
  -- Nur bekannte Zonen: `at time zone` mit einer fremden Kennung bricht ab.
  select z.name into zone from pg_timezone_names as z where z.name = p_time_zone limit 1;

  insert into public.duel_push_devices (token, profile_id, environment, time_zone, app_version)
  values (p_token, uid, p_environment, zone, left(p_app_version, 32))
  on conflict (token) do update
    set profile_id = excluded.profile_id,
        environment = excluded.environment,
        time_zone = excluded.time_zone,
        app_version = excluded.app_version,
        last_seen_at = now(),
        disabled_at = null,
        disabled_reason = null;

  delete from public.duel_push_devices as d
  where d.profile_id = uid
    and d.token in (
      select d2.token from public.duel_push_devices as d2
      where d2.profile_id = uid
      order by d2.last_seen_at desc
      offset (settings->>'maxDevicesPerAccount')::integer
    );
  return true;
end;
$$;

-- Vor dem Abmelden. Wiederholbar; ein fremdes Token bleibt unberuehrt.
create or replace function public.unregister_duel_push_device(p_token text)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := auth.uid();
begin
  if uid is null then raise exception 'Anmeldung erforderlich'; end if;
  delete from public.duel_push_devices where token = p_token and profile_id = uid;
  return true;
end;
$$;

-- Einladen ---------------------------------------------------------------------

-- Zufallsgegner aus der Duell-Liste. `p_search_id` haelt eine Suche
-- zusammen: Wer in ihr schon eingeladen war, kommt nicht noch einmal dran.
create or replace function public.invite_random_duel_opponent(
  p_world_id text,
  p_search_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := auth.uid();
  candidate uuid;
begin
  if uid is null then raise exception 'Anmeldung erforderlich'; end if;
  if p_search_id is null then raise exception 'Ungueltige Suche'; end if;

  -- SKIP LOCKED: Wen ein anderer Herausforderer gerade einlaedt, ueberspringt
  -- die Suche, statt auf ihn zu warten.
  select m.profile_id into candidate
  from public.duel_list_members as m
  join public.profiles as p on p.id = m.profile_id
  where m.opted_in
    and m.profile_id <> uid
    and p.player_name <> ''
    and public.duel_push_block_reason(uid, m.profile_id, now()) is null
    and not exists (
      select 1 from public.duel_push_invitations as pi
      where pi.inviter_id = uid and pi.search_id = p_search_id and pi.invitee_id = m.profile_id
    )
    and not exists (
      select 1 from public.duel_invitations as i
      where i.invitee_id = m.profile_id and i.status = 'pending' and i.expires_at > now()
    )
    and not exists (
      select 1 from public.duel_room_participants as rp
      join public.duel_rooms as r on r.code = rp.room_code
      where rp.profile_id = m.profile_id and r.expires_at > now()
    )
    and not exists (
      select 1 from public.duel_rooms as r
      where r.expires_at > now()
        and (r.host_profile_id = m.profile_id or r.guest_profile_id = m.profile_id)
    )
  order by random()
  limit 1
  for update of m skip locked;

  if candidate is null then
    raise exception 'Gerade ist niemand aus der Duell-Liste erreichbar';
  end if;
  return public.create_duel_push_invitation_internal(uid, candidate, p_world_id, 'random', p_search_id);
end;
$$;

-- Gezielt per Name, wenn der Spieler nicht in der Lobby steht. Jeder Grund,
-- nicht zu pushen (nicht in der Liste, kein Geraet, Nachtruhe, Limit), ergibt
-- dieselbe Meldung - der Herausforderer erfaehrt nicht, welcher es war.
create or replace function public.invite_duel_player_by_push(
  p_world_id text,
  p_target_player_name text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := auth.uid();
  target_id uuid;
  target_name text := public.normalize_player_name(p_target_player_name);
begin
  if uid is null then raise exception 'Anmeldung erforderlich'; end if;
  if target_name = '' then raise exception 'Ungueltiger Spielername'; end if;

  select p.id into target_id
  from public.profiles as p
  where lower(p.player_name) = lower(target_name) and p.player_name <> '';
  if target_id is null then raise exception 'Spieler nicht gefunden'; end if;
  if target_id = uid then raise exception 'Du kannst dich nicht selbst einladen'; end if;

  perform 1 from public.duel_list_members as m where m.profile_id = target_id for update;
  if public.duel_push_block_reason(uid, target_id, now()) is not null then
    raise exception 'Spieler ist gerade nicht erreichbar';
  end if;
  return public.create_duel_push_invitation_internal(uid, target_id, p_world_id, 'targeted', null);
end;
$$;

-- Stand fuer den wartenden Herausforderer. Rechnet die Frist ab: Ist sie um
-- und die Einladung noch offen, wird sie hier `expired` und ihr leerer Raum
-- geschlossen. Die Zeilensperre ist dieselbe wie in
-- `accept_duel_invitation` - eine Annahme in letzter Sekunde und dieses
-- Abrechnen koennen sich nicht ueberholen.
create or replace function public.get_duel_push_invitation(p_invitation_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := auth.uid();
  push_row record;
  invitation record;
  final_status text;
  invitee_name text;
begin
  if uid is null then raise exception 'Anmeldung erforderlich'; end if;

  select * into push_row
  from public.duel_push_invitations as pi
  where pi.invitation_id = p_invitation_id and pi.inviter_id = uid
  for update;
  if push_row is null then raise exception 'Einladung nicht gefunden'; end if;

  select * into invitation
  from public.duel_invitations as i
  where i.id = p_invitation_id
  for update;

  if invitation is null then
    final_status := case when push_row.status = 'pending' then 'expired' else push_row.status end;
  elsif invitation.status = 'pending' and invitation.expires_at <= clock_timestamp() then
    update public.duel_invitations
    set status = 'expired', responded_at = now()
    where id = invitation.id;
    -- Wie `decline_duel_invitation`: ein invite-only-Raum ohne Gast und
    -- ohne weitere offene Einladung wird geschlossen.
    update public.duel_rooms as r
    set expires_at = least(r.expires_at, now())
    where r.code = invitation.room_code and r.invite_only
      and not exists (
        select 1 from public.duel_invitations as other
        where other.room_code = r.code and other.status = 'pending'
          and other.expires_at > now()
      )
      and not exists (
        select 1 from public.duel_room_participants as p
        where p.room_code = r.code and p.player_index > 0
      );
    final_status := 'expired';
  else
    final_status := invitation.status;
  end if;

  if final_status <> 'pending' and push_row.settled_at is null then
    update public.duel_push_invitations
    set status = final_status, settled_at = now()
    where id = push_row.id;
  end if;

  select p.player_name into invitee_name from public.profiles as p where p.id = push_row.invitee_id;
  return jsonb_build_object(
    'status', final_status,
    'inviteeName', coalesce(invitee_name, ''),
    'expiresAtMs', floor(extract(epoch from push_row.expires_at) * 1000),
    'serverNowMs', floor(extract(epoch from clock_timestamp()) * 1000)
  );
end;
$$;

-- Wie Phase 2.39, aber eine laufende Push-Einladung bleibt bis zum
-- Fristende stehen (Vorgabe des Nutzers: kein Stornieren durch den
-- Herausforderer).
create or replace function public.cancel_duel_invitation(p_invitation_id uuid)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := auth.uid();
  invitation_room_code text;
  invitation_expires_at timestamptz;
begin
  if uid is null then raise exception 'Anmeldung erforderlich'; end if;

  select i.room_code, i.expires_at into invitation_room_code, invitation_expires_at
  from public.duel_invitations as i
  where id = p_invitation_id and inviter_id = uid and status = 'pending'
  for update;
  if invitation_room_code is null then return false; end if;

  if invitation_expires_at > now() and exists (
    select 1 from public.duel_push_invitations as pi where pi.invitation_id = p_invitation_id
  ) then
    raise exception 'Die Einladung laeuft noch';
  end if;

  update public.duel_invitations
  set status = 'cancelled', responded_at = now()
  where id = p_invitation_id;
  update public.duel_rooms as r
  set expires_at = least(r.expires_at, now())
  where r.code = invitation_room_code and r.invite_only
    and not exists (
      select 1 from public.duel_invitations as other
      where other.room_code = r.code and other.status = 'pending'
        and other.expires_at > now()
    )
    and not exists (
      select 1 from public.duel_room_participants as p
      where p.room_code = r.code and p.player_index > 0
    );
  return true;
end;
$$;

revoke execute on function public.get_duel_list_membership() from public, anon;
revoke execute on function public.set_duel_list_membership(boolean) from public, anon;
revoke execute on function public.register_duel_push_device(text, text, text, text) from public, anon;
revoke execute on function public.unregister_duel_push_device(text) from public, anon;
revoke execute on function public.invite_random_duel_opponent(text, uuid) from public, anon;
revoke execute on function public.invite_duel_player_by_push(text, text) from public, anon;
revoke execute on function public.get_duel_push_invitation(uuid) from public, anon;
revoke execute on function public.cancel_duel_invitation(uuid) from public, anon;
grant execute on function public.get_duel_list_membership() to authenticated;
grant execute on function public.set_duel_list_membership(boolean) to authenticated;
grant execute on function public.register_duel_push_device(text, text, text, text) to authenticated;
grant execute on function public.unregister_duel_push_device(text) to authenticated;
grant execute on function public.invite_random_duel_opponent(text, uuid) to authenticated;
grant execute on function public.invite_duel_player_by_push(text, text) to authenticated;
grant execute on function public.get_duel_push_invitation(uuid) to authenticated;
grant execute on function public.cancel_duel_invitation(uuid) to authenticated;

-- Versand (nur Edge-Funktion `duel-push` mit service_role) -------------------

-- Gibt die Geraete des Empfaengers genau einmal heraus. Ein zweiter Aufruf
-- (Wiederholung nach Funkloch) bekommt `already_claimed` - doppelt
-- klingeln kann es so nicht.
create or replace function public.claim_duel_push_delivery(
  p_invitation_id uuid,
  p_inviter_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  settings jsonb := public.duel_push_settings();
  push_row record;
  invitation record;
  inviter_name text;
  devices jsonb;
begin
  if auth.role() is distinct from 'service_role' then
    raise exception 'Nur fuer den Push-Versand';
  end if;

  select * into push_row
  from public.duel_push_invitations as pi
  where pi.invitation_id = p_invitation_id and pi.inviter_id = p_inviter_id
  for update;
  if push_row is null then return jsonb_build_object('ok', false, 'reason', 'not_found'); end if;
  if push_row.delivery_claimed_at is not null then
    return jsonb_build_object('ok', false, 'reason', 'already_claimed');
  end if;

  select * into invitation from public.duel_invitations as i where i.id = p_invitation_id;
  if invitation is null or invitation.status <> 'pending' or invitation.expires_at <= clock_timestamp() then
    return jsonb_build_object('ok', false, 'reason', 'not_pending');
  end if;

  update public.duel_push_invitations set delivery_claimed_at = now() where id = push_row.id;

  select p.player_name into inviter_name from public.profiles as p where p.id = p_inviter_id;
  select coalesce(jsonb_agg(jsonb_build_object('token', d.token, 'environment', d.environment)), '[]'::jsonb)
    into devices
  from public.duel_push_devices as d
  where d.profile_id = push_row.invitee_id and d.disabled_at is null;

  return jsonb_build_object(
    'ok', true,
    'invitationId', p_invitation_id,
    'inviterName', coalesce(inviter_name, ''),
    'expiresAtMs', floor(extract(epoch from invitation.expires_at) * 1000),
    'answerWindowSeconds', (settings->>'answerWindowSeconds')::integer,
    'devices', devices
  );
end;
$$;

-- Antworten von APNs: tote Tokens abschalten (410, BadDeviceToken,
-- Unregistered, DeviceTokenNotForTopic, ExpiredToken), Ergebnis vermerken.
-- Gespeichert werden Status und Grund, keine Tokens.
create or replace function public.report_duel_push_delivery(
  p_invitation_id uuid,
  p_results jsonb
)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.role() is distinct from 'service_role' then
    raise exception 'Nur fuer den Push-Versand';
  end if;
  if p_results is null or jsonb_typeof(p_results) <> 'array' then
    raise exception 'Ungueltige Versandergebnisse';
  end if;

  update public.duel_push_devices as d
  set disabled_at = now(), disabled_reason = r.reason
  from jsonb_to_recordset(p_results) as r(token text, status integer, reason text)
  where d.token = r.token
    and (r.status = 410
         or r.reason in ('BadDeviceToken', 'Unregistered', 'DeviceTokenNotForTopic', 'ExpiredToken'));

  update public.duel_push_invitations
  set delivered_devices = (
        select count(*)::integer
        from jsonb_to_recordset(p_results) as r(status integer)
        where r.status = 200
      ),
      delivery_result = (
        select coalesce(jsonb_agg(jsonb_build_object('status', r.status, 'reason', r.reason)), '[]'::jsonb)
        from jsonb_to_recordset(p_results) as r(status integer, reason text)
      )
  where invitation_id = p_invitation_id;
  return true;
end;
$$;

revoke execute on function public.claim_duel_push_delivery(uuid, uuid) from public, anon, authenticated;
revoke execute on function public.report_duel_push_delivery(uuid, jsonb) from public, anon, authenticated;
grant execute on function public.claim_duel_push_delivery(uuid, uuid) to service_role;
grant execute on function public.report_duel_push_delivery(uuid, jsonb) to service_role;

-- Selbstpruefung: bricht die ganze Transaktion ab, wenn etwas nicht stimmt.
do $$
declare
  settings jsonb := public.duel_push_settings();
  offen text;
  tabelle text;
  funktion text;
begin
  -- Zahlen plausibel (die genauen Werte vergleicht `npm run sql:check`).
  if (settings->>'answerWindowSeconds')::integer not between 10 and 120
     or (settings->>'maxInvitesPerChallengerPerDay')::integer
        > (settings->>'maxInvitesPerRecipientPerDay')::integer
     or (settings->>'quietStartHour')::integer not between 0 and 23
     or (settings->>'quietEndHour')::integer not between 0 and 23
     or to_regclass('public.duel_push_devices') is null then
    raise exception 'duel_push_settings() unplausibel: %', settings;
  end if;
  if not exists (select 1 from pg_timezone_names where name = settings->>'fallbackTimeZone') then
    raise exception 'Ersatz-Zeitzone % unbekannt', settings->>'fallbackTimeZone';
  end if;

  -- Nachtruhe an den Grenzen (Dezember: Berlin = UTC+1).
  if public.duel_push_is_quiet('Europe/Berlin', '2026-12-17 20:59:00+00')
     or not public.duel_push_is_quiet('Europe/Berlin', '2026-12-17 21:00:00+00')
     or not public.duel_push_is_quiet('Europe/Berlin', '2026-12-18 06:59:00+00')
     or public.duel_push_is_quiet('Europe/Berlin', '2026-12-18 07:00:00+00') then
    raise exception 'Nachtruhe rechnet falsch';
  end if;

  -- anon: nichts. Auch die Altlast-Pruefung aus Phase 2.77 bleibt so gruen.
  select string_agg(p.oid::regprocedure::text, ', ') into offen
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public'
    and (p.proname like 'duel_push%' or p.proname like '%duel_push%'
         or p.proname in ('get_duel_list_membership', 'set_duel_list_membership',
                          'invite_random_duel_opponent', 'invite_duel_player_by_push',
                          'cancel_duel_invitation'))
    and has_function_privilege('anon', p.oid, 'EXECUTE');
  if offen is not null then raise exception 'anon darf ausfuehren: %', offen; end if;

  foreach funktion in array array[
    'public.get_duel_list_membership()',
    'public.set_duel_list_membership(boolean)',
    'public.register_duel_push_device(text, text, text, text)',
    'public.unregister_duel_push_device(text)',
    'public.invite_random_duel_opponent(text, uuid)',
    'public.invite_duel_player_by_push(text, text)',
    'public.get_duel_push_invitation(uuid)',
    'public.cancel_duel_invitation(uuid)'
  ] loop
    if not has_function_privilege('authenticated', funktion, 'EXECUTE') then
      raise exception 'authenticated darf % nicht ausfuehren', funktion;
    end if;
  end loop;

  foreach funktion in array array[
    'public.duel_push_settings()',
    'public.duel_push_time_zone(uuid)',
    'public.duel_push_is_quiet(text, timestamp with time zone)',
    'public.duel_push_block_reason(uuid, uuid, timestamp with time zone)',
    'public.create_duel_push_invitation_internal(uuid, uuid, text, text, uuid)',
    'public.claim_duel_push_delivery(uuid, uuid)',
    'public.report_duel_push_delivery(uuid, jsonb)'
  ] loop
    if has_function_privilege('authenticated', funktion, 'EXECUTE') then
      raise exception 'authenticated darf das interne % ausfuehren', funktion;
    end if;
  end loop;

  if not has_function_privilege('service_role', 'public.claim_duel_push_delivery(uuid, uuid)', 'EXECUTE')
     or not has_function_privilege('service_role', 'public.report_duel_push_delivery(uuid, jsonb)', 'EXECUTE') then
    raise exception 'service_role fehlt das Versandrecht';
  end if;

  foreach tabelle in array array['public.duel_list_members', 'public.duel_push_devices',
                                 'public.duel_push_invitations'] loop
    if not (select c.relrowsecurity from pg_class c where c.oid = tabelle::regclass) then
      raise exception 'RLS fehlt auf %', tabelle;
    end if;
    if has_table_privilege('anon', tabelle, 'SELECT')
       or has_table_privilege('authenticated', tabelle, 'SELECT')
       or has_table_privilege('authenticated', tabelle, 'INSERT')
       or has_table_privilege('authenticated', tabelle, 'UPDATE')
       or has_table_privilege('authenticated', tabelle, 'DELETE') then
      raise exception 'Direkter Tabellenzugriff auf % offen', tabelle;
    end if;
  end loop;
end;
$$;

commit;
notify pgrst, 'reload schema';
