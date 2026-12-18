// Importação local. Apenas geometrias e nomes conferidos seguem para a fazenda.
window.MapasFazenda = (function(){
  'use strict';
  const $=id=>document.getElementById(id);
  const tipos={PERIMETRO:['Limite da fazenda','#e87600'],PASTO:['Pasto ou piquete','#078a62'],CERCA:['Cerca ou caminho','#8748bd'],OUTRO:['Outra área','#1666be']};
  const decoder=new TextDecoder();
  function exigir(ok,msg){if(!ok)throw new Error(msg);}
  function kml(texto){
    exigir(!/<!DOCTYPE/i.test(texto),'KML com definição externa não é aceito.');
    const doc=new DOMParser().parseFromString(texto,'application/xml');
    exigir(!doc.querySelector('parsererror'),'KML inválido.');
    const tags=(p,t)=>Array.from(p.getElementsByTagNameNS('*',t));
    function linha(p){
      const raw=tags(p,'coordinates')[0]?.textContent.trim();
      exigir(raw,'Faltam coordenadas no KML.');
      return raw.split(/\s+/).map(v=>v.split(',').slice(0,2).map(n=>n.trim()?Number(n):NaN));
    }
    const features=[];
    for(const p of tags(doc,'Placemark')){
      const name=tags(p,'name')[0]?.textContent;
      for(const poly of tags(p,'Polygon')){
        const exterior=tags(poly,'outerBoundaryIs')[0];
        exigir(exterior,'Polígono sem contorno externo.');
        features.push({properties:{name},geometry:{type:'Polygon',coordinates:[linha(exterior),...tags(poly,'innerBoundaryIs').map(linha)]}});
      }
      for(const l of tags(p,'LineString'))features.push({properties:{name},geometry:{type:'LineString',coordinates:linha(l)}});
    }
    return {type:'FeatureCollection',features};
  }
  function descompactar(bytes,kmz){
    let tamanho=0,arquivos=0;
    const zip=fflate.unzipSync(bytes,{filter:f=>{
      if(!/\.(kml|shp|prj|dbf|cpg)$/i.test(f.name)||/(__MACOSX|\/\._)/.test(f.name))return false;
      tamanho+=f.originalSize;
      exigir(++arquivos<=60&&tamanho<=25000000,'Conteúdo descompactado muito grande. Divida em arquivos menores.');
      return true;
    }});
    const names=Object.keys(zip);
    if(kmz||names.some(n=>/\.kml$/i.test(n))&&!names.some(n=>/\.shp$/i.test(n))){
      const files=names.filter(n=>/\.kml$/i.test(n));
      exigir(files.length,'KMZ sem arquivo KML.');
      return {type:'FeatureCollection',features:files.flatMap(n=>kml(decoder.decode(zip[n])).features)};
    }
    const shapes=names.filter(n=>/\.shp$/i.test(n));
    exigir(shapes.length,'O ZIP deve conter um Shapefile com .shp e .prj.');
    const features=[];
    for(const path of shapes){
      const read=ext=>zip[names.find(n=>n.toLowerCase()===path.slice(0,-3).toLowerCase()+ext)];
      const prj=read('prj'),dbf=read('dbf'),cpg=read('cpg');
      exigir(prj?.length,'Falta o arquivo .prj que identifica o sistema de coordenadas.');
      const geom=shp.parseShp(zip[path],decoder.decode(prj));
      const props=dbf?shp.parseDbf(dbf,cpg?decoder.decode(cpg).trim():undefined):[];
      geom.forEach((geometry,i)=>features.push({geometry,properties:props[i]||{}}));
    }
    return {type:'FeatureCollection',features};
  }
  function normalizar(data){
    const crs=data?.crs?.properties?.name;
    exigir(!crs||/(4326|CRS84|4674)$/i.test(crs),'Exporte o GeoJSON em coordenadas geográficas WGS84.');
    const arr=data.type==='FeatureCollection'?data.features:[data];
    const features=[];
    let vertices=0,ignorados=0;
    function linha(coords,anel){
      exigir(Array.isArray(coords)&&coords.length>=(anel?4:2),'Contorno incompleto.');
      const pontos=coords.map(p=>{
        exigir(++vertices<=75000,'Mapa muito detalhado. Simplifique para até 75 mil vértices.');
        exigir(Array.isArray(p)&&Number.isFinite(p[0])&&Number.isFinite(p[1])&&Math.abs(p[0])<=180&&Math.abs(p[1])<=90,'Coordenadas inválidas. Use longitude e latitude em graus.');
        return [p[0],p[1]];
      });
      if(anel){
        const fim=pontos[pontos.length-1];
        exigir(pontos[0][0]===fim[0]&&pontos[0][1]===fim[1],'Há um polígono aberto. Feche o contorno antes de importar.');
        exigir(new Set(pontos.map(p=>p.join(','))).size>=3,'Polígono sem três vértices distintos.');
      }
      return pontos;
    }
    function lista(c,fn){exigir(Array.isArray(c)&&c.length>0,'Geometria vazia.');return c.map(fn);}
    const poligono=c=>lista(c,r=>linha(r,true));
    function adicionar(g,props){
      if(!g||['Point','MultiPoint'].includes(g.type)){ignorados++;return;}
      if(g.type==='GeometryCollection'){g.geometries.forEach(x=>adicionar(x,props));return;}
      let c=g.coordinates;
      switch(g.type){
        case 'Polygon':c=poligono(c);break;
        case 'MultiPolygon':c=lista(c,poligono);break;
        case 'LineString':c=linha(c,false);break;
        case 'MultiLineString':c=lista(c,l=>linha(l,false));break;
        default:throw new Error('Geometria não suportada.');
      }
      const name=String(props?.name||props?.nome||props?.NOME||props?.NAME||'').trim().slice(0,100);
      features.push({type:'Feature',properties:{name},geometry:{type:g.type,coordinates:c}});
      exigir(features.length<=1000,'Divida o mapa em até mil elementos por arquivo.');
    }
    for(const x of arr)adicionar(x.geometry===undefined?x:x.geometry,x.properties);
    exigir(features.length,'Nenhum limite ou linha encontrado. Exporte polígonos ou linhas, não apenas pontos.');
    const geojson={type:'FeatureCollection',features};
    exigir(new Blob([JSON.stringify(geojson)]).size<4000000,'Mapa maior que 4 MB após conversão. Simplifique o desenho.');
    return {geojson,ignorados};
  }
  async function ler(file){
    exigir(file.size>0&&file.size<=10000000,'Selecione um arquivo de até 10 MB.');
    const ext=file.name.split('.').pop().toLowerCase();
    const bytes=new Uint8Array(await file.arrayBuffer());
    if(ext==='zip'||ext==='kmz'||(bytes[0]===80&&bytes[1]===75))return normalizar(descompactar(bytes,ext==='kmz'));
    const raw=decoder.decode(bytes).trim();
    if(ext==='kml'||raw.startsWith('<'))return normalizar(kml(raw));
    exigir(raw.startsWith('{'),'Use KML, KMZ, GeoJSON ou um Shapefile em ZIP.');
    return normalizar(JSON.parse(raw));
  }
  function camada(row,previa=false){
    const cor=tipos[row.tipo_area]?.[1]||'#1666be';
    return L.geoJSON(row.geojson,{style:{color:cor,weight:previa?4:3,fillOpacity:previa ? .18 : .09,dashArray:previa?'8 5':null},
      onEachFeature:(feature,l)=>{
        const label=document.createElement('span');
        label.textContent=[row.nome_area,feature.properties?.name].filter(Boolean).join(' · ');
        l.bindTooltip(label,{sticky:true});
      }});
  }
  function criar(mapa,sb,fazenda){
    let rows=[],preview=null,rascunho=null,ocupado=false,pronto=false;
    const lista=$('mfLista'),status=$('mfStatus'),arquivo=$('mfArquivo'),nome=$('mfNome'),tipo=$('mfTipo');
    const ocultos=new Set(),layers=new Map();
    const avisar=(s,erro=false)=>{status.textContent=s;status.classList.toggle('mfErro',erro);};
    function travar(sim){
      ocupado=sim;
      [arquivo,nome,tipo,$('mfSalvar'),$('mfCancelar'),$('mfAtualizar')].forEach(el=>el.disabled=sim);
      lista.querySelectorAll('button,input').forEach(el=>el.disabled=sim);
    }
    function erro(e){
      if(e.code==='23505')return 'Já existe um mapa ativo com esse nome. Renomeie ou arquive a versão anterior.';
      if(e.code==='42501')return 'Acesso negado. Entre novamente com o administrador da fazenda.';
      return e instanceof SyntaxError?'Arquivo inválido. Confira o formato.':e.message||'Falha ao processar o mapa.';
    }
    function enquadrar(layer){mapa.invalidateSize();mapa.fitBounds(layer.getBounds(),{padding:[25,25],maxZoom:18,animate:false});}
    function desenhar(){
      if(preview)mapa.removeLayer(preview);
      preview=null;
      if(!rascunho)return;
      preview=camada({nome_area:nome.value,tipo_area:tipo.value,geojson:rascunho.geojson},true).addTo(mapa);
      enquadrar(preview);
    }
    function limpar(){
      arquivo.value='';rascunho=null;desenhar();$('mfRevisao').hidden=true;
    }
    function botao(texto,fn){const b=document.createElement('button');b.textContent=texto;b.onclick=fn;return b;}
    // Busca voluntária. Nenhuma localização é enviada ao abrir a tela.
    let ponto=null, pesquisa=0, marcando=false, locais=[], grupo=L.layerGroup().addTo(mapa);
    const carMsg=s=>$('carMsg').textContent=s;
    const noMapa=()=>mapa.getContainer().scrollIntoView({block:'center',behavior:'smooth'});
    function pararMarcacao(){
      mapa.off('click',escolher);marcando=false;mapa.getContainer().style.cursor='';
      $('carPick').textContent='Marcar no mapa';
    }
    function escolher(e){pararMarcacao();buscar(e.latlng);}
    function cadastrado(cod){
      return rows.some(r=>r.status_area==='ATIVA'&&r.geojson.features.some(g=>g.properties?.sicar===cod));
    }
    function dist(g,p){
      // Teste par/ímpar nos anéis e distância ao segmento mais próximo, em metros locais.
      let min=Infinity;
      const pontos=([x,y])=>[(x-p.lng)*111000*Math.cos(p.lat*Math.PI/180),(y-p.lat)*111000];
      function anel(a){
        let dentro=false,[x,y]=pontos(a[0]);
        for(let i=1;i<a.length;i++){
          const [u,v]=pontos(a[i]),dx=u-x,dy=v-y;
          if((y>0)!==(v>0)&&x-y*dx/dy>0)dentro=!dentro;
          const t=Math.min(1,Math.max(0,-(x*dx+y*dy)/(dx*dx+dy*dy||1)));
          min=Math.min(min,Math.hypot(x+t*dx,y+t*dy));x=u;y=v;
        }
        return dentro;
      }
      for(const poly of g.type==='Polygon'?[g.coordinates]:g.coordinates){
        const rings=poly.map(anel);
        if(rings[0]&&!rings.slice(1).some(Boolean))return 0;
      }
      return min<0.01?0:min;
    }
    function exibirCAR(){
      if(!$('carBox'))return;
      grupo.clearLayers();$('carLista').replaceChildren();if(!ponto)return;
      const qt=locais.filter(r=>r.d===0).length;
      for(const r of locais){
        const salvo=cadastrado(r.cod);
        const cor=salvo?'#8436bd':r.d?'#1666be':qt>1?'#d16600':'#00824b';
        const area=L.geoJSON(r.geo,{style:{color:cor,weight:3,fillOpacity:.12}}).addTo(grupo);
        const el=document.createElement('div'),desc=document.createElement('div');
        el.style.cssText='border-left:5px solid '+cor+';padding:10px;margin:6px 0;background:white;overflow-wrap:anywhere';
        desc.textContent=(salvo?'Já adicionado · ':'')+(r.d?'Vizinho a ≈ '+Math.round(r.d)+' m':'Contém o ponto')+' · '+r.cod+' · '+r.info;
        const ver=()=>{enquadrar(area);noMapa()};
        el.append(desc,botao('Ver limite',ver));
        area.on('click',()=>{if(!marcando){el.scrollIntoView({block:'center'});el.style.background='#fff2ce';setTimeout(()=>el.style.background='white',2200)}});
        if(!salvo)el.append(botao('Preparar importação',()=>{
          if(ocupado)return;
          if(rascunho&&!confirm('Substituir a prévia ainda não salva?'))return;
          limpar();rascunho={geojson:r.geo};tipo.value='PERIMETRO';nome.value='CAR '+r.cod;
          $('mfRevisao').hidden=false;desenhar();avisar('Confira o limite tracejado. Use Salvar na fazenda para adicionar este CAR.');
          $('mfRevisao').scrollIntoView({block:'center'});
        }));
        $('carLista').append(el);
      }
      L.circleMarker(ponto,{radius:7,weight:3,color:'white',fillColor:'#183331',fillOpacity:1,interactive:false}).addTo(grupo);
    }
    function resetBusca(){
      pesquisa++;pararMarcacao();locais=[];ponto=null;exibirCAR();carMsg('');$('carRepeat').hidden=true;
    }
    function estado(){
      if(!$('carUF').value){carMsg('Selecione a UF da fazenda.');$('carUF').focus();return false}
      return true;
    }
    async function buscar(p){
      if(!estado())return;
      resetBusca();ponto={lat:p.lat,lng:p.lng};
      const id=pesquisa,metros=Number($('carRaio').value),uf=$('carUF').value;
      mapa.setView(ponto,metros===100?17:metros===500?15:13);
      exibirCAR();carMsg('Consultando imóveis do SICAR em '+uf+'…');$('carRepeat').hidden=false;
      try{
        const res=await sb.functions.invoke('cocho-car',{body:{...ponto,uf,metros},signal:AbortSignal.timeout(22000)});
        const j=res.data||await res.error?.context?.json?.()||{};
        if(id!==pesquisa)return;
        if(res.error||!Array.isArray(j.features))throw Error(j.erro);
        const vistos=new Set();let ignorados=0;
        for(const f of j.features){
          try{
            const a=f.properties,cod=String(a.cod_imovel||'').toUpperCase();
            if(!cod.startsWith(uf+'-')||vistos.has(cod))continue;
            const geo=normalizar(f).geojson;
            const d=dist(geo.features[0].geometry,ponto);if(d>metros)continue;
            geo.features[0].properties={sicar:cod,fonte:'SICAR',consulta:new Date().toISOString(),status:a.status_imovel};
            const status=({AT:'Ativo',PE:'Pendente',CA:'Cancelado',SU:'Suspenso'})[a.status_imovel]||a.status_imovel||'Sem situação';
            const info=[a.municipio,a.area!=null?Number(a.area).toLocaleString('pt-BR',{maximumFractionDigits:2})+' ha':'',status].filter(Boolean).join(' · ');
            locais.push({cod,d,geo,info});vistos.add(cod);
          }catch{ignorados++}
        }
        locais.sort((a,b)=>a.d-b.d);exibirCAR();
        const qt=locais.filter(x=>!x.d).length;
        carMsg((locais.length?qt+' no ponto e '+(locais.length-qt)+' próximos. '+(qt>1?'Há sobreposição. Confira o recibo. ':''):'Nenhum CAR encontrado. Confira a UF ou aumente o raio. ')+(j.parcial||ignorados?'Consulta parcial. Tente um raio menor ou importe o arquivo.':''));
      }catch(e){
        if(id!==pesquisa)return;
        carMsg(({CAR_PONTO:'Ponto inválido. Confira se está no Brasil.',CAR_SESSAO:'Entre novamente com o administrador da fazenda.',CAR_OCUPADO:'Aguarde a consulta anterior.',CAR_LIMITE:'Área muito detalhada. Reduza o raio.'})[e.message]||'Não foi possível consultar o SICAR. Confira a internet e tente de novo ou importe o arquivo.');
      }
    }
    if($('carBox')){
    $('carUF').onchange=$('carRaio').onchange=()=>{
      pesquisa++;locais=[];exibirCAR();carMsg(ponto?'Use Buscar de novo para atualizar.':'');
    };
    $('carClear').onclick=resetBusca;
    $('carRepeat').onclick=()=>ponto&&buscar(ponto);
    $('carPick').onclick=()=>{
      if(marcando){pararMarcacao();carMsg('');return}
      if(!estado())return;
      resetBusca();marcando=true;mapa.getContainer().style.cursor='crosshair';
      carMsg('Toque no mapa dentro da fazenda.');$('carPick').textContent='Cancelar marcação';
      mapa.once('click',escolher);noMapa();
    };
    $('carGPS').onclick=()=>{
      if(!estado())return;
      resetBusca();const id=pesquisa;
      if(!navigator.geolocation)return carMsg('GPS indisponível. Marque no mapa.');
      carMsg('Obtendo localização…');
      navigator.geolocation.getCurrentPosition(pos=>{if(id===pesquisa)buscar({lat:pos.coords.latitude,lng:pos.coords.longitude})},
        ()=>{if(id===pesquisa)carMsg('Não foi possível obter o GPS. Autorize a localização ou marque no mapa.')},{enableHighAccuracy:true,timeout:20000,maximumAge:0});
    };
    $('carBox').ontoggle=()=>{if(!$('carBox').open)pararMarcacao()};
    sb.from('propriedades').select('estado').eq('id',fazenda).limit(1).then(r=>{
      if(!$('carUF').value&&r.data?.[0]?.estado)$('carUF').value=r.data[0].estado.toUpperCase();
    }).catch(()=>{});
    }


    function render(){
      exibirCAR();
      layers.forEach(l=>mapa.removeLayer(l));layers.clear();lista.replaceChildren();

      for(const r of rows){
        const ativa=r.status_area==='ATIVA';
        if(!ativa&&!$('mfArquivoMorto').checked)continue;
        const div=document.createElement('div'),label=document.createElement('label');
        div.className='mfLinha';
        if(ativa){

          const l=camada(r);layers.set(r.id,l);
          const check=document.createElement('input');check.type='checkbox';check.checked=!ocultos.has(r.id);
          if(check.checked)l.addTo(mapa);
          check.onchange=()=>{if(check.checked){ocultos.delete(r.id);l.addTo(mapa);}else{ocultos.add(r.id);mapa.removeLayer(l);}};
          label.append(check);
          div.append(botao('Ver no mapa',()=>{check.checked=true;check.onchange();enquadrar(l);}));
        }
        const badge=document.createElement('i');badge.style.background=tipos[r.tipo_area]?.[1]||'#1666be';
        label.append(badge,document.createTextNode(r.nome_area+' · '+(ativa?tipos[r.tipo_area]?.[0]||'Área':'Arquivado')));
        div.prepend(label);
        div.append(botao(ativa?'Arquivar':'Restaurar',async()=>{
          if(ocupado||!confirm((ativa?'Arquivar ':'Restaurar ')+r.nome_area+'?'))return;
          travar(true);
          try{
            const res=await sb.from('areas_fazenda').update({status_area:ativa?'ARQUIVADA':'ATIVA'}).eq('propriedade_id',fazenda).eq('id',r.id).eq('status_area',r.status_area).select('id,status_area').single();
            if(res.error)throw res.error;
            r.status_area=res.data.status_area;ocultos.delete(r.id);render();avisar(ativa?'Mapa arquivado.':'Mapa restaurado.');
          }catch(e){avisar(erro(e),true);}finally{travar(false);}
        }));
        lista.append(div);
      }
      if(!lista.children.length)lista.textContent='Nenhum mapa ativo. Importe o limite da fazenda para começar.';
    }
    async function carregar(){
      if(ocupado)return;
      travar(true);avisar('Buscando mapas da fazenda…');
      try{
        const res=await sb.from('areas_fazenda').select('id,nome_area,tipo_area,geojson,status_area').eq('propriedade_id',fazenda).order('created_at',{ascending:false});
        if(res.error)throw res.error;
        rows=(res.data||[]).filter(x=>x.geojson?.type==='FeatureCollection');
        render();pronto=true;avisar('Mapas atualizados.');
        if(preview)enquadrar(preview);
      }catch(e){avisar(erro(e),true);}finally{travar(false);}
    }
    arquivo.onchange=async()=>{
      const file=arquivo.files[0];if(!file)return;
      limpar();travar(true);avisar('Lendo o arquivo neste aparelho…');
      try{
        rascunho=await ler(file);
        nome.value=file.name.replace(/\.[^.]+$/,'').slice(0,100);
        tipo.value=rascunho.geojson.features.some(f=>f.geometry.type.includes('Polygon'))?'PERIMETRO':'CERCA';
        $('mfRevisao').hidden=false;desenhar();
        avisar('Prévia tracejada · '+rascunho.geojson.features.length+(rascunho.geojson.features.length===1?' elemento. ':' elementos. ')+(rascunho.ignorados?rascunho.ignorados+' ponto(s) ignorados. ':'')+'Confira a posição antes de salvar.');
      }catch(e){limpar();avisar(erro(e),true);}finally{travar(false);}
    };
    tipo.onchange=desenhar;nome.onchange=desenhar;
    $('mfCancelar').onclick=()=>{limpar();avisar('Prévia descartada.');};
    $('mfSalvar').onclick=async()=>{
      if(ocupado||!rascunho)return;
      const car=rascunho.geojson.features[0]?.properties?.sicar;
      if(car&&cadastrado(car)){avisar('Este CAR já foi adicionado à fazenda.',true);return;}
      if(!nome.value.trim()){avisar('Dê um nome ao mapa.',true);return;}
      travar(true);avisar('Salvando na fazenda…');
      try{
        const row={propriedade_id:fazenda,nome_area:nome.value.trim(),tipo_area:tipo.value,geojson:rascunho.geojson};
        const res=await sb.from('areas_fazenda').insert(row).select('id,status_area').single();
        if(res.error)throw res.error;
        rows.unshift({...row,...res.data});limpar();render();avisar('Mapa salvo na nuvem para esta fazenda.');
      }catch(e){avisar(erro(e),true);}finally{travar(false);}
    };
    $('mfAtualizar').onclick=carregar;$('mfArquivoMorto').onchange=render;
    return {buscarPonto(p){
      $('carBox').open=true;
      $('carBox').scrollIntoView({block:'center'});
      if(!$('carUF').value){resetBusca();ponto=p;$('carRepeat').hidden=false;carMsg('Selecione a UF e toque em Buscar de novo.');return;}
      buscar(p);
    },abrir(){if(!pronto)carregar();},rever(){if(preview)enquadrar(preview);}};
  }
  return {criar,ler,camada};
})();

