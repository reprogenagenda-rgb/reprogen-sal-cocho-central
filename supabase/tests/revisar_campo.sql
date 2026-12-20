begin;
do $$
declare f uuid; u uuid; pr uuid; op text:=gen_random_uuid()::text; p jsonb; a jsonb; b jsonb; c uuid; conferido jsonb; d jsonb; destino uuid;
begin
select id into strict f from public.propriedades where nome_fazenda='FAZENDA TESTE SUPABASE 01';
select id into strict u from public.usuarios_app where propriedade_id=f and status_usuario='ATIVO' limit 1;
select id into strict pr from public.produtos where propriedade_id=f and status_produto='ATIVO' limit 1;
a:=jsonb_build_object('propriedade_id',f,'usuario_id',u,'produto_id',pr,'data_hora_iso',now(),'quantidade_kg',12,'observacoes','COCHO_PROVISORIO_ORIGEM=PROV-COCHO-'||op,'id_operacao_cliente',op);
p:=jsonb_build_object('origem_campo','PROV-COCHO-'||op,'nome_cocho','Teste rollback','codigo_cocho','TESTE','gps_lat',-1,'gps_lng',-44);
b:=cocho_privado.gravar(a,p); c:=(b->>'cocho_id')::uuid;
select jsonb_build_object('nome',op,'codigo','T-'||left(op,7),'raio',50,'versao',updated_at) into d from public.cochos where id=c;
conferido:=jsonb_build_object(b->>'id',jsonb_build_array(pr,12));
begin
 perform public.cocho_revisar_campo(f,c,'{}',d);
 raise exception 'desatualizado';
exception when others then if sqlerrm<>'ENTREGAS_ALTERADAS' then raise; end if; end;
destino:=public.cocho_revisar_campo(f,c,conferido,d);
if destino<>c or not exists(select from public.cochos where id=c and status_cocho='ATIVO') then raise exception 'cadastro'; end if;
if cocho_privado.gravar(a,p)->>'id' <> b->>'id' then raise exception 'reenvio'; end if;
if (select sum(quantidade_kg) from public.lancamentos_cocho where cocho_id=c)<>12 then raise exception 'estoque'; end if;
begin
 perform public.cocho_revisar_campo(f,c,conferido,d);
 raise exception 'duplo';
exception when others then if sqlerrm<>'RECARREGUE_PROVISORIOS' then raise; end if; end;
end $$;
select 'ok' as revisao;
rollback;
