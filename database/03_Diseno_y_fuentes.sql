-- MesaLibre 0.2 · Diseño de carta, fondos, fuentes propias y novedades.
-- Ejecutar UNA VEZ después de 01 y 02. No borra datos existentes.
begin;

do $$
begin
 if to_regclass('public.menu_designs') is not null then raise exception 'La actualización de diseño ya existe. No repitas este archivo; consulta al instalador.'; end if;
 if to_regprocedure('public.is_platform_admin()') is null or to_regclass('public.media_assets') is null or to_regprocedure('private.can_edit(uuid)') is null then raise exception 'Falta el esquema MesaLibre compatible. No borres tablas ni repitas 01 y 02.'; end if;
end; $$;

-- ---------- Fuentes propias ----------
create table public.brand_fonts (
 id uuid primary key default gen_random_uuid(),
 restaurant_id uuid not null references public.restaurants(id) on delete cascade,
 storage_key text not null unique,
 family text not null check(char_length(family) between 1 and 80),
 extension text not null check(extension in ('woff2','woff','ttf','otf')),
 size_bytes bigint not null check(size_bytes between 1 and 2097152),
 created_at timestamptz not null default now(),
 unique(id,restaurant_id),
 check(split_part(storage_key,'/',1)=restaurant_id::text and position('..' in storage_key)=0)
);
create index brand_fonts_by_restaurant on public.brand_fonts(restaurant_id);

-- ---------- Diseño por carta ----------
create table public.menu_designs (
 menu_id uuid not null,
 restaurant_id uuid not null,
 design jsonb not null default '{}'::jsonb,
 draft jsonb,
 published_at timestamptz,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 primary key(menu_id,restaurant_id),
 foreign key(menu_id,restaurant_id) references public.menus(id,restaurant_id) on delete cascade,
 check(pg_column_size(design)<=262144),
 check(draft is null or pg_column_size(draft)<=262144)
);

create table public.menu_design_versions (
 id bigserial primary key,
 restaurant_id uuid not null references public.restaurants(id) on delete cascade,
 menu_id uuid not null,
 design jsonb not null,
 created_at timestamptz not null default now()
);
create index menu_design_versions_recent on public.menu_design_versions(menu_id,created_at desc);

