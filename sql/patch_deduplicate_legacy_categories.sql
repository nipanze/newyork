-- Retain legacy category rows for foreign-key integrity without exposing
-- duplicate top-level categories alongside their consolidated replacements.
begin;

update public.need_categories
set is_active = false
where slug in ('events_celebrations', 'music_video', 'weddings_celebrations');

commit;
