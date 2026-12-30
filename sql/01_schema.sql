-- KesKonMange : tout vit dans le schéma « kkm », jamais exposé par l'API.
-- Seules les fonctions public.kkm_* sont appelables, et chacune vérifie la clé de la personne.
create extension if not exists pgcrypto with schema extensions;
create schema kkm;
comment on schema kkm is 'Appli KesKonMange (données de la famille)';
revoke all on schema kkm from public, anon, authenticated;

create table kkm.membres(
  id uuid primary key default gen_random_uuid(),
  nom text not null check (length(nom) between 1 and 30),
  admin boolean not null default false,
  cle_hash text not null unique,
  cree timestamptz not null default now()
);
create sequence kkm.rev;
-- un enregistrement par produit, repas, article, liste ou endroit ; d null = supprimé
create table kkm.objets(
  k text not null check (k in ('loc','lst','item','meal','shop')),
  id text not null check (id ~ '^[a-z0-9]{1,24}$'),
  d jsonb check (d is null or (jsonb_typeof(d) = 'object' and pg_column_size(d) < 6000)),
  rev bigint not null,
  par uuid references kkm.membres(id) on delete set null,
  maj timestamptz not null default now(),
  primary key (k, id)
);
create index objets_rev on kkm.objets(rev);
create index objets_par on kkm.objets(par);
alter table kkm.membres enable row level security;
alter table kkm.objets enable row level security;

create function kkm.hash(cle text) returns text language sql immutable set search_path = '' as
$$ select encode(extensions.digest(upper(regexp_replace(coalesce(cle,''), '[^A-Za-z0-9]', '', 'g')), 'sha256'), 'hex') $$;

-- 12 caractères sans ambiguïté (32^12, soit 60 bits)
create function kkm.nouvelle_cle() returns text language sql volatile set search_path = '' as
$$ select string_agg(substr('ABCDEFGHJKLMNPQRSTUVWXYZ23456789', (get_byte(b, i) & 31) + 1, 1), '' order by i)
   from (select extensions.gen_random_bytes(12) b) r, generate_series(0, 11) i $$;

create function kkm.qui(cle text, il_faut_admin boolean default false) returns kkm.membres
language plpgsql stable set search_path = '' as $$
declare m kkm.membres;
begin
  select * into m from kkm.membres where cle_hash = kkm.hash(cle);
  if m.id is null then raise exception 'cle_inconnue' using errcode = 'P0001'; end if;
  if il_faut_admin and not m.admin then raise exception 'reserve_admin' using errcode = 'P0001'; end if;
  return m;
end $$;

create function public.kkm_lire(cle text, depuis bigint default 0) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare m kkm.membres := kkm.qui(cle);
begin
  return jsonb_build_object('moi', jsonb_build_object('n', m.nom, 'adm', m.admin),
    'rev', (select coalesce(max(rev), 0) from kkm.objets),
    'o', (select coalesce(jsonb_agg(jsonb_build_object('k', k, 'id', id, 'd', d) order by rev), '[]')
          from kkm.objets where rev > depuis and (d is not null or depuis > 0)));
end $$;

create function public.kkm_ecrire(cle text, ops jsonb, depuis bigint default 0) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare m kkm.membres := kkm.qui(cle); op jsonb; v jsonb;
begin
  if jsonb_typeof(ops) is distinct from 'array' or jsonb_array_length(ops) > 500 then raise exception 'ops_invalides'; end if;
  perform pg_advisory_xact_lock(hashtext('kkm.objets'));  -- numéros de révision visibles dans l'ordre
  for op in select * from jsonb_array_elements(ops) loop
    if not m.admin and op->>'k' is distinct from 'shop' then raise exception 'reserve_admin'; end if;
    v := nullif(op->'d', 'null'::jsonb);
    if v is not null and op->>'k' = 'shop' then  -- « ajouté par » : décidé ici, pas par l'appareil
      v := v || jsonb_build_object('by', coalesce((select o.d->>'by' from kkm.objets o where o.k = 'shop' and o.id = op->>'id'), m.nom));
    end if;
    insert into kkm.objets as o (k, id, d, rev, par) values (op->>'k', op->>'id', v, nextval('kkm.rev'), m.id)
    on conflict (k, id) do update set d = excluded.d, rev = excluded.rev, par = excluded.par, maj = now();
  end loop;
  return public.kkm_lire(cle, depuis);
end $$;

create function public.kkm_membres(cle text) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare m kkm.membres := kkm.qui(cle, true);
begin
  return (select jsonb_agg(jsonb_build_object('id', id, 'n', nom, 'adm', admin, 'moi', id = m.id) order by cree) from kkm.membres);
end $$;

create function public.kkm_membre_ajouter(cle text, nom text, admin boolean default false) returns text
language plpgsql volatile security definer set search_path = '' as $$
declare m kkm.membres := kkm.qui(cle, true); c text := kkm.nouvelle_cle();
begin
  if (select count(*) from kkm.membres) >= 20 then raise exception 'trop_de_membres'; end if;
  insert into kkm.membres(nom, admin, cle_hash) values (trim(kkm_membre_ajouter.nom), kkm_membre_ajouter.admin, kkm.hash(c));
  return c;
end $$;

-- nouveau lien : l'ancien cesse de marcher
create function public.kkm_membre_lien(cle text, membre uuid) returns text
language plpgsql volatile security definer set search_path = '' as $$
declare m kkm.membres := kkm.qui(cle, true); c text := kkm.nouvelle_cle();
begin
  update kkm.membres set cle_hash = kkm.hash(c) where id = membre;
  if not found then raise exception 'membre_inconnu'; end if;
  return c;
end $$;

create function public.kkm_membre_retirer(cle text, membre uuid) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare m kkm.membres := kkm.qui(cle, true);
begin
  if membre = m.id then raise exception 'pas_soi_meme'; end if;
  delete from kkm.membres where id = membre;
end $$;

revoke all on all tables in schema kkm from public, anon, authenticated;
revoke all on all sequences in schema kkm from public, anon, authenticated;
revoke all on all functions in schema kkm from public, anon, authenticated;
do $$ declare f regprocedure; begin
  for f in select p.oid::regprocedure from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname like 'kkm\_%' loop
    execute format('revoke all on function %s from public, authenticated', f);
    execute format('grant execute on function %s to anon', f);
  end loop; end $$;

insert into kkm.objets(k, id, d, rev) values
 ('loc','f','{"n":"Frigo","t":"f","o":1}', nextval('kkm.rev')),
 ('loc','c','{"n":"Congélateur","t":"c","o":2}', nextval('kkm.rev')),
 ('loc','autre','{"n":"Autre","t":"p","o":2.5}', nextval('kkm.rev')),
 ('lst','m','{"n":"Marché","o":1}', nextval('kkm.rev')),
 ('lst','s','{"n":"Supermarché","o":2}', nextval('kkm.rev'));

-- Première personne, qui gère tout. Le résultat affiche son lien personnel : à garder pour elle.
-- Pour un autre prénom ou une autre adresse, changer 'Seb' et l'adresse ci-dessous.
with c as materialized (select kkm.nouvelle_cle() as k),
     m as (insert into kkm.membres(nom, admin, cle_hash) select 'Seb', true, kkm.hash(k) from c returning id)
select 'https://malikoom.github.io/keskonmange/#cle=' || c.k as ton_lien from c, m;
