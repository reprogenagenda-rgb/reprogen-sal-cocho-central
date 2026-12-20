create or replace function public.cocho_revisar_campo(p_fazenda uuid,p_id uuid,p_conferido jsonb,p_dados jsonb,p_destino uuid default null)
returns uuid language plpgsql security invoker set search_path=pg_catalog,public,pg_temp as $$
declare c public.cochos; lista jsonb; lote uuid; nome text; codigo text; raio numeric;
begin
  select * into c from public.cochos where propriedade_id=p_fazenda and id=p_id
    and status_cocho='PROVISORIO_PENDENTE_CONFIRMACAO' for update;
  if not found or c.updated_at is distinct from (p_dados->>'versao')::timestamptz then raise exception 'RECARREGUE_PROVISORIOS'; end if;
  select jsonb_object_agg(l.id::text,jsonb_build_array(l.produto_id,l.quantidade_kg)) into lista
    from (select id,produto_id,quantidade_kg from public.lancamentos_cocho where propriedade_id=p_fazenda and cocho_id=p_id order by id for update) l;
  if coalesce(lista,'{}'::jsonb) is distinct from p_conferido then raise exception 'ENTREGAS_ALTERADAS'; end if;
  if p_destino is not null then
    perform public.cocho_confirmar(p_fazenda,array[p_id],p_destino);
    return p_destino;
  end if;
  nome:=nullif(trim(p_dados->>'nome'),''); codigo:=nullif(trim(p_dados->>'codigo'),'');
  lote:=(p_dados->>'lote')::uuid; raio:=(p_dados->>'raio')::numeric;
  if nome is null or codigo is null or raio is null or raio<=0 or c.gps_lat is null or c.gps_lng is null then raise exception 'CONFIRA_CADASTRO'; end if;
  if lote is not null and not exists(select from public.lotes where propriedade_id=p_fazenda and id=lote) then raise exception 'LOTE_INVALIDO'; end if;
  update public.cochos set nome_cocho=nome,codigo_cocho=codigo,lote_id=lote,raio_aceito_m=raio,
    status_cocho='ATIVO',tipo_cocho='COCHO_SAL',updated_at=now(),
    observacoes=concat_ws(' | ',nullif(c.observacoes,''),nullif(trim(p_dados->>'obs'),''),'Cadastro confirmado pela Central em '||now()::text)
    where id=p_id and propriedade_id=p_fazenda and status_cocho='PROVISORIO_PENDENTE_CONFIRMACAO';
  if not found then raise exception 'RECARREGUE_PROVISORIOS'; end if;
  return p_id;
end $$;
revoke all on function public.cocho_revisar_campo(uuid,uuid,jsonb,jsonb,uuid) from public;
grant execute on function public.cocho_revisar_campo(uuid,uuid,jsonb,jsonb,uuid) to anon,authenticated;
