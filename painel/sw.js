self.addEventListener('install',e=>e.waitUntil(self.skipWaiting()));
self.addEventListener('activate',e=>e.waitUntil(self.clients.claim()));
self.addEventListener('fetch',event=>{
 if(event.request.mode!=='navigate'||!event.request.url.startsWith(self.registration.scope))return;
 event.respondWith(fetch(event.request).catch(()=>new Response('<!doctype html><html lang="pt-BR"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>Reprogen</title><body style="margin:10%;font:18px system-ui;color:#103d33"><h2>Painel Reprogen</h2><p>Conecte-se à internet para consultar as fazendas.</p><a href="./">Tentar novamente</a></body></html>',{headers:{'Content-Type':'text/html; charset=utf-8'}})));
});
