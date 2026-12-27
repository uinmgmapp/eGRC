-- Call tree results from the core platform (field app) become Continuity records here, with counts only and no names:
-- a drill becomes an Exercise (EXR-), a real alert becomes a Crisis (CRS-) already stood down, ready for GC's debrief.
create or replace function public.egrc_next_ref(p_pfx text, p_path text) returns text
language plpgsql security definer set search_path = public as $$
declare n int; used int; k text := 'n_' || p_pfx || '-~23~';
begin
  insert into egrc_records (path, id, data) values ('refs', k, '{"n":0}') on conflict (path, id) do nothing;
  select coalesce((data ->> 'n')::int, 0) into n from egrc_records where path = 'refs' and id = k for update;
  select coalesce(max(substring(data ->> 'ref' from '^' || p_pfx || '-(\d+)$')::int), 0) into used from egrc_records where path = p_path;
  n := greatest(n, used) + 1;
  update egrc_records set data = jsonb_build_object('n', n, 'at', to_char(now() at time zone 'utc', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'))
   where path = 'refs' and id = k;
  return p_pfx || '-' || lpad(n::text, 3, '0');
end $$;
revoke all on function public.egrc_next_ref(text, text) from public, anon, authenticated;

create or replace function public.egrc_bcp_summary(d jsonb) returns text language sql immutable set search_path = '' as $$
  select concat_ws(E'\n',
    'Sent to ' || coalesce(d ->> 'total', '0') || ' people by phone notification and in-app banner.',
    'Reached ' || coalesce(d ->> 'reached', '0') || ' (' || coalesce(d ->> 'answered', '0') || ' answered in the app, the rest by a leader''s phone call).',
    'Safe ' || coalesce(d ->> 'safe', '0') || ' · needed help ' || coalesce(d ->> 'help', '0') || ' · not affected ' || coalesce(d ->> 'not_affected', '0') || ' · not reached ' || coalesce(d ->> 'no_answer', '0') || '.',
    case when d ->> 'min_to_80' is not null then '80% reached after ' || (d ->> 'min_to_80') || ' minutes.' end,
    case when d ->> 'min_to_all' is not null then 'Everyone reached after ' || (d ->> 'min_to_all') || ' minutes.' end,
    case when not coalesce((d ->> 'drill')::boolean, false) then case when (d ->> 'confirmed')::boolean then 'Confirmed by a second coordinator.' else 'Not confirmed by a second coordinator.' end end,
    'Source: core platform call tree (names stay in the core platform).');
$$;

do $mig$
declare src text := pg_get_functiondef('public.egrc_core_event(text,text)'::regprocedure);
  anchor text := $a$    elsif e ->> 'type' = 'maintenance.work_order.closed'$a$;
  branch text := $b$    elsif e ->> 'type' = 'bcp.event.closed' and coalesce(s ->> 'event_id', '') <> '' then
      rid := 'c' || replace(s ->> 'event_id', '-', '');
      if coalesce((d ->> 'drill')::boolean, false) then
        if not exists (select 1 from egrc_records x where x.path = 'modules/bcm/exercises' and x.id = rid) then
          insert into egrc_records (path, id, data) values ('modules/bcm/exercises', rid, jsonb_build_object(
            'ref', egrc_next_ref('EXR', 'modules/bcm/exercises'),
            'name', 'Call tree drill ' || coalesce(s ->> 'ref', '') || ': ' || initcap(coalesce(d ->> 'scenario', 'other')),
            'etype', 'Simulation',
            'date', to_char((d ->> 'started_at')::timestamptz at time zone 'Asia/Bangkok', 'YYYY-MM-DD'),
            'scenario', 'Staff call tree drill (' || coalesce(d ->> 'scenario', 'other') || '), started ' || to_char((d ->> 'started_at')::timestamptz at time zone 'Asia/Bangkok', 'YYYY-MM-DD HH24:MI') || ', closed ' || to_char((d ->> 'closed_at')::timestamptz at time zone 'Asia/Bangkok', 'YYYY-MM-DD HH24:MI') || '.',
            'observations', egrc_bcp_summary(d),
            'source', 'Field app', 'fieldRef', s ->> 'ref', 'createdAt', stamp, 'updatedAt', stamp));
        end if;
      elsif not exists (select 1 from egrc_records x where x.path = 'modules/bcm/crises' and x.id = rid) then
        insert into egrc_records (path, id, data) values ('modules/bcm/crises', rid, jsonb_build_object(
          'ref', egrc_next_ref('CRS', 'modules/bcm/crises'),
          'title', 'Emergency alert ' || coalesce(s ->> 'ref', '') || ': ' || initcap(coalesce(d ->> 'scenario', 'other')),
          'status', 'Stood down',
          'startedAt', d ->> 'started_at',
          'comms', jsonb_build_array(jsonb_build_object('at', d ->> 'started_at', 'audience', 'Staff in scope (' || coalesce(d ->> 'total', '0') || ')',
                                                        'message', egrc_bcp_summary(d), 'channel', 'Field app call tree')),
          'log', jsonb_build_array(jsonb_build_object('at', d ->> 'closed_at', 'entry', 'Alert closed in the core platform. Record the debrief here.', 'by', 'Core platform')),
          'source', 'Field app', 'fieldRef', s ->> 'ref', 'createdAt', stamp, 'updatedAt', stamp));
      end if;
      applied := applied + 1;
$b$;
begin
  if position('bcp.event.closed' in src) > 0 then return; end if;
  if position(anchor in src) = 0 then raise exception 'egrc_core_event changed: anchor not found'; end if;
  execute replace(src, anchor, branch || anchor);
end $mig$;
