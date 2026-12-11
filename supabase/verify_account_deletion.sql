-- Read-only Nachweis fuer Phase 2.73 (`delete_own_account`).
--
-- Der Strukturmarker bleibt nach Phase 2.73 bei 72 (siehe Kopf der
-- Migration); `verify_migration_state.sql` sieht diese Phase deshalb nicht.
-- Diese Pruefung bricht ab, wenn die Funktion fehlt, nicht als SECURITY
-- DEFINER mit festem search_path laeuft, fuer anonyme Aufrufer offen ist oder
-- angemeldeten Aufrufern fehlt.

do $$
declare
  fn oid := to_regprocedure('public.delete_own_account()');
begin
  if fn is null then
    raise exception 'delete_own_account() fehlt - Phase 2.73 nicht eingespielt';
  end if;
  if not (select prosecdef from pg_proc where oid = fn) then
    raise exception 'delete_own_account() laeuft nicht als SECURITY DEFINER';
  end if;
  if not exists (
    select 1 from pg_proc
    where oid = fn and 'search_path=public' = any(coalesce(proconfig, '{}'::text[]))
  ) then
    raise exception 'delete_own_account() ohne festen search_path';
  end if;
  if has_function_privilege('anon', fn, 'EXECUTE') then
    raise exception 'delete_own_account() ist fuer anon ausfuehrbar';
  end if;
  if not has_function_privilege('authenticated', fn, 'EXECUTE') then
    raise exception 'delete_own_account() ist fuer authenticated nicht ausfuehrbar';
  end if;
  if not has_table_privilege(
    (select pg_get_userbyid(proowner) from pg_proc where oid = fn), 'auth.users', 'DELETE'
  ) then
    raise exception 'Eigentuemer von delete_own_account() darf auth.users nicht loeschen';
  end if;
end;
$$;

select p.proname as routine_name,
       pg_get_userbyid(p.proowner) as owner,
       p.prosecdef as security_definer,
       p.proconfig as settings,
       has_function_privilege('anon', p.oid, 'EXECUTE') as anon_execute,
       has_function_privilege('authenticated', p.oid, 'EXECUTE') as authenticated_execute
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public' and p.proname = 'delete_own_account';
