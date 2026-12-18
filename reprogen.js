'use strict';
const $=id=>document.getElementById(id), esc=v=>String(v??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const kg=v=>Number(v).toLocaleString('pt-BR',{maximumFractionDigits:3})+' kg';
const date=v=>v?new Date(v).toLocaleString('pt-BR',{dateStyle:'short',timeStyle:'short',timeZone:'America/Sao_Paulo'}):'Sem envio';
const rpc='https://wxnsyozjiosbdwxpodbf.supabase.co/rest/v1/rpc/cocho_reprogen';
const key='sb_publishable_EbRxb5N--ArXFwu1Z3Zi7g_j7der2XG';
let token='',dados,ativa,det,timer,tab='fazendas',sub='registros',busca='',filtro='todos',busy=false;
const mensagens={RG_NEGADO:'Acesso inválido ou sessão encerrada. Entre com a conta exclusiva da Reprogen.',RG_CONVITE:'Convite já usado ou expirado. Atualize a lista.',RG_DADOS:'Confira nome, usuário e PIN.',RG_DUPLICADO:'Já existe um login com esse status na fazenda. Confira a equipe.',RG_FUNCIONARIO:'Confira o funcionário e atualize a equipe.',RG_FAZENDA:'Fazenda indisponível. Atualize a lista.'};
function fechar(){$('modal').close();$('modal').replaceChildren()}
function limpar(){
 clearTimeout(timer);token='';dados=ativa=det=null;fechar();
 $('auth').reset();$('login').hidden=false;$('home').hidden=$('farm').hidden=$('logout').hidden=true;
 for(const id of ['farm','metrics','list','mainTabs','foot','note'])$(id).replaceChildren();
 tab='fazendas';sub='registros';busca='';filtro='todos';
}
async function api(acao,extra={}){
 const atual=token;
 const r=await fetch(rpc,{method:'POST',credentials:'omit',cache:'no-store',headers:{apikey:key,'Content-Type':'application/json'},body:JSON.stringify({p_dados:{acao,token,...extra}}),signal:AbortSignal.timeout(25000)});
 const x=await r.json();
 if(atual!==token)throw Error('RG_NEGADO');
 if(!r.ok){if(x.message==='RG_NEGADO')limpar();throw Error(x.message)}
 return x;
}
async function run(fn){
 if(busy)return;
 busy=true;$('note').textContent='';document.querySelectorAll('button,select').forEach(b=>b.disabled=true);
 try{await fn()}catch(e){
  const msg=mensagens[e.message]||'Não foi possível confirmar a operação. Confira a conexão e atualize antes de repetir.';
  if($('modal').open)alert(msg);else $('note').textContent=msg;
 }finally{busy=false;document.querySelectorAll('button,select').forEach(b=>b.disabled=false)}
}
function tabela(cols,rows,msg='Nenhum registro encontrado.'){
 return rows.length?'<div class="scroll"><table><thead><tr>'+cols.map(c=>'<th>'+c+'</th>').join('')+'</tr></thead><tbody>'+rows.map(row=>'<tr>'+row.map((cell,i)=>'<td data-label="'+cols[i]+'"><div>'+cell+'</div></td>').join('')+'</tr>').join('')+'</tbody></table></div>':'<p class="empty">'+msg+'</p>';
}
const badge=(s,c='')=>'<span class="badge '+c+'">'+esc(s)+'</span>';
const cards=arr=>arr.map(([k,n,d])=>'<article>'+k+'<strong>'+esc(n)+'</strong><small>'+esc(d)+'</small></article>').join('');
const tabs=(obj,sel)=>Object.entries(obj).map(([k,v])=>'<button data-tab="'+k+'" aria-selected="'+(k===sel)+'">'+v+'</button>').join('');
const periodo=()=>[dados.inicio,dados.fim].map(s=>s.split('-').reverse().join('/')).join(' a ');
function inicio(){
 ativa=det=null;$('farm').hidden=true;$('farm').replaceChildren();$('home').hidden=false;
 const at=dados.fazendas.filter(f=>f.status==='ATIVA');
 const soma=k=>at.reduce((a,f)=>a+Number(f[k]),0);
 $('metrics').innerHTML=cards([['Fazendas ativas',at.length,at.filter(f=>!f.n).length+' sem lançamento no período'],['Sal lançado',kg(soma('kg')),soma('n')+' lançamentos'],['Estoque atual',kg(soma('saldo')),'Saldo de todos os produtos'],['Para repor',soma('baixo'),'Produtos no mínimo ou abaixo']]);
 $('foot').textContent='Indicadores das fazendas ativas • '+periodo()+' • Atualização em '+date(dados.agora)+' (Brasília). Último envio indica o recebimento de um lançamento. Pendências offline ainda não aparecem.';
 $('mainTabs').innerHTML=tabs({fazendas:'Propriedades',convites:'Convites ativos ('+dados.convites.length+')'},tab);
 if(tab==='convites'){
  $('list').innerHTML='<div class="pad"><h2>Convites de uso único</h2><p class="hint">O código só aparece na emissão. Se o perder, cancele o convite e gere outro.</p></div>'+tabela(['Chave reservada','Válido até',''],dados.convites.map((c,i)=>[esc(c.chave),date(c.expira),'<button class="bad" data-cancel="'+i+'">Cancelar convite</button>']),'Não há convites pendentes.');
  return;
 }
 $('list').innerHTML='<div class="tools"><input id="search" type="search" aria-label="Buscar fazenda" placeholder="Buscar fazenda ou município"><div class="spacer"></div><select id="filter" aria-label="Filtrar"><option value="todos">Todas as fazendas</option><option value="sem">Sem lançamento no período</option><option value="baixo">Repor estoque</option></select></div><div id="rows"></div>';
 $('search').value=busca;$('filter').value=filtro;
 $('search').oninput=e=>{busca=e.target.value;linhas()};$('filter').onchange=e=>{filtro=e.target.value;linhas()};linhas();
}
function linhas(){
 const normal=s=>s.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g,'');
 const rows=dados.fazendas.filter(f=>normal([f.nome,f.municipio,f.uf].join(' ')).includes(normal(busca.trim()))&&(filtro==='todos'||(f.status==='ATIVA'&&(filtro==='sem'?!f.n:f.baixo>0))));
 $('rows').innerHTML=tabela(['Fazenda','Lançado','Estoque','Último envio','Situação',''],rows.map(f=>[
 '<b>'+esc(f.nome)+'</b><small>'+esc([f.municipio,f.uf].filter(Boolean).join(' / '))+'</small>',kg(f.kg)+'<small>'+f.n+' registros</small>',kg(f.saldo),date(f.ultimo),
 f.status!=='ATIVA'?badge(f.status,'off'):[!f.n?badge('Sem lançamento','warn'):'',f.baixo?badge('Repor estoque','warn'):'',!f.produtos.length?badge('Sem produtos','off'):''].join('')||badge('Em dia'),
 f.status==='ATIVA'?'<button data-open="'+esc(f.id)+'">Abrir →</button>':''
 ]),'Nenhuma fazenda para este filtro.');
}
async function resumo(){
 const dias=$('days').value;
 try{dados=await api('resumo',{dias});dados.dias=dias;inicio()}
 catch(e){if(dados)$('days').value=dados.dias;throw e}
}
async function abrir(f){
 const x=await api('detalhes',{fazenda:f.id});
 ativa=f;det=x;$('home').hidden=true;$('farm').hidden=false;renderDetalhes();window.scrollTo(0,0);
}
function renderDetalhes(){
 const f=ativa;
 let body='';
 if(sub==='registros')body='<p class="pad">Últimos 30 envios recebidos, independentemente do período escolhido.</p>'+tabela(['Cocho','Produto','Quantidade','Operador','Lançado','Recebido'],det.registros.map(r=>[esc(r.cocho||'—'),esc(r.produto||'—'),kg(r.kg),esc(r.operador||'—'),date(r.horario),date(r.recebido)]));
 if(sub==='estoque')body=tabela(['Produto','Saldo atual','Mínimo','Situação'],f.produtos.map(p=>[esc(p.nome),kg(p.kg),p.min==null?'—':kg(p.min),p.kg<=(p.min??0)?badge('Repor','warn'):badge('Em dia')]));
 if(sub==='equipe')body='<div class="tools"><h2>Equipe da fazenda</h2><div class="spacer"></div><button class="go" id="add">+ Funcionário</button></div>'+tabela(['Nome','Usuário','Perfil','Status','Acesso ao Campo'],det.equipe.map((u,i)=>[esc(u.nome),esc(u.login),esc(u.perfil.replaceAll('_',' ')),badge(u.status,u.status==='ATIVO'?'':'off'),u.perfil==='FUNCIONARIO_CAMPO'?'<button data-person="'+i+'">'+(u.status==='ATIVO'?'Bloquear':'Reativar')+'</button>':'—']));
 $('farm').innerHTML='<button id="back" class="back">← Todas as fazendas</button><h1>'+esc(f.nome)+'</h1><p class="hint">Chave da fazenda · '+esc(det.chave)+'</p><div class="stats">'+cards([['Lançado',kg(f.kg),periodo()],['Lançamentos',f.n,'No período'],['Estoque atual',kg(f.saldo),f.baixo+' para repor'],['Equipe',det.equipe.filter(u=>u.status==='ATIVO').length,'Usuários ativos']])+'</div><div class="tabs">'+tabs({registros:'Lançamentos',estoque:'Estoque',equipe:'Equipe'},sub)+'</div><div class="panel">'+body+'</div><p class="hint">Saldos e totais consultados em '+date(dados.agora)+'. Para recalcular, volte e clique em Atualizar.</p>';
}
// A senha só é persistida cifrada. O servidor valida a conta em cada acesso.
const nativo=window.PainelSeguro;
const storageBio='rg.bio.v1';
const bytes=n=>crypto.getRandomValues(new Uint8Array(n));
const bin=b=>btoa(String.fromCharCode(...new Uint8Array(b)));
const from64=s=>Uint8Array.from(atob(s),c=>c.charCodeAt(0));
function bioAtivo(){try{return nativo?nativo.ativo():!!localStorage.getItem(storageBio)}catch{return false}}
function estadoBio(){
 const ok=bioAtivo();
 $('ativarBio').hidden=ok;$('bioEntrar').hidden=$('bioRemover').hidden=!ok;
 $('usarBio').checked=false;
 if(!nativo&&(!window.PublicKeyCredential||!crypto.subtle)){
   $('ativarBio').hidden=true;$('bioAjuda').textContent='Use sua senha neste navegador ou atualize o aplicativo para ativar a biometria.';
 }
}
function localAndroid(d){
 return new Promise((resolve,reject)=>{
  window.retornoBiometria=value=>{delete window.retornoBiometria;if(value)resolve(value);else reject(Error('BIO'))};
  nativo.usar(d);
 });
}
async function chaveBio(info,prf){
 if(!prf){
  const cred=await navigator.credentials.get({publicKey:{challenge:bytes(32),allowCredentials:[{type:'public-key',id:from64(info.id),transports:['internal']}],userVerification:'required',timeout:90000,extensions:{prf:{eval:{first:from64(info.sal)}}}}});
  prf=cred?.getClientExtensionResults().prf?.results?.first;
 }
 if(!prf)throw Error('PRF');
 return crypto.subtle.importKey('raw',prf,'AES-GCM',false,['encrypt','decrypt']);
}
async function cadastrarBio(login,senha){
 const msg=JSON.stringify({login,senha});
 if(nativo)return localAndroid(msg);
 const salt=bytes(32),iv=bytes(12);
 const cred=await navigator.credentials.create({publicKey:{
  rp:{name:'Painel Reprogen'},user:{id:bytes(32),name:login,displayName:'Reprogen • '+login},
  challenge:bytes(32),pubKeyCredParams:[{type:'public-key',alg:-7},{type:'public-key',alg:-257}],
  authenticatorSelection:{authenticatorAttachment:'platform',residentKey:'preferred',userVerification:'required'},
  timeout:90000,extensions:{prf:{eval:{first:salt}}}
 }});
 const ext=cred?.getClientExtensionResults().prf;
 if(!ext?.enabled&&!ext?.results?.first)throw Error('PRF');
 const info={id:bin(cred.rawId),sal:bin(salt),iv:bin(iv)};
 const k=await chaveBio(info,ext.results?.first);
 info.cifra=bin(await crypto.subtle.encrypt({name:'AES-GCM',iv},k,new TextEncoder().encode(msg)));
 localStorage.setItem(storageBio,JSON.stringify(info));
}
async function recuperarBio(){
 if(nativo)return JSON.parse(await localAndroid(''));
 const info=JSON.parse(localStorage.getItem(storageBio));
 const k=await chaveBio(info);
 const data=await crypto.subtle.decrypt({name:'AES-GCM',iv:from64(info.iv)},k,from64(info.cifra));
 return JSON.parse(new TextDecoder().decode(data));
}
async function autenticar(login,senha,ativar){
 const s=await api('entrar',{login,senha});
 token=s.token;
 timer=setTimeout(()=>{limpar();$('note').textContent='Sessão encerrada. Entre novamente.'},7200000);
 if(ativar){
  try{await cadastrarBio(login,senha);$('note').textContent='Acesso rápido ativado neste aparelho.'}
  catch(e){$('note').textContent='A biometria não foi ativada. Confirme se seu aparelho tem biometria forte ou chave de acesso com PRF. Você entrou com a senha.'}
 }
 estadoBio();
 $('login').hidden=true;$('logout').hidden=false;
 try{await resumo()}catch(err){limpar();throw err}
}
$('auth').onsubmit=e=>{
 e.preventDefault();
 run(async()=>{
  const senha=$('pass').value;$('pass').value='';
  await autenticar($('user').value.trim(),senha,$('usarBio').checked);
 });
};
$('bioEntrar').onclick=()=>run(async()=>{
 let d;
 try{d=await recuperarBio()}catch{$('note').textContent='Biometria cancelada ou indisponível. Entre com sua senha.';return}
 await autenticar(d.login,d.senha,false);
});
$('bioRemover').onclick=()=>{
 if(!confirm('Remover o acesso rápido deste aparelho? Guarde sua senha para entrar novamente.'))return;
 if(nativo)nativo.esquecer();else localStorage.removeItem(storageBio);
 estadoBio();$('note').textContent='Acesso rápido removido deste aparelho.';
};
estadoBio();


