-- MesaLibre v0.1: ejecutar UNA VEZ después de 01_Esquema_inicial.sql.
begin;
create function public.is_platform_admin() returns boolean language sql stable security definer set search_path='' as $$ select private.is_platform_admin(); $$;
revoke all on function public.is_platform_admin() from public,anon;
grant execute on function public.is_platform_admin() to authenticated;

create or replace function public.create_restaurant(p_name text,p_slug text) returns uuid language plpgsql security definer set search_path='' as $$
declare rid uuid; uid uuid:=auth.uid();
begin
 if uid is null or not exists(select 1 from auth.users where id=uid and email_confirmed_at is not null) then raise exception 'Confirma tu correo antes de crear un restaurante'; end if;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(uid::text,17));
 if (select count(*) from public.restaurant_members where user_id=uid and role='owner')>=3 and not private.is_platform_admin() then raise exception 'El plan inicial admite hasta 3 restaurantes por propietario'; end if;
 if length(trim(p_name))<1 or trim(p_slug)!~'^[a-z0-9]+(-[a-z0-9]+)*$' or length(trim(p_slug)) not between 3 and 64 then raise exception 'Nombre o dirección no válidos'; end if;
 insert into public.restaurants(name,slug) values(trim(p_name),lower(trim(p_slug))) returning id into rid;
 insert into public.restaurant_members(restaurant_id,user_id,role) values(rid,uid,'owner');
 insert into public.menus(restaurant_id,name,slug) values(rid,'Menú','principal');
 insert into public.restaurant_subscriptions(restaurant_id) values(rid);
 insert into public.profiles(id,display_name) select uid,left(raw_user_meta_data->>'display_name',120) from auth.users where id=uid on conflict(id) do nothing;
 return rid;
end; $$;

-- Límites por restaurante, también en consultas directas a la base de datos.
create function private.enforce_limits() returns trigger language plpgsql security definer set search_path='' as $$
declare cap bigint; quantity bigint;
begin
 if private.is_platform_admin() then return new; end if;
 perform 1 from public.restaurants where id=new.restaurant_id for update;
 case tg_table_name when 'menus' then cap=5; when 'categories' then cap=50; when 'products' then cap=500; when 'product_variants' then cap=1500; when 'media_assets' then cap=200; when 'restaurant_members' then cap=10; else raise exception 'Tabla de cuota inesperada'; end case;
 execute format('select count(*) from public.%I where restaurant_id=$1',tg_table_name) into quantity using new.restaurant_id;
 if quantity>=cap then raise exception 'Se alcanzó el límite gratuito de % (% registros)',tg_table_name,cap; end if;
 if tg_table_name='media_assets' then
  if (select coalesce(sum(size_bytes),0) from public.media_assets where restaurant_id=new.restaurant_id)+new.size_bytes>104857600 then raise exception 'Límite de 100 MB de imágenes registradas'; end if;
 end if;
 return new;
end; $$;
do $$ declare t text; begin foreach t in array array['menus','categories','products','product_variants','media_assets','restaurant_members'] loop execute format('create trigger enforce_free_limits before insert on public.%I for each row execute function private.enforce_limits()',t); end loop; end $$;
-- Reservar la fila del restaurante evita operaciones de cuota simultáneas para el mismo negocio.
-- Storage limita cada objeto a 5 MB y hasta 40 archivos por restaurante, incluyendo huérfanos.
create function private.can_upload(rid uuid) returns boolean language plpgsql volatile security definer set search_path='' as $$
begin
 if rid is null or not private.can_edit(rid) then return false; end if;
 perform 1 from public.restaurants where id=rid for update;
 return (select count(*) from storage.objects where bucket_id='mesalibre-images' and split_part(name,'/',1)=rid::text)<40;
end; $$;
revoke all on function private.can_upload(uuid) from public,anon;
grant execute on function private.can_upload(uuid) to authenticated;
drop policy mesalibre_image_insert on storage.objects;
create policy mesalibre_image_insert on storage.objects for insert to authenticated with check(bucket_id='mesalibre-images' and name ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}\.webp$' and private.can_upload(private.path_restaurant(name)));
-- No sobrescribir objetos: cada foto nueva recibe una dirección distinta.
drop policy mesalibre_image_update on storage.objects;

create function public.set_product_options(p_restaurant_id uuid,p_product_id uuid,p_variants jsonb,p_allergens text[]) returns void language plpgsql security definer set search_path='' as $$
declare v jsonb; n integer:=0;
begin
 if not private.can_edit(p_restaurant_id) then raise exception 'Sin permiso para editar este restaurante'; end if;
 perform 1 from public.restaurants where id=p_restaurant_id for update;
 if not exists(select 1 from public.products where id=p_product_id and restaurant_id=p_restaurant_id) then raise exception 'Producto no válido'; end if;
 if jsonb_typeof(p_variants) is distinct from 'array' or jsonb_array_length(p_variants)>20 or coalesce(cardinality(p_allergens),0)>30 then raise exception 'Opciones no válidas o demasiadas presentaciones'; end if;
 delete from public.product_variants where restaurant_id=p_restaurant_id and product_id=p_product_id;
 for v in select value from jsonb_array_elements(p_variants) loop
  insert into public.product_variants(restaurant_id,product_id,name,price,is_visible,is_available,sort_order) values(p_restaurant_id,p_product_id,trim(v->>'name'),(v->>'price')::numeric,true,coalesce((v->>'is_available')::boolean,true),n); n=n+1;
 end loop;
 delete from public.product_allergens where restaurant_id=p_restaurant_id and product_id=p_product_id;
 insert into public.product_allergens(restaurant_id,product_id,allergen_code) select p_restaurant_id,p_product_id,code from unnest(p_allergens) as code group by code;
