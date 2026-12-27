-- User's yes 2026-12-27 ("Yes, apply it"). Already applied to the eGRC database; this file keeps the repository in step.
-- When an Admin deletes a document in Document Center, eGRC keeps its read-only copy as history: status Obsolete,
-- with the date and reason, and the link to the core register removed. Nothing is deleted here.
do $mig$
declare src text := pg_get_functiondef('public.egrc_core_event(text,text)'::regprocedure);
  anchor text := $a$    elsif e ->> 'type' = 'documents.document.saved'$a$;
  branch text := $b$    elsif e ->> 'type' = 'documents.document.deleted' and coalesce(s ->> 'document_id', '') <> '' then
      rid := coalesce(nullif(d ->> 'egrc_id', ''), 'g' || left(md5('document/' || (s ->> 'document_id')), 20));
      update egrc_records x set data = x.data || jsonb_build_object('status', 'Obsolete', 'masterLink', '',
          'deletedInCore', coalesce(d ->> 'deleted_on', ''), 'deletedReason', coalesce(d ->> 'reason', ''), 'updatedAt', stamp)
       where x.path = 'modules/dcc/docs' and x.id = rid;
      applied := applied + 1;
$b$;
begin
  if position('documents.document.deleted' in src) > 0 then return; end if;
  if position(anchor in src) = 0 then raise exception 'egrc_core_event changed: anchor not found'; end if;
  execute replace(src, anchor, branch || anchor);
end $mig$;