$('logout').onclick=()=>run(async()=>{try{await api('sair')}finally{limpar()}});
window.addEventListener('pagehide',limpar);
$('refresh').onclick=$('days').onchange=()=>run(resumo);
$('mainTabs').onclick=e=>{if(e.target.dataset.tab){tab=e.target.dataset.tab;inicio()}};
$('list').onclick=e=>{
 const d=e.target.dataset;
 if(d.open)run(()=>{sub='registros';return abrir(dados.fazendas.find(f=>f.id===d.open))});
 if(d.cancel!=null){
  const chave=dados.convites[d.cancel].chave;
  if(confirm('Cancelar o convite '+chave+'? O código deixará de funcionar.'))run(async()=>{await api('cancelar',{chave});await resumo()});
 }
};
$('invite').onclick=()=>run(async()=>{
 if(!confirm('Emitir um convite de uso único, válido por 14 dias?'))return;
 const c=await api('convite');
 const s='Cadastro de fazenda • Cocho Central\nhttps://reprogenagenda-rgb.github.io/reprogen-sal-cocho-central/index.html?v=7.9.0\n\nAbra “Cadastrar nova fazenda”.\nCódigo do convite: '+c.codigo+'\nChave da fazenda: '+c.chave+'\nVálido até '+date(c.expira)+' (Brasília).\nCrie seu usuário e PIN. Guarde a chave para os próximos acessos.';
 const m=$('modal');
 m.innerHTML='<h2>Convite gerado</h2><p class="hint">Guarde o código agora. Ele só aparece uma vez. Compartilhe em particular com o responsável pela fazenda.</p><pre>'+esc(s)+'</pre><div class="buttons"><button id="done">Fechar</button><button id="copy" class="go">Copiar convite</button></div>';
 $('copy').onclick=async()=>{try{await navigator.clipboard.writeText(s);$('copy').textContent='Copiado'}catch{alert('Selecione o texto do convite e copie manualmente.')}};
 $('done').onclick=fechar;m.showModal();tab='convites';dados.convites.unshift({chave:c.chave,expira:c.expira});inicio();
});
$('modal').onclose=()=>$('modal').replaceChildren();
$('farm').onclick=e=>{
 const b=e.target;
 if(b.id==='back'){inicio();window.scrollTo(0,0)}
 if(b.dataset.tab){sub=b.dataset.tab;renderDetalhes()}
 if(b.dataset.person!=null){
  const u=det.equipe[b.dataset.person],bloq=u.status==='ATIVO';
  if(confirm((bloq?'Bloquear':'Reativar')+' '+u.nome+' em '+ativa.nome+'? '+(bloq?'O acesso à nuvem será encerrado. Registros offline ficam no celular e não poderão ser enviados até a reativação.':'O funcionário deverá entrar novamente.')))
    run(async()=>{await api(bloq?'bloquear':'liberar',{fazenda:ativa.id,alvo:u.id});await abrir(ativa)});
 }
 if(b.id==='add'){
  const m=$('modal');m.innerHTML='<form id="employee"><h2>Novo funcionário do Campo</h2><p>'+esc(ativa.nome)+'</p><label>Nome<input required minlength="2" maxlength="100" name="nome"></label><label>Login individual<input required pattern="[a-zA-Z0-9_.\\-]{3,40}" title="Use de 3 a 40 letras sem acentos, números, ponto, hífen ou sublinhado" autocomplete="off" name="usuario"></label><label>PIN de 6 a 12 números<input type="password" name="pin" pattern="[0-9]{6,12}" inputmode="numeric" required autocomplete="new-password"></label><label>Confirme o PIN<input type="password" name="confirmacao" required inputmode="numeric" autocomplete="new-password"></label><div class="buttons"><button type="button" id="cancel">Cancelar</button><button class="go">Criar funcionário</button></div></form>';
  $('cancel').onclick=fechar;
  $('employee').onsubmit=event=>{
   event.preventDefault();const {nome,usuario,pin,confirmacao}=Object.fromEntries(new FormData(event.target));
   if(pin!==confirmacao)return alert('Os PINs não conferem.');
   run(async()=>{await api('funcionario',{fazenda:ativa.id,nome,usuario,pin});fechar();await abrir(ativa)});
  };
  m.showModal();
 }
};

