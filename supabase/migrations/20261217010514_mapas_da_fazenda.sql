-- Mapas importados na Central. Não conceder escrita nas demais colunas.
grant insert (propriedade_id, nome_area, tipo_area, geojson),
      update (status_area) on public.areas_fazenda to anon, authenticated;

create policy importar_mapa on public.areas_fazenda for insert to anon,authenticated
with check (
  propriedade_id=(select fazenda from cocho_privado.ator() where admin)
  and char_length(trim(nome_area)) between 1 and 100
  and tipo_area in ('PERIMETRO','PASTO','CERCA','OUTRO')
  and status_area='ATIVA'
  and geojson->>'type'='FeatureCollection'
  and jsonb_typeof(geojson->'features')='array'
  and jsonb_array_length(geojson->'features') between 1 and 1000
  and octet_length(geojson::text)<=5000000
);

create policy estado_mapa on public.areas_fazenda for update to anon, authenticated
using (propriedade_id=(select fazenda from cocho_privado.ator() where admin))
with check (propriedade_id=(select fazenda from cocho_privado.ator() where admin)
            and status_area in ('ATIVA','ARQUIVADA'));
