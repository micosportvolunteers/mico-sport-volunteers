-- ============================================================================
-- SCHEMA DATABASE SUPABASE — MiCo Sport Volunteers (v17 - Idempotente & Audit Blindato)
-- Esegui questo script nell'SQL Editor del tuo progetto Supabase (Regione UE)
-- ============================================================================

create extension if not exists "uuid-ossp";

-- 1. PROFILI AMMINISTRATORI E RUOLI ('admin' = Responsabile, 'collaborator' = Operativo limitato)
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text unique not null,
  full_name text,
  role text not null default 'collaborator' check (role in ('admin', 'collaborator')),
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

-- 2. EVENTI E OPPORTUNITÀ
create table if not exists public.events (
  id uuid primary key default uuid_generate_v4(),
  title text not null,
  description text,
  category text not null default 'Maratona',
  location text not null,
  event_date_label text not null,
  event_date_iso date,
  image_url text default 'assets/event-marathon.webp',
  status text not null default 'bozza' check (status in ('bozza', 'in_revisione', 'pubblicato', 'archiviato')),
  created_by uuid references auth.users(id),
  approved_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- 3. CANDIDATURE VOLONTARI (STATO INIZIALE FORZATO A 'nuova' PER IL PUBBLICO)
create table if not exists public.volunteer_applications (
  id uuid primary key default uuid_generate_v4(),
  event_id uuid references public.events(id) on delete set null,
  event_title text not null,
  full_name text not null,
  email text not null,
  phone text,
  city text,
  notes text,
  privacy_accepted boolean not null default false check (privacy_accepted = true),
  status text not null default 'nuova' check (status in ('nuova', 'valutata', 'confermata', 'archiviata')),
  created_at timestamptz not null default now()
);

-- 4. RICHIESTE DELLE ORGANIZZAZIONI (STATO INIZIALE FORZATO A 'nuova' PER IL PUBBLICO)
create table if not exists public.organization_requests (
  id uuid primary key default uuid_generate_v4(),
  organization_name text not null,
  contact_person text not null,
  email text not null,
  phone text,
  event_name text not null,
  event_date_label text,
  location text,
  volunteers_needed integer,
  notes text,
  privacy_accepted boolean not null default false check (privacy_accepted = true),
  status text not null default 'nuova' check (status in ('nuova', 'in_valutazione', 'approvata', 'archiviata')),
  created_at timestamptz not null default now()
);

-- 5. NEWS E AVVISI COMMUNITY
create table if not exists public.news (
  id uuid primary key default uuid_generate_v4(),
  title text not null,
  summary text not null,
  body text,
  status text not null default 'bozza' check (status in ('bozza', 'pubblicato', 'archiviato')),
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);

-- 6. RISORSE UTILI
create table if not exists public.resources (
  id uuid primary key default uuid_generate_v4(),
  title text not null,
  description text,
  category text default 'Guida',
  file_url text,
  status text not null default 'bozza' check (status in ('bozza', 'pubblicato', 'archiviato')),
  created_at timestamptz not null default now()
);

-- 7. REGISTRO OPERAZIONI AMMINISTRATIVE (SOLA SCRITTURA DA TRIGGER DATABASE)
create table if not exists public.audit_log (
  id uuid primary key default uuid_generate_v4(),
  actor_id uuid references auth.users(id),
  actor_email text,
  action text not null,
  target_table text not null,
  target_id uuid,
  details jsonb,
  created_at timestamptz not null default now()
);

-- Revoca esplicita dei privilegi di scrittura diretta su audit_log ai ruoli client
revoke insert, update, delete on table public.audit_log from anon, authenticated;

-- ============================================================================
-- FUNZIONI DI VERIFICA RUOLO (SECURITY DEFINER)
-- ============================================================================
create or replace function public.get_my_role()
returns text
language sql
security definer
set search_path = public
stable
as $$
  select role from public.profiles
  where id = auth.uid() and is_active = true
  limit 1;
$$;

create or replace function public.is_admin()
returns boolean
language sql
security definer
set search_path = public
stable
as $$
  select exists (
    select 1 from public.profiles
    where id = auth.uid() and is_active = true and role = 'admin'
  );
$$;

create or replace function public.is_staff()
returns boolean
language sql
security definer
set search_path = public
stable
as $$
  select exists (
    select 1 from public.profiles
    where id = auth.uid() and is_active = true and role in ('admin', 'collaborator')
  );
$$;

-- ============================================================================
-- TRIGGER SERVER-SIDE DI INTEGRITÀ E TRACCIAMENTO AUTOMATICO
-- ============================================================================

-- A) Forza stato iniziale 'nuova' su candidature e richieste inviate dal pubblico
create or replace function public.enforce_public_submission_defaults()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_staff() then
    new.status := 'nuova';
    new.created_at := now();
  end if;
  return new;
