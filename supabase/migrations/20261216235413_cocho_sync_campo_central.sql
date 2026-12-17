-- Compatível com a fila V1.2.3. As funções respeitam as políticas do chamador.
alter table public.cochos add column origem_campo text, add column oficial_id uuid references public.cochos(id);
create unique index cochos_origem_campo on public.cochos(propriedade_id,origem_campo) where origem_campo is not null;

create function public.cocho_enviar(p_item jsonb, p_provisorio jsonb default null)
returns jsonb language plpgsql security invoker set search_path=pg_catalog,public,pg_temp as $$
declare
  l public.lancamentos_cocho;
  anterior public.lancamentos_cocho;
  c public.cochos;
  destino public.cochos;
  local_id text := p_provisorio->>'origem_campo';
begin
  l := jsonb_populate_record(null::public.lancamentos_cocho,p_item);
  if nullif(trim(l.id_operacao_cliente),'') is null or l.quantidade_kg is null or l.quantidade_kg <= 0 or l.data_hora_iso is null then
    raise exception 'LANCAMENTO_INVALIDO';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(l.id_operacao_cliente,0));
  select * into anterior from public.lancamentos_cocho where id_operacao_cliente=l.id_operacao_cliente;
  if found then
    if (anterior.propriedade_id,anterior.usuario_id,anterior.produto_id,anterior.quantidade_kg,anterior.data_hora_iso)
       is distinct from (l.propriedade_id,l.usuario_id,l.produto_id,l.quantidade_kg,l.data_hora_iso)
       or (local_id is null and anterior.cocho_id is distinct from l.cocho_id)
       or (local_id is not null and strpos(coalesce(anterior.observacoes,''),'COCHO_PROVISORIO_ORIGEM='||local_id)=0) then
      raise exception 'CONFLITO_OPERACAO';
    end if;
    return jsonb_build_object('id',anterior.id,'cocho_id',anterior.cocho_id,'reenvio',true);
  end if;
  if not exists(select from public.produtos where id=l.produto_id and propriedade_id=l.propriedade_id and status_produto='ATIVO')
     or not exists(select from public.usuarios_app where id=l.usuario_id and propriedade_id=l.propriedade_id and status_usuario='ATIVO') then
    raise exception 'PRODUTO_OU_USUARIO_INVALIDO';
  end if;
  if local_id is not null then
    if local_id !~ '^PROV-COCHO-[a-zA-Z0-9-]+$' then raise exception 'ORIGEM_INVALIDA'; end if;
    perform pg_advisory_xact_lock(hashtextextended(l.propriedade_id::text||local_id,1));
    select * into destino from public.cochos where propriedade_id=l.propriedade_id and
      (origem_campo=local_id or observacoes='Cocho provisório criado pelo App Campo. ID local: '||local_id)
      order by origem_campo nulls last,created_at limit 1 for update;
    if not found then
      c := jsonb_populate_record(null::public.cochos,p_provisorio);
      if c.gps_lat is null or c.gps_lng is null or abs(c.gps_lat)>90 or abs(c.gps_lng)>180 then raise exception 'GPS_PROVISORIO_INVALIDO'; end if;
      if c.lote_id is not null and not exists(select from public.lotes where id=c.lote_id and propriedade_id=l.propriedade_id) then raise exception 'LOTE_INVALIDO'; end if;
      insert into public.cochos(propriedade_id,nome_cocho,codigo_cocho,tipo_cocho,lote_id,gps_lat,gps_lng,gps_precisao_m,gps_data_hora,responsavel_gps,status_cocho,observacoes,raio_aceito_m,origem_campo)
      values(l.propriedade_id,c.nome_cocho,c.codigo_cocho,'COCHO_PROVISORIO',c.lote_id,c.gps_lat,c.gps_lng,c.gps_precisao_m,c.gps_data_hora,c.responsavel_gps,'PROVISORIO_PENDENTE_CONFIRMACAO',c.observacoes,c.raio_aceito_m,local_id) returning * into destino;
    end if;
    l.cocho_id := destino.id;
  end if;
  select * into destino from public.cochos where id=l.cocho_id and propriedade_id=l.propriedade_id for update;
  if destino.status_cocho='PROVISORIO_CONFIRMADO' then
    select * into destino from public.cochos where id=destino.oficial_id and propriedade_id=l.propriedade_id and status_cocho='ATIVO' for update;
  end if;
  if destino.id is null or destino.status_cocho not in ('ATIVO','PROVISORIO_PENDENTE_CONFIRMACAO') then raise exception 'COCHO_INVALIDO_OU_ARQUIVADO'; end if;
  insert into public.lancamentos_cocho(propriedade_id,cocho_id,produto_id,usuario_id,quantidade_kg,data_hora,data_hora_brasilia,data_hora_iso,gps_lat,gps_lng,gps_precisao_m,status_gps,observacoes,id_operacao_cliente,origem_lancamento,status_sync)
  values(l.propriedade_id,destino.id,l.produto_id,l.usuario_id,l.quantidade_kg,l.data_hora_iso,l.data_hora_brasilia,l.data_hora_iso,l.gps_lat,l.gps_lng,l.gps_precisao_m,l.status_gps,l.observacoes,l.id_operacao_cliente,l.origem_lancamento,'SINCRONIZADO') returning id into l.id;
  return jsonb_build_object('id',l.id,'cocho_id',destino.id,'reenvio',false);
end $$;

create function public.cocho_confirmar(p_fazenda uuid,p_origens uuid[],p_oficial uuid)
returns integer language plpgsql security invoker set search_path=pg_catalog,public,pg_temp as $$
declare n integer;
begin
  if coalesce(cardinality(p_origens),0)=0 then raise exception 'SELECIONE_PROVISORIO'; end if;
  perform id from public.cochos where propriedade_id=p_fazenda and id=any(p_origens)
    and status_cocho='PROVISORIO_PENDENTE_CONFIRMACAO' order by id for update;
  get diagnostics n=row_count;
  if n<>cardinality(p_origens) then raise exception 'RECARREGUE_PROVISORIOS'; end if;
  perform id from public.cochos where id=p_oficial and propriedade_id=p_fazenda and status_cocho='ATIVO' for update;
  if not found then raise exception 'OFICIAL_INVALIDO'; end if;
  update public.lancamentos_cocho set cocho_id=p_oficial,updated_at=now()
    where propriedade_id=p_fazenda and cocho_id=any(p_origens);
  get diagnostics n=row_count;
  if exists(select from public.lancamentos_cocho where propriedade_id=p_fazenda and cocho_id=any(p_origens)) then raise exception 'TRANSFERENCIA_INCOMPLETA'; end if;
  update public.cochos set status_cocho='PROVISORIO_CONFIRMADO',oficial_id=p_oficial,updated_at=now()
    where propriedade_id=p_fazenda and id=any(p_origens);
  if (select count(*) from public.cochos where propriedade_id=p_fazenda and id=any(p_origens) and oficial_id=p_oficial)<>cardinality(p_origens) then raise exception 'CONFIRMACAO_INCOMPLETA'; end if;
  return n;
end $$;
revoke all on function public.cocho_enviar(jsonb,jsonb),public.cocho_confirmar(uuid,uuid[],uuid) from public;
grant execute on function public.cocho_enviar(jsonb,jsonb),public.cocho_confirmar(uuid,uuid[],uuid) to anon,authenticated;
