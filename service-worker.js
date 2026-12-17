const PREFIX='app-cocho-central-';
const CACHE=PREFIX+'7.8.0-desktop1';
const CORE=['./mapas.js','./vendor/fflate-0.8.2.js','./vendor/shpjs-6.2.0.js','./index.html','./manifest.json','./vendor/supabase-2.89.0.js','./icons/icon-192.png','./icons/icon-512.png','./vendor/leaflet/leaflet.js','./vendor/leaflet/leaflet.css','./vendor/leaflet/images/marker-icon.png','./vendor/leaflet/images/marker-shadow.png'];
self.addEventListener('install',e=>e.waitUntil(
  caches.open(CACHE).then(cache=>cache.addAll(CORE.map(path=>new Request(path,{cache:'reload'})))).then(()=>self.skipWaiting())
));
self.addEventListener('activate',e=>e.waitUntil(
  caches.keys().then(keys=>Promise.all(keys.filter(k=>k.startsWith(PREFIX)&&k!==CACHE).map(k=>caches.delete(k)))).then(()=>self.clients.claim())
));
self.addEventListener('fetch',e=>{
  const req=e.request,url=new URL(req.url);
  if(req.method!=='GET'||!url.href.startsWith(self.registration.scope))return;
  if(req.mode==='navigate'&&(url.pathname===new URL(self.registration.scope).pathname||url.pathname.endsWith('/index.html'))){
    e.respondWith(fetch(req).catch(()=>caches.open(CACHE).then(cache=>cache.match('./index.html'))));
  }else if(CORE.some(path=>new URL(path,self.registration.scope).pathname===url.pathname)){
    e.respondWith(caches.open(CACHE).then(async cache=>await cache.match(req,{ignoreSearch:true})||fetch(req)));
  }
});
