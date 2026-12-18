(()=>{
 const menu=document.getElementById('instalar'),button=document.getElementById('instalarAgora');
 const installed=()=>menu.hidden=matchMedia('(display-mode: standalone)').matches||!!navigator.standalone;
 installed();
 if('serviceWorker' in navigator)navigator.serviceWorker.register('./sw.js').catch(()=>{});
 window.addEventListener('beforeinstallprompt',e=>{
   e.preventDefault();button.hidden=false;
   button.onclick=async()=>{button.hidden=true;await e.prompt()};
 });
 window.addEventListener('appinstalled',()=>menu.hidden=true);
})();
