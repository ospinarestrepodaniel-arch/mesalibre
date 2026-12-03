'use client';
import {useEffect,useState} from 'react';
import {isScheduledActive} from '../lib/design.mjs';
const seen=new Set();
export function Promotion({item,assets=[],className='',onNavigate}){
 const image=assets.find(a=>a.id===item.imageId)?.url;
 if(!image&&!item.title&&!item.description)return null;
 return <section className={'design-promotion '+className}>{image&&<img src={image} alt={item.title||'Imagen destacada'} loading={className==='design-cover'?'eager':'lazy'}/>}<div>{item.title&&<h2>{item.title}</h2>}{item.description&&<p>{item.description}</p>}{item.productId&&<button className="button small" onClick={()=>onNavigate(item.productId)}>{item.button||'Ver producto'}</button>}</div></section>;
}
export function WelcomeAnnouncement({item,assets,identity,onNavigate,preview=false}){
 const [open,setOpen]=useState(false);
 const key=identity+':'+JSON.stringify(item);
 useEffect(()=>{if(item.mode==='announcement'&&isScheduledActive(item)&&(!seen.has(key)||preview)){setOpen(true);if(!preview)seen.add(key);}else setOpen(false);},[key,preview]);
 useEffect(()=>{if(!open)return;const listener=e=>{if(e.key==='Escape')setOpen(false);};window.addEventListener('keydown',listener);return ()=>window.removeEventListener('keydown',listener);},[open]);
 if(!open)return null;
 return <div className={'design-welcome '+(preview?'inside-preview':'')}><section role="dialog" aria-modal="true" aria-label={item.title||'Novedad del restaurante'} className="design-welcome-card"><button autoFocus className="design-close" onClick={()=>setOpen(false)} aria-label="Cerrar anuncio">×</button><Promotion item={item} assets={assets} onNavigate={id=>{setOpen(false);onNavigate(id);}}/><button className="button secondary small" onClick={()=>setOpen(false)}>Continuar a la carta</button></section></div>;
}
