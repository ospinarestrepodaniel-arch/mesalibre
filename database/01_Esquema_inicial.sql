-- MesaLibre: esquema inicial para PostgreSQL / Supabase.
-- Instalación inicial en un proyecto nuevo. No ejecutar repetidamente en producción.
-- No activa cobros ni conecta servicios externos. Requiere Supabase Auth y Storage.
begin;
-- Comprobaciones iniciales: ejecutar desde el SQL Editor del proyecto Supabase.
do $$
declare t text;
begin
 if to_regclass('auth.users') is null or to_regclass('storage.objects') is null or to_regclass('storage.buckets') is null then
  raise exception 'Este script requiere un proyecto Supabase con Auth y Storage disponibles';
 end if;
 foreach t in array array['profiles','restaurants','restaurant_members','locations','menus','categories','products','product_variants','media_assets','product_images','allergens','product_allergens','plans','restaurant_subscriptions','audit_events'] loop
  if to_regclass('public.' || t) is not null then
   raise exception 'La tabla public.% ya existe. Usa un proyecto nuevo o prepara una migración; este script no borra datos.', t;
  end if;
 end loop;
end $$;
create schema if not exists private;
revoke all on schema private from public;
grant usage on schema private to authenticated;

create table public.profiles (
 id uuid primary key references auth.users(id) on delete cascade,
 display_name text check (char_length(display_name) <= 120),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create table public.restaurants (
 id uuid primary key default gen_random_uuid(),
 name text not null check (char_length(name) between 1 and 160),
 slug text not null unique check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$' and char_length(slug) between 3 and 64),
 description text not null default '' check (char_length(description)<=3000),
 status text not null default 'active' check(status in ('active','suspended','archived')),
 currency text not null default 'COP' check(currency ~ '^[A-Z]{3}$'),
 timezone text not null default 'America/Bogota',
 whatsapp text check (whatsapp ~ '^\+[1-9][0-9]{7,14}$'),
 primary_color text not null default '#234F3D' check(primary_color ~ '^#[0-9A-Fa-f]{6}$'),
 background_color text not null default '#F7F3EA' check(background_color ~ '^#[0-9A-Fa-f]{6}$'),
 accent_color text not null default '#C66B4E' check(accent_color ~ '^#[0-9A-Fa-f]{6}$'),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create table private.platform_admins (
 user_id uuid primary key references auth.users(id) on delete cascade,
 created_at timestamptz not null default now()
);
create table public.restaurant_members (
 restaurant_id uuid not null references public.restaurants(id) on delete cascade,
 user_id uuid not null references auth.users(id) on delete restrict,
 role text not null check(role in ('owner','manager','editor')),
 created_at timestamptz not null default now(),
 primary key(restaurant_id,user_id)
);
create index restaurant_members_by_user on public.restaurant_members(user_id,restaurant_id);
create table public.locations (
 id uuid primary key default gen_random_uuid(),
 restaurant_id uuid not null references public.restaurants(id) on delete cascade,
 name text not null check(char_length(name) between 1 and 120),
 address text not null default '' check(char_length(address)<=500),
 is_active boolean not null default true,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 unique(id,restaurant_id)
);
create table public.menus (
 id uuid primary key default gen_random_uuid(),
 restaurant_id uuid not null references public.restaurants(id) on delete cascade,
 location_id uuid,
 name text not null check(char_length(name) between 1 and 120),
 slug text not null default 'principal' check(slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$' and char_length(slug)<=64),
 publication_status text not null default 'draft' check(publication_status in ('draft','published','hidden')),
 sort_order integer not null default 0,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 unique(id,restaurant_id), unique(restaurant_id,slug),
 foreign key(location_id,restaurant_id) references public.locations(id,restaurant_id)
);
create table public.categories (
 id uuid primary key default gen_random_uuid(),
 restaurant_id uuid not null references public.restaurants(id) on delete cascade,
 menu_id uuid not null,
 name text not null check(char_length(name) between 1 and 120),
 description text not null default '' check(char_length(description)<=2000),
 sort_order integer not null default 0, is_visible boolean not null default true,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 foreign key(menu_id,restaurant_id) references public.menus(id,restaurant_id) on delete cascade,
 unique(id,restaurant_id,menu_id)
);
create table public.products (
 id uuid primary key default gen_random_uuid(),
 restaurant_id uuid not null references public.restaurants(id) on delete cascade,
 menu_id uuid not null, category_id uuid not null,
 name text not null check(char_length(name) between 1 and 180),
 description text not null default '' check(char_length(description)<=5000),
 price numeric(12,2) not null check(price>=0),
 availability text not null default 'available' check(availability in ('available','sold_out')),
 is_visible boolean not null default true,
 is_recommended boolean not null default false, is_new boolean not null default false,
 sort_order integer not null default 0,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 foreign key(category_id,restaurant_id,menu_id) references public.categories(id,restaurant_id,menu_id) on delete cascade,
 unique(id,restaurant_id)
);
create table public.product_variants (
 id uuid primary key default gen_random_uuid(), restaurant_id uuid not null,
 product_id uuid not null, name text not null check(char_length(name) between 1 and 120),
 price numeric(12,2) not null check(price>=0),
 is_visible boolean not null default true, is_available boolean not null default true,
 sort_order integer not null default 0,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 foreign key(product_id,restaurant_id) references public.products(id,restaurant_id) on delete cascade,
 unique(product_id,name)
);
create table public.media_assets (
 id uuid primary key default gen_random_uuid(),
 restaurant_id uuid not null references public.restaurants(id) on delete cascade,
 storage_key text not null unique,
 alt_text text not null default '' check(char_length(alt_text)<=300),
 content_type text not null check(content_type in ('image/jpeg','image/png','image/webp')),
 size_bytes bigint not null check(size_bytes between 1 and 5242880),
 created_at timestamptz not null default now(),
 unique(id,restaurant_id),
 check(split_part(storage_key,'/',1)=restaurant_id::text and position('..' in storage_key)=0)
);
create table public.product_images (
 restaurant_id uuid not null, product_id uuid not null, asset_id uuid not null,
 sort_order integer not null default 0,
 primary key(product_id,asset_id),
 foreign key(product_id,restaurant_id) references public.products(id,restaurant_id) on delete cascade,
 foreign key(asset_id,restaurant_id) references public.media_assets(id,restaurant_id) on delete cascade
);
-- Logos y banners reutilizan los mismos archivos, con referencias del mismo restaurante.
alter table public.restaurants add column logo_asset_id uuid;
alter table public.restaurants add constraint restaurant_logo_tenant_fk foreign key(logo_asset_id,id) references public.media_assets(id,restaurant_id);
alter table public.categories add column banner_asset_id uuid;
alter table public.categories add constraint category_banner_tenant_fk foreign key(banner_asset_id,restaurant_id) references public.media_assets(id,restaurant_id);
create table public.allergens (
 code text primary key check(code ~ '^[a-z_]+$'), name text not null
);
insert into public.allergens(code,name) values
 ('gluten','Gluten'),('milk','Leche'),('eggs','Huevo'),('peanuts','Maní'),('nuts','Frutos secos'),
 ('soy','Soja'),('fish','Pescado'),('shellfish','Crustáceos'),('sesame','Sésamo');
create table public.product_allergens (
 restaurant_id uuid not null, product_id uuid not null,
 allergen_code text not null references public.allergens(code),
 primary key(product_id,allergen_code),
 foreign key(product_id,restaurant_id) references public.products(id,restaurant_id) on delete cascade
);
create table public.plans (
 code text primary key, name text not null,
 is_active boolean not null default true,
 monthly_price numeric(12,2) not null check(monthly_price>=0), currency text not null check(currency ~ '^[A-Z]{3}$'),
 limits jsonb not null default '{}' check(jsonb_typeof(limits)='object')
);
insert into public.plans(code,name,monthly_price,currency) values('free','Gratuito',0,'COP');
create table public.restaurant_subscriptions (
 restaurant_id uuid primary key references public.restaurants(id) on delete cascade,
 plan_code text not null default 'free' references public.plans(code),
 status text not null default 'free' check(status in ('free','trial','active','past_due','cancelled')),
 starts_at timestamptz not null default now(), ends_at timestamptz,
 provider text, provider_subscription_id text unique,
 updated_at timestamptz not null default now(),
 check(ends_at is null or ends_at>starts_at),
 check((provider is null)=(provider_subscription_id is null))
);
create table public.audit_events (
 id bigint generated always as identity primary key,
 restaurant_id uuid not null references public.restaurants(id) on delete cascade,
 actor_id uuid references auth.users(id) on delete set null,
 entity_type text not null, entity_id uuid not null, action text not null,
 created_at timestamptz not null default now()
);
create index menus_public_lookup on public.menus(restaurant_id,slug,publication_status);
create index categories_menu_order on public.categories(restaurant_id,menu_id,sort_order,id);
create index products_category_order on public.products(restaurant_id,category_id,sort_order,id);
create index variants_product_order on public.product_variants(restaurant_id,product_id,sort_order,id);
create index media_by_restaurant on public.media_assets(restaurant_id);
create index audit_by_restaurant on public.audit_events(restaurant_id,created_at desc);

-- Helpers de acceso: nunca confiar en un role o restaurant_id enviado por el navegador.
create function private.is_platform_admin() returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from private.platform_admins where user_id=auth.uid());
$$;
create function private.has_role(rid uuid, allowed_roles text[]) returns boolean language sql stable security definer set search_path='' as $$
 select private.is_platform_admin() or exists(
 select 1 from public.restaurant_members where restaurant_id=rid and user_id=auth.uid() and role=any(allowed_roles));
$$;
create function private.can_edit(rid uuid) returns boolean language sql stable security definer set search_path='' as $$
 select private.is_platform_admin() or (private.has_role(rid,array['owner','manager','editor']) and
 exists(select 1 from public.restaurants where id=rid and status='active'));
$$;
create function private.touch_updated_at() returns trigger language plpgsql set search_path='' as $$
 begin new.updated_at=now(); return new; end;
$$;
-- El UUID del restaurante de una fila nunca se puede mover a otro negocio.
create function private.keep_tenant() returns trigger language plpgsql set search_path='' as $$
 begin if new.restaurant_id is distinct from old.restaurant_id then raise exception 'No se permite trasladar datos entre restaurantes'; end if; return new; end;
$$;
create function private.keep_owner() returns trigger language plpgsql security definer set search_path='' as $$
 begin
 if old.role='owner' and (tg_op='DELETE' or (tg_op='UPDATE' and (new.role<>'owner' or new.user_id<>old.user_id))) then
  perform 1 from public.restaurants where id=old.restaurant_id for update;
  if exists(select 1 from public.restaurants where id=old.restaurant_id) and not exists(
   select 1 from public.restaurant_members where restaurant_id=old.restaurant_id and role='owner' and user_id<>old.user_id
  ) then raise exception 'Debe mantenerse al menos un propietario. Añade otro antes de retirar este acceso.'; end if;
 end if;
 if tg_op='DELETE' then return old; else return new; end if;
 end;
$$;
create trigger prevent_last_owner before update or delete on public.restaurant_members for each row execute function private.keep_owner();
create function private.log_change() returns trigger language plpgsql security definer set search_path='' as $$
 declare row_data jsonb; rid uuid; eid uuid;
 begin
 if tg_op='DELETE' then row_data=to_jsonb(old); else row_data=to_jsonb(new); end if;
 rid=(row_data->>'restaurant_id')::uuid; eid=(row_data->>'id')::uuid;
 -- No copiar descripciones, emails ni datos completos al registro de auditoría.
 if exists(select 1 from public.restaurants where id=rid) then
 insert into public.audit_events(restaurant_id,actor_id,entity_type,entity_id,action) values(rid,auth.uid(),tg_table_name,eid,tg_op);
 end if;
 if tg_op='DELETE' then return old; else return new; end if;
 end;
$$;

do $$ declare t text; begin
 foreach t in array array['profiles','restaurants','locations','menus','categories','products','product_variants','restaurant_subscriptions'] loop
 execute format('create trigger touch_updated_at before update on public.%I for each row execute function private.touch_updated_at()',t);
 end loop;
 foreach t in array array['restaurant_members','locations','menus','categories','products','product_variants','media_assets','product_images','product_allergens','restaurant_subscriptions'] loop
 execute format('create trigger keep_tenant before update on public.%I for each row execute function private.keep_tenant()',t);
 end loop;
 foreach t in array array['locations','menus','categories','products','product_variants','media_assets'] loop
 execute format('create trigger audit_change after insert or update or delete on public.%I for each row execute function private.log_change()',t);
 end loop;
end $$;

-- RLS: los visitantes no consultan las tablas internas. Usan la función pública inferior.
do $$ declare t text; begin
 foreach t in array array['profiles','restaurants','restaurant_members','locations','menus','categories','products','product_variants','media_assets','product_images','allergens','product_allergens','plans','restaurant_subscriptions','audit_events'] loop
 execute format('alter table public.%I enable row level security',t);
 execute format('revoke all on public.%I from anon, authenticated',t);
 end loop;
end $$;
alter table private.platform_admins enable row level security;
create policy own_profile on public.profiles for all to authenticated using(id=auth.uid()) with check(id=auth.uid());
grant select,insert,update,delete on public.profiles to authenticated;
create policy restaurant_read on public.restaurants for select to authenticated using(private.has_role(id,array['owner','manager','editor']));
create policy restaurant_update on public.restaurants for update to authenticated using(private.has_role(id,array['owner','manager']) and (status='active' or private.is_platform_admin())) with check(private.has_role(id,array['owner','manager']));
grant select on public.restaurants to authenticated;
-- status, slug y moneda no se cambian directamente: evita reactivar negocios suspendidos o romper QRs/precios.
grant update(name,description,whatsapp,timezone,primary_color,background_color,accent_color,logo_asset_id) on public.restaurants to authenticated;
create policy members_read on public.restaurant_members for select to authenticated using(private.has_role(restaurant_id,array['owner','manager','editor']));
create policy members_owner_write on public.restaurant_members for all to authenticated using(private.has_role(restaurant_id,array['owner'])) with check(private.has_role(restaurant_id,array['owner']));
grant select,insert,update,delete on public.restaurant_members to authenticated;
do $$ declare t text; begin
 foreach t in array array['locations','menus','categories','products','product_variants','media_assets','product_images','product_allergens'] loop
 execute format('create policy team_read on public.%I for select to authenticated using(private.has_role(restaurant_id,array[''owner'',''manager'',''editor'']))',t);
 execute format('create policy team_insert on public.%I for insert to authenticated with check(private.can_edit(restaurant_id))',t);
 execute format('create policy team_update on public.%I for update to authenticated using(private.can_edit(restaurant_id)) with check(private.can_edit(restaurant_id))',t);
 execute format('create policy team_delete on public.%I for delete to authenticated using(private.can_edit(restaurant_id))',t);
 execute format('grant select,insert,update,delete on public.%I to authenticated',t);
 end loop;
end $$;
-- El menú conserva su dirección aunque cambie el título.
revoke update on public.menus from authenticated;
grant update(name,location_id,publication_status,sort_order,updated_at) on public.menus to authenticated;
create policy allergens_read on public.allergens for select to authenticated using(true);
create policy active_plans_read on public.plans for select to authenticated using(is_active);
grant select on public.allergens,public.plans to authenticated;
create policy subscription_read on public.restaurant_subscriptions for select to authenticated using(private.has_role(restaurant_id,array['owner','manager']));
create policy audit_read on public.audit_events for select to authenticated using(private.has_role(restaurant_id,array['owner','manager']));
grant select on public.restaurant_subscriptions,public.audit_events to authenticated;

-- Alta transaccional: crea restaurante + propietario + carta en borrador + plan gratuito.
create function public.create_restaurant(p_name text,p_slug text) returns uuid language plpgsql security definer set search_path='' as $$
 declare rid uuid; uid uuid:=auth.uid();
 begin
 if uid is null then raise exception 'Debes iniciar sesión'; end if;
 insert into public.restaurants(name,slug) values(trim(p_name),lower(trim(p_slug))) returning id into rid;
 insert into public.restaurant_members(restaurant_id,user_id,role) values(rid,uid,'owner');
 insert into public.menus(restaurant_id,name,slug) values(rid,'Menú','principal');
 insert into public.restaurant_subscriptions(restaurant_id) values(rid);
 return rid;
 end;
$$;
-- Contrato público con una lista explícita de campos. Sin miembros, facturación ni auditoría.
create function public.get_public_menu(p_restaurant_slug text,p_menu_slug text default 'principal') returns jsonb
language sql stable security definer set search_path='' as $$
 select jsonb_build_object(
 'restaurant',jsonb_build_object('name',r.name,'slug',r.slug,'description',r.description,'currency',r.currency,
 'whatsapp',r.whatsapp,'primary_color',r.primary_color,'background_color',r.background_color,'accent_color',r.accent_color,
 'logo_storage_key',(select a.storage_key from public.media_assets a where a.id=r.logo_asset_id and a.restaurant_id=r.id)),
 'menu',jsonb_build_object('name',m.name,'slug',m.slug),
 'location',(select jsonb_build_object('name',l.name,'address',l.address) from public.locations l where l.id=m.location_id and l.restaurant_id=r.id and l.is_active),
 'categories',coalesce((select jsonb_agg(jsonb_build_object(
 'id',c.id,'name',c.name,'description',c.description,
 'banner_storage_key',(select a.storage_key from public.media_assets a where a.id=c.banner_asset_id and a.restaurant_id=r.id),
 'products',coalesce((select jsonb_agg(jsonb_build_object(
 'id',p.id,'name',p.name,'description',p.description,'price',p.price,'availability',p.availability,
 'is_new',p.is_new,'is_recommended',p.is_recommended,
 'variants',coalesce((select jsonb_agg(jsonb_build_object('id',v.id,'name',v.name,'price',v.price,'is_available',v.is_available) order by v.sort_order,v.id) from public.product_variants v where v.product_id=p.id and v.restaurant_id=r.id and v.is_visible),'[]'::jsonb),
 'images',coalesce((select jsonb_agg(jsonb_build_object('storage_key',a.storage_key,'alt_text',a.alt_text) order by pi.sort_order,a.id) from public.product_images pi join public.media_assets a on a.id=pi.asset_id and a.restaurant_id=pi.restaurant_id where pi.product_id=p.id and pi.restaurant_id=r.id),'[]'::jsonb),
 'allergens',coalesce((select jsonb_agg(jsonb_build_object('code',a.code,'name',a.name) order by a.code) from public.product_allergens pa join public.allergens a on a.code=pa.allergen_code where pa.product_id=p.id and pa.restaurant_id=r.id),'[]'::jsonb)
 ) order by p.sort_order,p.id) from public.products p where p.category_id=c.id and p.restaurant_id=r.id and p.menu_id=m.id and p.is_visible),'[]'::jsonb)
 ) order by c.sort_order,c.id) from public.categories c where c.menu_id=m.id and c.restaurant_id=r.id and c.is_visible),'[]'::jsonb)
 )
 from public.restaurants r join public.menus m on m.restaurant_id=r.id
 where r.slug=p_restaurant_slug and r.status='active' and m.slug=p_menu_slug and m.publication_status='published'
 and (m.location_id is null or exists(select 1 from public.locations l where l.id=m.location_id and l.restaurant_id=r.id and l.is_active));
$$;
-- Cerrar la ejecución implícita de funciones. Solo abrir las necesarias.
revoke all on all functions in schema private from public,anon,authenticated;
grant execute on function private.is_platform_admin(),private.has_role(uuid,text[]),private.can_edit(uuid) to authenticated;
revoke all on function public.create_restaurant(text,text) from public,anon;
grant execute on function public.create_restaurant(text,text) to authenticated;
revoke all on function public.get_public_menu(text,text) from public;
grant execute on function public.get_public_menu(text,text) to anon,authenticated;
-- Las operaciones administrativas se realizan solo desde servidor seguro/service_role.
grant usage on schema private to service_role;
grant all on all tables in schema private to service_role;
grant all on public.profiles,public.restaurants,public.restaurant_members,public.locations,public.menus,public.categories,public.products,public.product_variants,public.media_assets,public.product_images,public.allergens,public.product_allergens,public.plans,public.restaurant_subscriptions,public.audit_events to service_role;
grant usage,select on sequence public.audit_events_id_seq to service_role;

-- Imágenes públicas de la carta: nunca subir documentos privados a este contenedor.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('mesalibre-images','mesalibre-images',true,5242880,array['image/jpeg','image/png','image/webp']);
create function private.path_restaurant(p_path text) returns uuid language sql immutable set search_path='' as $$
 select case when split_part(p_path,'/',1) ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then split_part(p_path,'/',1)::uuid else null end;
$$;
revoke all on function private.path_restaurant(text) from public,anon;
grant execute on function private.path_restaurant(text) to authenticated;
create policy mesalibre_image_insert on storage.objects for insert to authenticated
with check(bucket_id='mesalibre-images' and position('..' in name)=0 and private.can_edit(private.path_restaurant(name)));
create policy mesalibre_image_select on storage.objects for select to authenticated
using(bucket_id='mesalibre-images' and private.has_role(private.path_restaurant(name),array['owner','manager','editor']));
create policy mesalibre_image_update on storage.objects for update to authenticated
using(bucket_id='mesalibre-images' and private.can_edit(private.path_restaurant(name)))
with check(bucket_id='mesalibre-images' and position('..' in name)=0 and private.can_edit(private.path_restaurant(name)));
create policy mesalibre_image_delete on storage.objects for delete to authenticated
using(bucket_id='mesalibre-images' and private.can_edit(private.path_restaurant(name)));
commit;
