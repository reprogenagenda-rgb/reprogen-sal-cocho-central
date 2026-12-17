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
    function render(){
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
    return {abrir(){if(!pronto)carregar();},rever(){if(preview)enquadrar(preview);}};
  }
  return {criar,ler,camada};
})();

