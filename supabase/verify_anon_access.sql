-- Read-only Bestandsaufnahme: Was darf die Rolle `anon` (ohne Anmeldung)?
--
-- Offener Punkt aus WEB_AUSBAU_PLAN.md, Abschnitt 5: Welche anonymen Zugriffe
-- bedienten nur Web-Gaeste? Eine Textsuche ueber die Migrationen beantwortet
-- das nicht verlaesslich - Postgres gibt neue Funktionen standardmaessig an
-- PUBLIC frei, und spaetere Phasen haben Rechte teils pauschal entzogen.
-- Deshalb fragt diese Abfrage den tatsaechlichen Stand der Datenbank ab.
--
-- Aendert nichts. Im SQL-Editor des Supabase-Dashboards ausfuehren und das
-- Ergebnis zurueckmelden. Eine einzige Abfrage (union all), weil der Editor
-- bei mehreren nur das letzte Ergebnis zeigt.

-- 1. Funktionen im Schema public, die anon ausfuehren darf.
select
  'funktion' as art,
  p.oid::regprocedure::text as objekt,
  case when p.prosecdef then 'security definer' else 'invoker' end as hinweis
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and has_function_privilege('anon', p.oid, 'EXECUTE')

union all

-- 2. Tabellenrechte von anon im Schema public.
select
  'tabelle' as art,
  c.relname as objekt,
  concat_ws(', ',
    case when has_table_privilege('anon', c.oid, 'SELECT') then 'select' end,
    case when has_table_privilege('anon', c.oid, 'INSERT') then 'insert' end,
    case when has_table_privilege('anon', c.oid, 'UPDATE') then 'update' end,
    case when has_table_privilege('anon', c.oid, 'DELETE') then 'delete' end
  ) as hinweis
from pg_class c
join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public'
  and c.relkind in ('r', 'v', 'm')
  and (
    has_table_privilege('anon', c.oid, 'SELECT')
    or has_table_privilege('anon', c.oid, 'INSERT')
    or has_table_privilege('anon', c.oid, 'UPDATE')
    or has_table_privilege('anon', c.oid, 'DELETE')
  )

union all

-- 3. RLS-Policies, die fuer anon (oder alle Rollen) gelten.
select
  'policy' as art,
  schemaname || '.' || tablename || ': ' || policyname as objekt,
  cmd || ' fuer ' || array_to_string(roles, ', ') as hinweis
from pg_policies
where schemaname in ('public', 'realtime', 'storage')
  and (roles && array['anon', 'public']::name[])

order by art, objekt;
