// Offline support. Bump VERSION whenever you publish, so phones pick up the new app.
const VERSION='fmp-v5';
const IMGS='fmp-photos';
const SHELL=['./','index.html','manifest.webmanifest','fonts/inter.woff2','fonts/rubik.woff2','icons/icon.svg','icons/icon-192.png'];
self.addEventListener('install',e=>{e.waitUntil(caches.open(VERSION).then(c=>c.addAll(SHELL)).then(()=>self.skipWaiting()))});
self.addEventListener('activate',e=>{e.waitUntil(caches.keys().then(ks=>Promise.all(ks.filter(k=>k!==VERSION&&k!==IMGS).map(k=>caches.delete(k)))).then(()=>self.clients.claim()))});
self.addEventListener('fetch',e=>{
  const r=e.request;if(r.method!=='GET')return;
  // Product photos: keep a copy so the list still has pictures with no signal.
  if(r.url.includes('.supabase.co/storage/v1/object/public/products/')){e.respondWith(caches.open(IMGS).then(c=>c.match(r).then(hit=>hit||fetch(r).then(res=>{if(res.ok||res.type==='opaque')c.put(r,res.clone());return res}))));return}
  if(new URL(r.url).origin!==location.origin)return;
  // The page itself: try the network first so updates arrive, fall back to the saved copy in the supermarket.
  if(r.mode==='navigate'){e.respondWith(fetch(r).then(res=>{const c=res.clone();caches.open(VERSION).then(x=>x.put('index.html',c));return res}).catch(()=>caches.match('index.html')));return}
  // Fonts and icons: saved copy first.
  e.respondWith(caches.match(r).then(hit=>hit||fetch(r).then(res=>{if(res.ok){const c=res.clone();caches.open(VERSION).then(x=>x.put(r,c))}return res})));
});
