const headers={'Content-Type':'application/json','Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'apikey,x-cocho-session,content-type,authorization,x-client-info','Access-Control-Allow-Methods':'POST, OPTIONS','Cache-Control':'no-store'};
const reply=(body:unknown,status=200)=>new Response(JSON.stringify(body),{headers,status});
Deno.serve(async req=>{
 if(req.method==='OPTIONS')return new Response('ok',{headers});
 if(req.method!=='POST')return reply({erro:'POST'},405);
 try{
  const t=req.headers.get('x-cocho-session')||'';
  if(!/^[0-9a-f]{64}$/.test(t))return reply({erro:'CAR_SESSAO'},401);
  const {uf,lat,lng,metros}=await req.json();
  // O banco valida o token da sessão e o perfil de administrador antes de consultar o SICAR.
  const r=await fetch(Deno.env.get('SUPABASE_URL')+'/rest/v1/rpc/cocho_consultar_car',{
   method:'POST',headers:{apikey:Deno.env.get('SUPABASE_ANON_KEY')!,'Content-Type':'application/json','x-cocho-session':t},
   body:JSON.stringify({uf,lat,lng,metros}),signal:AbortSignal.timeout(15500)});
  if(!r.ok){
    const e=await r.json();
    return reply({erro:['CAR_SESSAO','CAR_PONTO','CAR_OCUPADO','CAR_LIMITE'].includes(e.message)?e.message:'CAR_INDISPONIVEL'},400);
  }
  return new Response(r.body,{headers});
 }catch{return reply({erro:'CAR_INDISPONIVEL'},502)}
});