end; $$;
revoke all on function public.set_product_options(uuid,uuid,jsonb,text[]) from public,anon;
grant execute on function public.set_product_options(uuid,uuid,jsonb,text[]) to authenticated;

create table public.restaurant_invitations (
 id uuid primary key default gen_random_uuid(),restaurant_id uuid not null references public.restaurants(id) on delete cascade,
 invited_email text not null check(length(invited_email)<=254),role text not null check(role in('owner','manager','editor')),
 invited_by uuid not null references auth.users(id),expires_at timestamptz not null default now()+interval '7 days',
 created_at timestamptz not null default now(),unique(restaurant_id,invited_email)
);
alter table public.restaurant_invitations enable row level security;
revoke all on public.restaurant_invitations from public,anon,authenticated;
grant select,delete on public.restaurant_invitations to authenticated;
grant all on public.restaurant_invitations to service_role;
create policy invitation_owner_read on public.restaurant_invitations for select to authenticated using(private.has_role(restaurant_id,array['owner']));
create policy invitation_owner_delete on public.restaurant_invitations for delete to authenticated using(private.has_role(restaurant_id,array['owner']) and private.can_edit(restaurant_id));
create function public.invite_restaurant_member(p_restaurant_id uuid,p_email text,p_role text) returns void language plpgsql security definer set search_path='' as $$
begin
 if not private.has_role(p_restaurant_id,array['owner']) or not private.can_edit(p_restaurant_id) then raise exception 'Solo un propietario activo puede invitar'; end if;
 perform 1 from public.restaurants where id=p_restaurant_id for update;
 if p_role not in('owner','manager','editor') or trim(p_email)!~'^[^\s@]+@[^\s@]+\.[^\s@]+$' then raise exception 'Correo o permiso inválidos'; end if;
 delete from public.restaurant_invitations where restaurant_id=p_restaurant_id and expires_at<now();
 if (select count(*) from public.restaurant_invitations where restaurant_id=p_restaurant_id)>=10 then raise exception 'Máximo de 10 invitaciones pendientes'; end if;
 insert into public.restaurant_invitations(restaurant_id,invited_email,role,invited_by) values(p_restaurant_id,lower(trim(p_email)),p_role,auth.uid()) on conflict(restaurant_id,invited_email) do update set role=excluded.role,expires_at=now()+interval '7 days',invited_by=excluded.invited_by;
end; $$;
create function public.claim_restaurant_invitations() returns integer language plpgsql security definer set search_path='' as $$
declare mail text; invitation record; quantity integer:=0;
begin
 select lower(email) into mail from auth.users where id=auth.uid() and email_confirmed_at is not null;
 if mail is null then return 0; end if;
 for invitation in select i.* from public.restaurant_invitations i join public.restaurants r on r.id=i.restaurant_id where i.invited_email=mail and i.expires_at>now() and r.status='active' order by i.restaurant_id for update of i loop
  perform 1 from public.restaurants where id=invitation.restaurant_id for update;
  if not exists(select 1 from public.restaurant_members where restaurant_id=invitation.restaurant_id and user_id=auth.uid()) then
   if (select count(*) from public.restaurant_members where restaurant_id=invitation.restaurant_id)<10 then
    insert into public.restaurant_members(restaurant_id,user_id,role) values(invitation.restaurant_id,auth.uid(),invitation.role);quantity=quantity+1;
   else continue; end if;
  end if;
  delete from public.restaurant_invitations where id=invitation.id;
 end loop;
 return quantity;
end; $$;
revoke all on function public.invite_restaurant_member(uuid,text,text),public.claim_restaurant_invitations() from public,anon;
grant execute on function public.invite_restaurant_member(uuid,text,text),public.claim_restaurant_invitations() to authenticated;
-- Suspensión también bloquea cambios directos de miembros.
drop policy members_owner_write on public.restaurant_members;
create policy members_owner_write on public.restaurant_members for all to authenticated using(private.has_role(restaurant_id,array['owner']) and private.can_edit(restaurant_id)) with check(private.has_role(restaurant_id,array['owner']) and private.can_edit(restaurant_id));
revoke all on function private.enforce_limits() from public,anon,authenticated;
update public.plans set limits='{"restaurants_per_owner":3,"menus":5,"categories":50,"products":500,"variants":1500,"members":10,"storage_objects":40,"registered_media_bytes":104857600}'::jsonb where code='free';
-- Borrar únicamente un archivo sin referencias, en una operación transaccional.
create function public.remove_unused_asset(p_restaurant_id uuid,p_asset_id uuid) returns text language plpgsql security definer set search_path='' as $$
declare file_key text;
begin
 if not private.can_edit(p_restaurant_id) then raise exception 'Sin permiso para borrar esta foto'; end if;
 select storage_key into file_key from public.media_assets where id=p_asset_id and restaurant_id=p_restaurant_id for update;
 if file_key is null then raise exception 'Foto no encontrada'; end if;
 if exists(select 1 from public.restaurants where id=p_restaurant_id and logo_asset_id=p_asset_id) or exists(select 1 from public.categories where restaurant_id=p_restaurant_id and banner_asset_id=p_asset_id) or exists(select 1 from public.product_images where restaurant_id=p_restaurant_id and asset_id=p_asset_id) then raise exception 'Esta foto todavía se utiliza en la carta'; end if;
 delete from public.media_assets where id=p_asset_id and restaurant_id=p_restaurant_id;
 return file_key;
end; $$;
revoke all on function public.remove_unused_asset(uuid,uuid) from public,anon;
grant execute on function public.remove_unused_asset(uuid,uuid) to authenticated;
-- La información técnica de un archivo registrado no se altera desde el navegador.
revoke update on public.media_assets from authenticated;
grant update(alt_text) on public.media_assets to authenticated;
commit;