end;
$$;

drop trigger if exists trg_enforce_vol_app_defaults on public.volunteer_applications;
create trigger trg_enforce_vol_app_defaults
  before insert on public.volunteer_applications
  for each row execute function public.enforce_public_submission_defaults();

drop trigger if exists trg_enforce_org_req_defaults on public.organization_requests;
create trigger trg_enforce_org_req_defaults
  before insert on public.organization_requests
  for each row execute function public.enforce_public_submission_defaults();

-- B) Tracciamento automatico certificato lato database (unico canale di scrittura in audit_log)
create or replace function public.auto_log_table_changes()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_email text;
  v_record_id uuid;
  v_details jsonb;
begin
  v_record_id := coalesce(new.id, old.id);
  if auth.uid() is not null then
    select email into v_email from auth.users where id = auth.uid();
  else
    v_email := 'public_anon';
  end if;

  if tg_op = 'INSERT' then
    v_details := jsonb_build_object('op', 'INSERT', 'new', to_jsonb(new));
  elsif tg_op = 'UPDATE' then
    v_details := jsonb_build_object('op', 'UPDATE', 'old_status', to_jsonb(old)->'status', 'new_status', to_jsonb(new)->'status');
  else
    v_details := jsonb_build_object('op', 'DELETE', 'old', to_jsonb(old));
  end if;

  insert into public.audit_log (actor_id, actor_email, action, target_table, target_id, details)
  values (
    auth.uid(),
    coalesce(v_email, 'sistema'),
    lower(tg_op) || '_' || tg_table_name,
    tg_table_name,
    v_record_id,
    v_details
  );
  return coalesce(new, old);
end;
$$;

drop trigger if exists trg_auto_audit_events on public.events;
create trigger trg_auto_audit_events
  after insert or update or delete on public.events
  for each row execute function public.auto_log_table_changes();

drop trigger if exists trg_auto_audit_profiles on public.profiles;
create trigger trg_auto_audit_profiles
  after insert or update or delete on public.profiles
  for each row execute function public.auto_log_table_changes();

drop trigger if exists trg_auto_audit_vol_apps on public.volunteer_applications;
create trigger trg_auto_audit_vol_apps
  after update or delete on public.volunteer_applications
  for each row execute function public.auto_log_table_changes();

drop trigger if exists trg_auto_audit_org_reqs on public.organization_requests;
create trigger trg_auto_audit_org_reqs
  after update or delete on public.organization_requests
  for each row execute function public.auto_log_table_changes();

drop trigger if exists trg_auto_audit_news on public.news;
create trigger trg_auto_audit_news
  after insert or update or delete on public.news
  for each row execute function public.auto_log_table_changes();

drop trigger if exists trg_auto_audit_resources on public.resources;
create trigger trg_auto_audit_resources
  after insert or update or delete on public.resources
  for each row execute function public.auto_log_table_changes();

-- ============================================================================
-- ATTIVAZIONE ROW LEVEL SECURITY (RLS) E POLICY GRANULARI (RIESEGUIBILI)
-- ============================================================================
alter table public.profiles enable row level security;
alter table public.events enable row level security;
alter table public.volunteer_applications enable row level security;
alter table public.organization_requests enable row level security;
alter table public.news enable row level security;
alter table public.resources enable row level security;
alter table public.audit_log enable row level security;

-- PROFILES:
drop policy if exists "Utente legge proprio profilo o admin legge tutti" on public.profiles;
create policy "Utente legge proprio profilo o admin legge tutti"
  on public.profiles for select
  using (id = auth.uid() or public.is_admin());

drop policy if exists "Solo admin gestisce profili" on public.profiles;
create policy "Solo admin gestisce profili"
  on public.profiles for all
  using (public.is_admin())
  with check (public.is_admin());

-- EVENTI:
drop policy if exists "Pubblico legge eventi pubblicati" on public.events;
create policy "Pubblico legge eventi pubblicati"
  on public.events for select
  using (status = 'pubblicato' or public.is_staff());

