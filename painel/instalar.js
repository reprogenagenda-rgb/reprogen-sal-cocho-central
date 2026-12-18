(()=>{
 const menu=document.getElementById('instalar'),button=document.getElementById('instalarAgora');
 const installed=()=>menu.hidden=matchMedia('(display-mode: standalone)').matches||!!navigator.standalone;
 installed();
 if (/iPhone|iPad|iPod/i.test(navigator.userAgent) || navigator.platform==='MacIntel'&&navigator.maxTouchPoints>1) {
   menu.querySelectorAll('p').forEach((p,i)=>{if(i>0)p.hidden=true});
 }
 if('serviceWorker' in navigator)navigator.serviceWorker.register('./sw.js').catch(()=>{});
 window.addEventListener('beforeinstallprompt',e=>{
   e.preventDefault();button.hidden=false;
   button.onclick=async()=>{button.hidden=true;await e.prompt()};
 });
 window.addEventListener('appinstalled',()=>menu.hidden=true);
})();
