import PublicMenu from '../../../../../components/public-menu';
export default async function Page({params}){const p=await params;return <PublicMenu restaurantSlug={p.restaurant} menuSlug={p.menu}/>;}