drop policy if exists "Staff inserisce eventi secondo ruolo" on public.events;
create policy "Staff inserisce eventi secondo ruolo"
  on public.events for insert
  with check (
    public.is_admin() or
    (public.is_staff() and status in ('bozza', 'in_revisione'))
  );

drop policy if exists "Staff aggiorna eventi secondo ruolo" on public.events;
create policy "Staff aggiorna eventi secondo ruolo"
  on public.events for update
  using (
    public.is_admin() or
    (public.is_staff() and status in ('bozza', 'in_revisione'))
  )
  with check (
    public.is_admin() or
    (public.is_staff() and status in ('bozza', 'in_revisione'))
  );

drop policy if exists "Solo admin elimina eventi" on public.events;
create policy "Solo admin elimina eventi"
  on public.events for delete
  using (public.is_admin());

-- CANDIDATURE VOLONTARI:
drop policy if exists "Pubblico invia candidatura" on public.volunteer_applications;
drop policy if exists "Pubblico invia candidatura con stato nuova" on public.volunteer_applications;
create policy "Pubblico invia candidatura con stato nuova"
  on public.volunteer_applications for insert
  with check (privacy_accepted = true and status = 'nuova');

drop policy if exists "Solo admin legge candidature" on public.volunteer_applications;
create policy "Solo admin legge candidature"
  on public.volunteer_applications for select
  using (public.is_admin());

drop policy if exists "Solo admin aggiorna candidature" on public.volunteer_applications;
create policy "Solo admin aggiorna candidature"
  on public.volunteer_applications for update
  using (public.is_admin());

drop policy if exists "Solo admin elimina candidature" on public.volunteer_applications;
create policy "Solo admin elimina candidature"
  on public.volunteer_applications for delete
  using (public.is_admin());

-- RICHIESTE ORGANIZZAZIONI:
drop policy if exists "Pubblico invia richiesta organizzazione" on public.organization_requests;
drop policy if exists "Pubblico invia richiesta organizzazione con stato nuova" on public.organization_requests;
create policy "Pubblico invia richiesta organizzazione con stato nuova"
  on public.organization_requests for insert
  with check (privacy_accepted = true and status = 'nuova');

drop policy if exists "Staff legge richieste organizzazioni" on public.organization_requests;
create policy "Staff legge richieste organizzazioni"
  on public.organization_requests for select
  using (public.is_staff());

drop policy if exists "Solo admin gestisce stato richieste organizzazioni" on public.organization_requests;
create policy "Solo admin gestisce stato richieste organizzazioni"
  on public.organization_requests for update
  using (public.is_admin());

drop policy if exists "Solo admin elimina richieste organizzazioni" on public.organization_requests;
create policy "Solo admin elimina richieste organizzazioni"
  on public.organization_requests for delete
  using (public.is_admin());

-- NEWS E RISORSE:
drop policy if exists "Pubblico legge news pubblicate" on public.news;
create policy "Pubblico legge news pubblicate"
  on public.news for select
  using (status = 'pubblicato' or public.is_staff());

drop policy if exists "Staff crea bozze news e solo admin pubblica" on public.news;
create policy "Staff crea bozze news e solo admin pubblica"
  on public.news for insert
  with check (public.is_admin() or (public.is_staff() and status = 'bozza'));

drop policy if exists "Solo admin aggiorna o elimina news" on public.news;
create policy "Solo admin aggiorna o elimina news"
  on public.news for update
  using (public.is_admin());

drop policy if exists "Pubblico legge risorse pubblicate" on public.resources;
create policy "Pubblico legge risorse pubblicate"
  on public.resources for select
  using (status = 'pubblicato' or public.is_staff());

drop policy if exists "Staff crea bozze risorse e solo admin pubblica" on public.resources;
create policy "Staff crea bozze risorse e solo admin pubblica"
  on public.resources for insert
  with check (public.is_admin() or (public.is_staff() and status = 'bozza'));

drop policy if exists "Solo admin aggiorna o elimina risorse" on public.resources;
create policy "Solo admin aggiorna o elimina risorse"
  on public.resources for update
  using (public.is_admin());

-- AUDIT LOG:
-- Nessuna policy di INSERT/UPDATE/DELETE: il registro è popolato SOLO dai trigger SECURITY DEFINER
drop policy if exists "Staff inserisce audit log" on public.audit_log;
drop policy if exists "Staff inserisce audit log vincolato alla propria identita" on public.audit_log;
drop policy if exists "Solo admin legge audit log" on public.audit_log;
create policy "Solo admin legge audit log"
  on public.audit_log for select
  using (public.is_admin());
