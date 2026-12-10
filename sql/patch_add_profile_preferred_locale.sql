alter table public.profiles
  add column if not exists preferred_locale varchar(5);

comment on column public.profiles.preferred_locale is
  'User-selected application locale (for example en, sw, fr, rw, ar, am, or so).';
