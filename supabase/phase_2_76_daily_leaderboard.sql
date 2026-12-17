-- Phase 2.76: Tagesbestenliste (ADR-0052, Arena-Umbau Schritt 4).
--
-- Entscheidungen des Nutzers (16./17.12.2026):
--   - Es zaehlt der beste Lauf des Tages, beliebig viele Versuche.
--   - Der Tag endet um Mitternacht Europe/Berlin, fuer alle gleich.
--   - Eine gemeinsame Liste ueber alle Stufen, Punkte roh; die Stufe des
--     besten Laufs steht als Info dabei.
--   - Jagd und XP-Bonusrunde zaehlen; Tageslauf, Endlos und Duelle nicht.
--
-- Warum keine eigene Tabelle: Jeder Lauf, der zaehlen soll, steht schon als
-- gepruefte Zeile in `profile_progress_events`. Die interne Fassung von
-- `submit_progress_event` (zuletzt Phase 2.75) legt sie an, nachdem sie
-- Laufdauer, Reliktmenge, Combo und `max_plausible_score` geprueft hat; die
-- Jagd kommt ueber den oeffentlichen Wrapper (Phase 2.53), die Bonusrunde
-- ueber `finish_boosted_run_internal` (Phase 2.60, Edge-Funktion
-- `boosted-run`). Eine Tagestabelle braeuchte einen zweiten Schreibweg in
-- beiden Funktionen - und jede Neufassung dort setzt Rechte zurueck (die
-- Falle aus Phase 2.53). Die Liste wird deshalb wie die Endlos-Rangliste
-- (Phase 2.70) beim Lesen aus den Laufbelegen gebildet. Niemand kann einen
-- Tageseintrag direkt schreiben, weil es keinen Schreibweg gibt.
--
-- Unterscheidung der Modi an der Belegzeile:
--   - Tageslauf: `daily_key` ist gesetzt. Der Wrapper setzt ihn in derselben
--     Transaktion wie die Buchung (Phase 2.53), ein Leser sieht die Zeile
--     nie ohne ihn.
--   - Endlos: `endless_session_id` ist gesetzt (Phase 2.67).
--   - Duelle (online und gegen den Bot) legen keine Belegzeile an.
--   Bleiben Jagd und Bonusrunde: beide Marker leer.
--
-- Welcher Tag: der Berlin-Tag von `created_at`, also des Buchungszeitpunkts
-- auf dem Server. `submit_progress_event` bekommt keinen Laufzeitpunkt vom
-- Client; ein solcher liesse sich zudem nach hinten datieren (auch
-- `submit_best_score` deckelt nur die Zukunft). Folge: Ein Lauf, der kurz vor
-- Mitternacht endet oder spaeter aus der Outbox kommt, zaehlt fuer den Tag
-- seiner Ankunft.
--
-- Aufraeumen: keines. Die Liste besitzt keine eigenen Zeilen; was mit den
-- Laufbelegen geschieht (Konto loeschen, Admin-Reset, Wartungs-Reset), gilt
-- auch fuer sie. Eine Frist hier koennte nichts verfallen lassen, was ein
-- Client noch nachliefern muesste (CLAUDE.md, "Serverseitige
-- Aufraeumfristen ...").
--
-- Lesen duerfen `anon` und `authenticated` wie bei den anderen Ranglisten
-- (`get_public_leaderboard` Phase 2.27, `get_endless_leaderboard` Phase
-- 2.70); `is_own` greift nur mit Sitzung.
--
-- Der Strukturmarker bleibt bei 72 wie in Phase 2.73 bis 2.75: Diese Phase
-- fuegt einen Index und zwei Funktionen hinzu, aendert aber keine Tabelle.
-- Setzt Phase 2.72 voraus, unabhaengig von 2.73 bis 2.75 (sie liest keine
-- der dort geaenderten Funktionen).

begin;

do $$
begin
  if not exists (
    select 1 from public.isihunt_schema_state
    where singleton = true and schema_version = 72
  ) then
    raise exception 'Phase 2.72 muss vor Phase 2.76 ausgefuehrt werden';
  end if;
end;
$$;

-- Ohne diesen Index liest jede Abfrage alle Laufbelege aller Spieler: Der
-- vorhandene Index beginnt mit `profile_id` (Phase 2.6). Teilindex, weil nur
-- Jagd und Bonusrunde gefragt sind.
create index if not exists profile_progress_events_daily_board_idx
  on public.profile_progress_events (created_at)
  where endless_session_id is null and daily_key is null;

-- Beginn und Ende eines Berlin-Tags als Zeitpunkte. Ueber `timestamp ... at
-- time zone` statt "Tag mal 24 Stunden", damit die Umstellungstage 23 bzw.
-- 25 Stunden lang sind. Eigene Funktion, damit die Selbstpruefung unten
-- genau die Rechnung prueft, die die Liste benutzt.
create or replace function public.daily_leaderboard_window(p_day date)
returns table (starts_at timestamptz, ends_at timestamptz)
language sql
stable
set search_path = public
as $$
  select (p_day::timestamp at time zone 'Europe/Berlin'),
         ((p_day + 1)::timestamp at time zone 'Europe/Berlin');
$$;

revoke execute on function public.daily_leaderboard_window(date) from public, anon, authenticated;

-- Je Spieler der beste Lauf des Tages; bei Gleichstand gilt der fruehere.
-- Name und Level sind die aktuellen des Profils (wie die Endlos-Liste);
-- der Laufbeleg speichert kein Level. Laeufe ohne Punkte zaehlen nicht.
-- `p_day` null heisst: heute in Berlin nach Serveruhr.
create or replace function public.get_daily_leaderboard(
  p_day date default null,
  p_limit integer default 100
)
returns table (
  rank integer, player_name text, player_level integer, world_id text,
  score integer, best_combo integer, created_at timestamptz, is_own boolean
)
language sql
stable
security definer
set search_path = public
as $$
  with bounds as (
    select w.starts_at, w.ends_at
    from public.daily_leaderboard_window(
      coalesce(p_day, (now() at time zone 'Europe/Berlin')::date)
    ) w
  ), runs as (
    select e.profile_id, e.world_id, e.score, e.best_combo, e.created_at,
      row_number() over (
        partition by e.profile_id
        order by e.score desc, e.created_at asc, e.event_id
      ) as own_rank
    from public.profile_progress_events e
    cross join bounds b
    where e.created_at >= b.starts_at
      and e.created_at < b.ends_at
      and e.endless_session_id is null
      and e.daily_key is null
      and e.score > 0
  ), ranked as (
    select row_number() over (
      order by r.score desc, r.created_at asc, r.profile_id
    )::integer as rank,
      p.player_name,
      greatest(1, coalesce((pp.data->>'level')::integer, 1)) as player_level,
      r.world_id, r.score, r.best_combo, r.created_at,
      coalesce(r.profile_id = auth.uid(), false) as is_own
    from runs r
    join public.profiles p on p.id = r.profile_id
    left join public.profile_progress pp on pp.profile_id = r.profile_id
    where r.own_rank = 1 and coalesce(p.player_name, '') <> ''
  )
  select rank, player_name, player_level, world_id, score, best_combo, created_at, is_own
  from ranked
  where rank <= greatest(1, least(100, coalesce(p_limit, 100)))
  order by rank;
$$;

revoke execute on function public.get_daily_leaderboard(date, integer) from public;
grant execute on function public.get_daily_leaderboard(date, integer) to anon, authenticated;

-- Selbstpruefung: dieselben Grenzfaelle wie `DailyLeaderboardDayTests`
-- (Winterzeit, beide Umstellungstage, Sommerzeit). Weicht die Rechnung ab,
-- bricht die ganze Migration ab, statt App und Server verschiedene Tage
-- zeigen zu lassen.
do $$
declare
  w record;
begin
  select * into w from public.daily_leaderboard_window(date '2026-12-17');
  if w.starts_at <> timestamptz '2026-12-16 23:00:00+00'
     or w.ends_at <> timestamptz '2026-12-17 23:00:00+00' then
    raise exception 'Tagesbestenliste: Wintertag falsch begrenzt';
  end if;
  select * into w from public.daily_leaderboard_window(date '2026-03-29');
  if w.starts_at <> timestamptz '2026-03-28 23:00:00+00'
     or w.ends_at - w.starts_at <> interval '23 hours' then
    raise exception 'Tagesbestenliste: Umstellung auf Sommerzeit falsch';
  end if;
  select * into w from public.daily_leaderboard_window(date '2026-07-01');
  if w.starts_at <> timestamptz '2026-06-30 22:00:00+00'
     or w.ends_at <> timestamptz '2026-07-01 22:00:00+00' then
    raise exception 'Tagesbestenliste: Sommertag falsch begrenzt';
  end if;
  select * into w from public.daily_leaderboard_window(date '2026-10-25');
  if w.starts_at <> timestamptz '2026-10-24 22:00:00+00'
     or w.ends_at - w.starts_at <> interval '25 hours' then
    raise exception 'Tagesbestenliste: Umstellung auf Winterzeit falsch';
  end if;
  if (timestamptz '2026-03-28 22:59:59+00' at time zone 'Europe/Berlin')::date <> date '2026-03-28'
     or (timestamptz '2026-03-28 23:00:00+00' at time zone 'Europe/Berlin')::date <> date '2026-03-29' then
    raise exception 'Tagesbestenliste: Berlin-Tag eines Zeitpunkts falsch';
  end if;
end;
$$;

commit;
notify pgrst, 'reload schema';
