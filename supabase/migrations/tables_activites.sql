
-- 1. Listes de valeurs permises
create type public.ville as enum ('Moncton', 'Dieppe', 'Riverview');
create type public.statut_activite as enum ('brouillon', 'publiee', 'annulee');
create type public.langue_sur_place as enum ('fr', 'en', 'bilingue');

-- 2. Langues du site. Ajouter une langue = ajouter une ligne.
create table public.langues (
  code text primary key check (code ~ '^[a-z]{2}$'),
  nom text not null check (btrim(nom) <> ''),
  obligatoire boolean not null default false
);

insert into public.langues (code, nom, obligatoire) values
  ('fr', 'Français', true),
  ('en', 'English', true);

-- 3. Catégories et leurs noms dans chaque langue
create table public.categories (
  id text primary key check (id ~ '^[a-z0-9-]+$')
);

create table public.categorie_traductions (
  categorie_id text not null references public.categories (id) on delete cascade,
  langue text not null references public.langues (code),
  nom text not null check (btrim(nom) <> ''),
  primary key (categorie_id, langue)
);

-- 4. Activités : seulement ce qui ne change pas selon la langue
create table public.activites (
  id uuid primary key default gen_random_uuid(),
  statut public.statut_activite not null default 'brouillon',
  ville public.ville,
  lieu text,
  langue_sur_place public.langue_sur_place,
  categorie_id text references public.categories (id),
  prix_min numeric(5, 2),
  prix_max numeric(5, 2),
  date_limite timestamptz,
  lien_officiel text check (lien_officiel ~ '^https?://[^[:space:]]+$'),
  source_url text check (source_url ~ '^https?://[^[:space:]]+$'),
  verifie_le date,
  cree_le timestamptz not null default now(),

  constraint prix_valides check (
    prix_min >= 0 and prix_min <= prix_max and prix_max <= 20
  ),

  constraint complete_pour_publier check (
    statut = 'brouillon'
    or (
      coalesce(btrim(lieu), '') <> ''
      and ville is not null
      and langue_sur_place is not null
      and categorie_id is not null
      and prix_min is not null
      and prix_max is not null
      and lien_officiel is not null
      and source_url is not null
      and verifie_le is not null
    )
  )
);

-- 5. Textes d'une activité : une ligne par langue
create table public.activite_traductions (
  activite_id uuid not null references public.activites (id) on delete cascade,
  langue text not null references public.langues (code),
  titre text not null check (btrim(titre) <> ''),
  description text,
  premiere_fois text,
  bus text,
  primary key (activite_id, langue)
);

-- 6. Dates : une ligne par date
create table public.activite_dates (
  id uuid primary key default gen_random_uuid(),
  activite_id uuid not null references public.activites (id) on delete cascade,
  debut timestamptz not null,
  fin timestamptz,
  constraint fin_apres_debut check (fin > debut),
  constraint date_unique unique (activite_id, debut)
);

-- 7. Seule une activité déjà publiée peut être annulée
create function public.verifier_annulation()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.statut = 'annulee'
    and (tg_op = 'INSERT' or old.statut = 'brouillon') then
    raise exception 'Seule une activité publiée peut être annulée'
      using errcode = 'check_violation';
  end if;
  return new;
end;
$$;

create trigger verifier_annulation
before insert or update on public.activites
for each row execute function public.verifier_annulation();

-- 8. Une activité visible du public a une date et tous ses textes
create function public.verifier_publication()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  id_a_verifier uuid;
  activite public.activites;
  langues_manquantes text;
begin
  if tg_table_name = 'activites' then
    id_a_verifier := new.id;
  else
    id_a_verifier := old.activite_id;
  end if;

  -- « for update » fait attendre une autre modification de la même activité
  select * into activite
  from public.activites
  where id = id_a_verifier
  for update;

  if not found or activite.statut = 'brouillon' then
    return null;
  end if;

  if not exists (
    select 1 from public.activite_dates where activite_id = activite.id
  ) then
    raise exception 'Une activité publiée ou annulée doit avoir au moins une date'
      using errcode = 'check_violation';
  end if;

  select string_agg(l.code, ', ' order by l.code) into langues_manquantes
  from public.langues l
  left join public.activite_traductions t
    on t.langue = l.code and t.activite_id = activite.id
  left join public.categorie_traductions c
    on c.langue = l.code and c.categorie_id = activite.categorie_id
  where l.obligatoire
    and (
      c.nom is null
      or t.titre is null
      or coalesce(btrim(t.description), '') = ''
      or coalesce(btrim(t.premiere_fois), '') = ''
      or coalesce(btrim(t.bus), '') = ''
    );

  if langues_manquantes is not null then
    raise exception 'Textes incomplets pour : %', langues_manquantes
      using errcode = 'check_violation';
  end if;
  return null;
end;
$$;

create constraint trigger verifier_publication
after insert or update on public.activites
deferrable initially deferred
for each row execute function public.verifier_publication();

create constraint trigger garder_une_date
after update or delete on public.activite_dates
deferrable initially deferred
for each row execute function public.verifier_publication();

create constraint trigger garder_les_textes
after update or delete on public.activite_traductions
deferrable initially deferred
for each row execute function public.verifier_publication();

-- 9. Tout est fermé tant que l'étape 2 n'a pas donné de permission
alter table public.langues enable row level security;
alter table public.categories enable row level security;
alter table public.categorie_traductions enable row level security;
alter table public.activites enable row level security;
alter table public.activite_traductions enable row level security;
alter table public.activite_dates enable row level security;