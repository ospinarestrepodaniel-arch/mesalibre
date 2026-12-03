'use client';
import Link from 'next/link';
export function Header(){return <header className="header"><Link className="brand" href="/"><img src="/mesalibre.svg" alt="" width="38" height="38"/><span>MesaLibre</span></Link><nav><Link href="/demo">Ver una carta</Link><Link className="button small" href="/panel">Mi restaurante</Link></nav></header>;}
export function Footer(){return <footer className="footer"><span>MesaLibre · Cartas que evolucionan contigo</span><div><Link href="/privacidad">Privacidad</Link><Link href="/condiciones">Condiciones</Link></div></footer>;}
export function Notice({children,error=false}){return children?<p role={error?'alert':'status'} className={error?'notice error':'notice'}>{children}</p>:null;}
export function ConfigNotice(){return <Notice>Falta conectar Supabase. Puedes explorar la carta de demostración; las cuentas y los cambios reales estarán disponibles después de configurar el proyecto.</Notice>;}
