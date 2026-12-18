-- Somente a consulta fixa ao SICAR é acessível ao administrador da fazenda.
create schema cocho_sicar;
revoke all on schema cocho_sicar from public,anon,authenticated;
create extension http with schema cocho_sicar;
revoke all on all functions in schema cocho_sicar from public,anon,authenticated;
create function cocho_privado.consultar_car(uf text,lat numeric,lng numeric,metros int) returns jsonb
language plpgsql security definer set search_path='' as $$
declare f uuid; dx numeric; dy numeric; resposta cocho_sicar.http_response; j jsonb; url text;
begin
 select a.fazenda into f from cocho_privado.ator() a where a.admin;
 if f is null then raise exception 'CAR_SESSAO'; end if;
 if uf is null or uf !~ '^(AC|AL|AP|AM|BA|CE|DF|ES|GO|MA|MT|MS|MG|PA|PB|PR|PE|PI|RJ|RN|RS|RO|RR|SC|SP|SE|TO)$'
    or lat is null or lng is null or lat not between -34 and 6 or lng not between -74 and -28
    or metros is null or metros not in (100,500,1500) then raise exception 'CAR_PONTO';end if;
 if not pg_try_advisory_xact_lock(hashtextextended('sicar:'||f::text,0)) then raise exception 'CAR_OCUPADO';end if;
 dy:=metros/111000.0;dx:=dy/cos(radians(lat::float8));
 url:='https://geoserver.car.gov.br/geoserver/sicar/wfs?service=WFS&version=1.0.0&request=GetFeature&typeName=sicar:sicar_imoveis_'||lower(uf)||'&outputFormat=application/json&srsName=EPSG:4326&maxFeatures=60&bbox='||
  round(lng-dx,6)||','||round(lat-dy,6)||','||round(lng+dx,6)||','||round(lat+dy,6)||',EPSG:4326';
 begin
  resposta:=cocho_sicar.http_get(url);
  if resposta.status<>200 then raise exception 'HTTP';end if;
  if octet_length(resposta.content)>7000000 then raise exception 'CAR_LIMITE';end if;
  j:=resposta.content::jsonb;
  if jsonb_typeof(j->'features') is distinct from 'array' then raise exception 'FORMATO';end if;
  return jsonb_build_object('parcial',jsonb_array_length(j->'features')>=60,'features',
   coalesce((select jsonb_agg(jsonb_build_object('type','Feature','geometry',a->'geometry','properties',jsonb_build_object(
    'cod_imovel',a#>>'{properties,cod_imovel}','status_imovel',a#>>'{properties,status_imovel}',
    'municipio',a#>>'{properties,municipio}','area',a#>>'{properties,area}','data_atualizacao',a#>>'{properties,data_atualizacao}')))
   from jsonb_array_elements(j->'features') a where a#>>'{geometry,type}' in ('Polygon','MultiPolygon') and a#>>'{properties,cod_imovel}' is not null),'[]'::jsonb));
 exception when others then
  if sqlerrm='CAR_LIMITE' then raise;end if;
  raise exception 'CAR_INDISPONIVEL';
 end;
end $$;
create function public.cocho_consultar_car(uf text,lat numeric,lng numeric,metros int) returns jsonb
language sql security invoker set search_path='' as $$select cocho_privado.consultar_car($1,$2,$3,$4)$$;
revoke all on function public.cocho_consultar_car(text,numeric,numeric,int),cocho_privado.consultar_car(text,numeric,numeric,int) from public;
grant execute on function public.cocho_consultar_car(text,numeric,numeric,int),cocho_privado.consultar_car(text,numeric,numeric,int) to anon,authenticated;