-- ---------- Validación del diseño (servidor) ----------
create function private.valid_design(p jsonb) returns jsonb language plpgsql immutable set search_path='' as $$
declare k text; v jsonb; n numeric; allowed text[];
begin
 if p is null or jsonb_typeof(p)<>'object' then raise exception 'Diseño no válido'; end if;
 if pg_column_size(p)>262144 then raise exception 'El diseño es demasiado grande'; end if;
 -- colores
 if jsonb_typeof(p->'colors')='object' then
  foreach k in array array['title','text','muted','accent','buttonText','card','border'] loop
   v=p->'colors'->k;
   if v is not null and (jsonb_typeof(v)<>'string' or v#>>'{}'!~*'^#[0-9a-f]{6}$') then raise exception 'Color % no válido',k; end if;
  end loop;
 end if;
 if jsonb_typeof(p->'background')='object' then
  v=p->'background'->'color'; if v is not null and v#>>'{}'!~*'^#[0-9a-f]{6}$' then raise exception 'Color de fondo no válido'; end if;
  v=p->'background'->'second'; if v is not null and v#>>'{}'!~*'^#[0-9a-f]{6}$' then raise exception 'Segundo color no válido'; end if;
  v=p->'background'->'mode'; if v is not null and v#>>'{}' not in('solid','gradient','image','texture') then raise exception 'Modo de fondo no válido'; end if;
  v=p->'background'->'overlay'; if v is not null then n=coalesce((v#>>'{}')::numeric,-1); if n<0 or n>95 then raise exception 'Sombra de fondo fuera de rango'; end if; end if;
 end if;
 -- tipografías
 if jsonb_typeof(p->'fonts')='object' then
  foreach k in array array['title','body'] loop
   v=p->'fonts'->k;
   if v is not null then
    if jsonb_typeof(v)<>'object' then raise exception 'Fuente % no válida',k; end if;
    n=coalesce((v->>'size')::numeric,0); if n<12 or n>72 then raise exception 'Tamaño de letra % fuera de rango',k; end if;
    n=coalesce((v->>'weight')::numeric,400); if n<100 or n>900 then raise exception 'Grosor % fuera de rango',k; end if;
    n=coalesce((v->>'spacing')::numeric,0); if n<-1 or n>6 then raise exception 'Espaciado % fuera de rango',k; end if;
    if char_length(coalesce(v->>'family',''))>80 then raise exception 'Nombre de fuente demasiado largo'; end if;
   end if;
  end loop;
 end if;
 -- estructura y movimiento
 if jsonb_typeof(p->'layout')='object' then
  v=p->'layout'->'type'; if v is not null and v#>>'{}' not in('list','cards','editorial') then raise exception 'Estilo de productos no válido'; end if;
  v=p->'layout'->'density'; if v is not null and v#>>'{}' not in('compact','comfortable','airy') then raise exception 'Densidad no válida'; end if;
  n=coalesce((p->'layout'->>'radius')::numeric,14); if n<0 or n>32 then raise exception 'Radio fuera de rango'; end if;
  n=coalesce((p->'layout'->>'columns')::numeric,3); if n<1 or n>4 then raise exception 'Columnas fuera de rango'; end if;
  n=coalesce((p->'layout'->>'cardOpacity')::numeric,95); if n<0 or n>100 then raise exception 'Transparencia fuera de rango'; end if;
 end if;
 if jsonb_typeof(p->'motion')='object' then
  v=p->'motion'->'effect'; if v is not null and v#>>'{}' not in('none','fade','slide') then raise exception 'Animación no válida'; end if;
 end if;
 -- portada y avisos
 if jsonb_typeof(p->'cover')='object' then
  v=p->'cover'->'mode'; if v is not null and v#>>'{}' not in('none','cover','announcement') then raise exception 'Portada no válida'; end if;
  if char_length(coalesce(p->'cover'->>'title',''))>160 or char_length(coalesce(p->'cover'->>'description',''))>600 then raise exception 'Texto de portada demasiado largo'; end if;
 end if;
 if p->'banners' is not null then
  if jsonb_typeof(p->'banners')<>'array' or jsonb_array_length(p->'banners')>12 then raise exception 'Máximo 12 banners por carta'; end if;
  if pg_column_size(p->'banners')>131072 then raise exception 'Los banners ocupan demasiado'; end if;
 end if;
 if p->'badges' is not null and jsonb_typeof(p->'badges')='object' then
  if char_length(coalesce(p->'badges'->>'newLabel',''))>30 or char_length(coalesce(p->'badges'->>'recommendedLabel',''))>30 then raise exception 'Etiquetas demasiado largas'; end if;
  if p->'badges'->'custom' is not null and jsonb_typeof(p->'badges'->'custom')='object' and (select count(*) from jsonb_object_keys(p->'badges'->'custom'))>500 then raise exception 'Demasiadas etiquetas personalizadas'; end if;
 end if;
 return p;
end; $$;
revoke all on function private.valid_design(jsonb) from public,anon,authenticated;

create function private.touch_design() returns trigger language plpgsql security definer set search_path='' as $$
begin
 new.design=private.valid_design(coalesce(new.design,'{}'::jsonb));
 if new.draft is not null then new.draft=private.valid_design(new.draft); end if;
 new.updated_at=now();
 if tg_op='UPDATE' and (new.restaurant_id<>old.restaurant_id or new.menu_id<>old.menu_id) then raise exception 'No se permite trasladar el diseño'; end if;
 if tg_op='INSERT' then
  insert into public.menu_design_versions(restaurant_id,menu_id,design) values(new.restaurant_id,new.menu_id,new.design);
 elsif new.design is distinct from old.design then
  insert into public.menu_design_versions(restaurant_id,menu_id,design) values(new.restaurant_id,new.menu_id,new.design);
  delete from public.menu_design_versions where menu_id=new.menu_id and id not in(select id from public.menu_design_versions where menu_id=new.menu_id order by created_at desc,id desc limit 20);
 end if;
 return new;
end; $$;
create trigger menu_designs_touch before insert or update on public.menu_designs for each row execute function private.touch_design();

create function private.enforce_font_limits() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if private.is_platform_admin() then return new; end if;
 perform 1 from public.restaurants where id=new.restaurant_id for update;
 if (select count(*) from public.brand_fonts where restaurant_id=new.restaurant_id)>=4 then raise exception 'Máximo 4 fuentes propias por restaurante'; end if;
 return new;
end; $$;
create trigger brand_fonts_limits before insert on public.brand_fonts for each row execute function private.enforce_font_limits();
revoke all on function private.enforce_font_limits() from public,anon,authenticated;

-- ---------- Seguridad ----------
alter table public.brand_fonts enable row level security;
alter table public.menu_designs enable row level security;
alter table public.menu_design_versions enable row level security;
revoke all on public.brand_fonts,public.menu_designs,public.menu_design_versions from public,anon;
grant select,insert on public.brand_fonts to authenticated;
grant select,insert,update on public.menu_designs to authenticated;
grant select on public.menu_design_versions to authenticated;
grant usage,select on sequence public.menu_design_versions_id_seq to authenticated;
revoke delete on public.menu_design_versions from authenticated;
create policy fonts_team_read on public.brand_fonts for select to authenticated using(private.has_role(restaurant_id,array['owner','manager','editor']));
create policy fonts_manage on public.brand_fonts for all to authenticated using(private.has_role(restaurant_id,array['owner','manager']) and private.can_edit(restaurant_id)) with check(private.has_role(restaurant_id,array['owner','manager']) and private.can_edit(restaurant_id));
create policy design_read on public.menu_designs for select to authenticated using(private.has_role(restaurant_id,array['owner','manager','editor']));
create policy design_write on public.menu_designs for all to authenticated using(private.has_role(restaurant_id,array['owner','manager']) and private.can_edit(restaurant_id)) with check(private.has_role(restaurant_id,array['owner','manager']) and private.can_edit(restaurant_id));
create policy design_versions_read on public.menu_design_versions for select to authenticated using(private.has_role(restaurant_id,array['owner','manager']));

-- Conserva permisos de la identidad existente para compatibilidad con la aplicación anterior.

-- Cuota de archivos propia incluye fuentes huérfanas; nunca reemplazar objetos.
create function private.can_upload_font(rid uuid) returns boolean language plpgsql volatile security definer set search_path='' as $$
begin
 if rid is null or not private.has_role(rid,array['owner','manager']) or not private.can_edit(rid) then return false; end if;
 perform 1 from public.restaurants where id=rid for update;
 return (select count(*) from storage.objects where bucket_id='mesalibre-fonts' and split_part(name,'/',1)=rid::text)<4;
end; $$;
revoke all on function private.can_upload_font(uuid) from public,anon;
grant execute on function private.can_upload_font(uuid) to authenticated;
-- ---------- Storage para fuentes ----------
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('mesalibre-fonts','mesalibre-fonts',true,2097152,array['font/woff2','font/woff','font/ttf','font/otf','application/font-woff','application/octet-stream'])
on conflict(id) do nothing;
create policy mesalibre_font_insert on storage.objects for insert to authenticated
with check(bucket_id='mesalibre-fonts' and name ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}\.(woff2|woff|ttf|otf)$' and private.can_upload_font(private.path_restaurant(name)));
create policy mesalibre_font_select on storage.objects for select to authenticated
using(bucket_id='mesalibre-fonts' and private.has_role(private.path_restaurant(name),array['owner','manager','editor']));
create policy mesalibre_font_delete on storage.objects for delete to authenticated
using(bucket_id='mesalibre-fonts' and private.can_edit(private.path_restaurant(name)));

-- ---------- Carta pública con diseño ----------
create or replace function public.get_public_menu(p_restaurant_slug text,p_menu_slug text default 'principal') returns jsonb
language sql stable security definer set search_path='' as $$
 select jsonb_build_object(
 'restaurant',jsonb_build_object('name',r.name,'slug',r.slug,'description',r.description,'currency',r.currency,
 'whatsapp',r.whatsapp,'primary_color',r.primary_color,'background_color',r.background_color,'accent_color',r.accent_color,
 'logo_storage_key',(select a.storage_key from public.media_assets a where a.id=r.logo_asset_id and a.restaurant_id=r.id)),
 'menu',jsonb_build_object('name',m.name,'slug',m.slug),
 'location',(select jsonb_build_object('name',l.name,'address',l.address) from public.locations l where l.id=m.location_id and l.restaurant_id=r.id and l.is_active),
 'design',(select jsonb_build_object('design',d.design,
 'assets',coalesce((select jsonb_agg(jsonb_build_object('id',a.id,'storage_key',a.storage_key)) from public.media_assets a where a.restaurant_id=r.id and position(a.id::text in d.design::text)>0),'[]'::jsonb),
 'fonts',coalesce((select jsonb_agg(jsonb_build_object('id',f.id,'storage_key',f.storage_key,'family',f.family,'extension',f.extension)) from public.brand_fonts f where f.restaurant_id=r.id and position(f.id::text in d.design::text)>0),'[]'::jsonb))
 from public.menu_designs d where d.menu_id=m.id and d.restaurant_id=r.id),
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
revoke all on function public.get_public_menu(text,text) from public;
grant execute on function public.get_public_menu(text,text) to anon,authenticated;

-- Publicar el diseño pendiente.
create function public.publish_menu_design(p_restaurant_id uuid,p_menu_id uuid) returns void language plpgsql security definer set search_path='' as $$
begin
 if not private.has_role(p_restaurant_id,array['owner','manager']) or not private.can_edit(p_restaurant_id) then raise exception 'Sin permiso para publicar el diseño'; end if;
 update public.menu_designs set design=coalesce(draft,design),draft=null,published_at=now() where restaurant_id=p_restaurant_id and menu_id=p_menu_id;
 if not found then raise exception 'Esta carta todavía no tiene diseño'; end if;
end; $$;
revoke all on function public.publish_menu_design(uuid,uuid) from public,anon;
grant execute on function public.publish_menu_design(uuid,uuid) to authenticated;

-- Restaurar una versión anterior al borrador.
create function public.restore_menu_design_version(p_restaurant_id uuid,p_version_id bigint) returns jsonb language plpgsql security definer set search_path='' as $$
declare v jsonb; mid uuid;
begin
 if not private.has_role(p_restaurant_id,array['owner','manager']) or not private.can_edit(p_restaurant_id) then raise exception 'Sin permiso para restaurar el diseño'; end if;
 select design,menu_id into v,mid from public.menu_design_versions where id=p_version_id and restaurant_id=p_restaurant_id;
 if v is null then raise exception 'Versión no encontrada'; end if;
 update public.menu_designs set draft=v where restaurant_id=p_restaurant_id and menu_id=mid;
 if not found then insert into public.menu_designs(restaurant_id,menu_id,design,draft) values(p_restaurant_id,mid,v,v); end if;
 return v;
end; $$;
revoke all on function public.restore_menu_design_version(uuid,bigint) from public,anon;
grant execute on function public.restore_menu_design_version(uuid,bigint) to authenticated;

-- Cualquier miembro del equipo puede borrar una fuente propia que ya no se use.
create function public.remove_brand_font(p_restaurant_id uuid,p_font_id uuid) returns text language plpgsql security definer set search_path='' as $$
declare k text;
begin
 if not private.has_role(p_restaurant_id,array['owner','manager']) or not private.can_edit(p_restaurant_id) then raise exception 'Sin permiso para borrar esta fuente'; end if;
 select storage_key into k from public.brand_fonts where id=p_font_id and restaurant_id=p_restaurant_id for update;
 if k is null then raise exception 'Fuente no encontrada'; end if;
 if exists(select 1 from public.menu_designs d where d.restaurant_id=p_restaurant_id and (position(p_font_id::text in d.design::text)>0 or position(p_font_id::text in coalesce(d.draft::text,''))>0)) or exists(select 1 from public.menu_design_versions v where v.restaurant_id=p_restaurant_id and position(p_font_id::text in v.design::text)>0) then raise exception 'La fuente está en uso en esta carta'; end if;
 delete from public.brand_fonts where id=p_font_id and restaurant_id=p_restaurant_id;
 return k;
end; $$;
revoke all on function public.remove_brand_font(uuid,uuid) from public,anon;
grant execute on function public.remove_brand_font(uuid,uuid) to authenticated;


-- Las imágenes de fondos, banners, portada y versiones anteriores no se eliminan accidentalmente.
create or replace function public.remove_unused_asset(p_restaurant_id uuid,p_asset_id uuid) returns text language plpgsql security definer set search_path='' as $$
declare file_key text;
begin
 if not private.can_edit(p_restaurant_id) then raise exception 'Sin permiso para borrar esta foto'; end if;
 perform 1 from public.restaurants where id=p_restaurant_id for update;
 select storage_key into file_key from public.media_assets where id=p_asset_id and restaurant_id=p_restaurant_id for update;
 if file_key is null then raise exception 'Foto no encontrada'; end if;
 if exists(select 1 from public.restaurants where id=p_restaurant_id and logo_asset_id=p_asset_id)
 or exists(select 1 from public.categories where restaurant_id=p_restaurant_id and banner_asset_id=p_asset_id)
 or exists(select 1 from public.product_images where restaurant_id=p_restaurant_id and asset_id=p_asset_id)
 or exists(select 1 from public.menu_designs d where d.restaurant_id=p_restaurant_id and (position(p_asset_id::text in d.design::text)>0 or position(p_asset_id::text in coalesce(d.draft::text,''))>0))
 or exists(select 1 from public.menu_design_versions v where v.restaurant_id=p_restaurant_id and position(p_asset_id::text in v.design::text)>0)
 then raise exception 'Esta foto se utiliza en una carta, borrador o versión del historial'; end if;
 delete from public.media_assets where id=p_asset_id and restaurant_id=p_restaurant_id;
 return file_key;
end; $$;
-- No borrar directamente metadatos para eludir la protección de referencias.
revoke delete on public.media_assets from authenticated;
-- Supabase Storage debe permitir retirar el objeto después de eliminar su ficha por RPC.
create function private.can_delete_brand_object(p_bucket text,p_name text) returns boolean language sql stable security definer set search_path='' as $$
 select private.can_edit(private.path_restaurant(p_name)) and
 case when p_bucket='mesalibre-fonts' then private.has_role(private.path_restaurant(p_name),array['owner','manager']) and not exists(select 1 from public.brand_fonts where storage_key=p_name)
 when p_bucket='mesalibre-images' then not exists(select 1 from public.media_assets where storage_key=p_name) else false end;
$$;
revoke all on function private.can_delete_brand_object(text,text) from public,anon;
grant execute on function private.can_delete_brand_object(text,text) to authenticated;
drop policy mesalibre_image_delete on storage.objects;
create policy mesalibre_image_delete on storage.objects for delete to authenticated using(bucket_id='mesalibre-images' and private.can_delete_brand_object(bucket_id,name));
drop policy mesalibre_font_delete on storage.objects;
create policy mesalibre_font_delete on storage.objects for delete to authenticated using(bucket_id='mesalibre-fonts' and private.can_delete_brand_object(bucket_id,name));
-- Rechazar referencias a fotos, fuentes y productos de otro restaurante en el diseño.
create function private.design_references() returns trigger language plpgsql security definer set search_path='' as $$
declare p jsonb; ref text; b jsonb;
begin
 perform 1 from public.restaurants where id=new.restaurant_id for update;
 foreach p in array array[new.design,new.draft] loop
  if p is null then continue; end if;
  foreach ref in array array[p->'background'->>'imageId',p->'cover'->>'imageId'] loop
   if coalesce(ref,'')<>'' and not exists(select 1 from public.media_assets where id::text=ref and restaurant_id=new.restaurant_id) then raise exception 'Imagen ajena o no encontrada'; end if;
  end loop;
  foreach ref in array array[p->'fonts'->'title'->>'fileId',p->'fonts'->'body'->>'fileId'] loop
   if coalesce(ref,'')<>'' and not exists(select 1 from public.brand_fonts where id::text=ref and restaurant_id=new.restaurant_id) then raise exception 'Fuente ajena o no encontrada'; end if;
  end loop;
  ref=p->'cover'->>'productId';
  if coalesce(ref,'')<>'' and not exists(select 1 from public.products where id::text=ref and restaurant_id=new.restaurant_id and menu_id=new.menu_id) then raise exception 'Producto destacado no encontrado en esta carta'; end if;
  for b in select value from jsonb_array_elements(coalesce(p->'banners','[]'::jsonb)) loop
   ref=b->>'imageId'; if coalesce(ref,'')<>'' and not exists(select 1 from public.media_assets where id::text=ref and restaurant_id=new.restaurant_id) then raise exception 'Imagen de banner ajena'; end if;
   ref=b->>'productId'; if coalesce(ref,'')<>'' and not exists(select 1 from public.products where id::text=ref and restaurant_id=new.restaurant_id and menu_id=new.menu_id) then raise exception 'Producto de banner ajeno'; end if;
   ref=b->>'categoryId'; if coalesce(ref,'')<>'' and not exists(select 1 from public.categories where id::text=ref and restaurant_id=new.restaurant_id and menu_id=new.menu_id) then raise exception 'Categoría de banner ajena'; end if;
  end loop;
 end loop;
 return new;
end; $$;
revoke all on function private.design_references(),private.touch_design() from public,anon,authenticated;
create trigger menu_designs_validate_refs before insert or update on public.menu_designs for each row execute function private.design_references();
grant all on public.brand_fonts,public.menu_designs,public.menu_design_versions to service_role;
grant usage,select on sequence public.menu_design_versions_id_seq to service_role;

commit;
