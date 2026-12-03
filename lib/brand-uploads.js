import {getClient} from './client';
export async function uploadFont(file,restaurantId,family){
 if(!file)throw new Error('Selecciona una fuente.');
 const extension=file.name.split('.').pop()?.toLowerCase();
 if(!['woff2','woff','ttf','otf'].includes(extension))throw new Error('Admitimos WOFF2, WOFF, TTF y OTF.');
 if(file.size<12||file.size>2097152)throw new Error('La fuente debe pesar menos de 2 MB.');
 const h=new Uint8Array(await file.slice(0,4).arrayBuffer());
 const signature=String.fromCharCode(...h);
 if(!((extension==='woff2'&&signature==='wOF2')||(extension==='woff'&&signature==='wOFF')||(extension==='otf'&&signature==='OTTO')||(extension==='ttf'&&((h[0]===0&&h[1]===1&&h[2]===0&&h[3]===0)||signature==='true'))))throw new Error('El archivo no parece una fuente válida de ese formato.');
 const loaded=new FontFace('ML_upload_check',await file.arrayBuffer());try{await loaded.load();}catch{throw new Error('El navegador no puede leer esta fuente. Prueba con WOFF2.');}
 const c=getClient(),key=restaurantId+'/'+crypto.randomUUID()+'.'+extension;
 const type={woff2:'font/woff2',woff:'font/woff',ttf:'font/ttf',otf:'font/otf'}[extension];
 const {error}=await c.storage.from('mesalibre-fonts').upload(key,file,{contentType:type,upsert:false});
 if(error)throw new Error('No se pudo subir la fuente. Comprueba la actualización de la base de datos y el espacio.');
 const result=await c.from('brand_fonts').insert({restaurant_id:restaurantId,storage_key:key,family:family.trim().slice(0,80)||file.name.replace(/\.[^.]+$/,'').slice(0,80),extension,size_bytes:file.size}).select().single();
 if(result.error){await c.storage.from('mesalibre-fonts').remove([key]);throw new Error(result.error.message);}
 return result.data;
}
export function fontUrl(key){const c=getClient();return c&&key?c.storage.from('mesalibre-fonts').getPublicUrl(key).data.publicUrl:null;}
