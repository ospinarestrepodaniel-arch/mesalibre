import { createClient } from '@supabase/supabase-js';
let client;
export function getClient(){
 const url=process.env.NEXT_PUBLIC_SUPABASE_URL;const key=process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY;
 if(!url||!key)return null;
 if(!client)client=createClient(url,key);
 return client;
}
export function siteUrl(){const s=process.env.NEXT_PUBLIC_SITE_URL||'';return /^https:\/\//.test(s)?s.replace(/\/$/,''):'';}
export async function requireSession(){const c=getClient();if(!c)throw new Error('La conexión con Supabase todavía no está configurada.');const {data,error}=await c.auth.getSession();if(error||!data.session)throw new Error('Inicia sesión para continuar.');return {client:c,session:data.session};}
export async function adminRequest(path,options={}){const {session}=await requireSession();const response=await fetch('/api/admin'+path,{...options,headers:{'Content-Type':'application/json',Authorization:'Bearer '+session.access_token,...options.headers}});const data=await response.json();if(!response.ok)throw new Error(data.message||'No se pudo completar la operación.');return data;}
