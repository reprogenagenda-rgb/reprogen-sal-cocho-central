begin;
do $$
declare s jsonb; f uuid; u uuid; pr uuid; op text:=gen_random_uuid()::text; p jsonb; a jsonb; b jsonb; c uuid; conferido jsonb; d jsonb; destino uuid;
begin
select id into strict f from public.propriedades where nome_fazenda='FAZENDA TESTE SUPABASE 01';
select id into strict u from public.usuarios_app where propriedade_id=f and status_usuario='ATIVO' and perfil_usuario='FUNCIONARIO_CAMPO' limit 1;
select id into strict pr from public.produtos where propriedade_id=f and status_produto='ATIVO' limit 1;
a:=jsonb_build_object('propriedade_id',f,'usuario_id',u,'produto_id',pr,'data_hora_iso',now(),'quantidade_kg',12,'observacoes','COCHO_PROVISORIO_ORIGEM=PROV-COCHO-'||op,'id_operacao_cliente',op);
p:=jsonb_build_object('origem_campo','PROV-COCHO-'||op,'nome_cocho','Teste rollback','codigo_cocho','TESTE','gps_lat',-1,'gps_lng',-44);
b:=cocho_privado.gravar(a,p); c:=(b->>'cocho_id')::uuid;
select jsonb_build_object('nome',op,'codigo','T-'||left(op,7),'raio',50,'versao',updated_at) into d from public.cochos where id=c;
conferido:=jsonb_build_object(b->>'id',jsonb_build_array(pr,12));
insert into cocho_privado.sessoes(token_hash,usuario) values(extensions.digest(op,'sha256'),u);
perform set_config('request.headers',jsonb_build_object('x-cocho-session',op)::text,true);
set local role anon;
s:=public.cocho_enviar_verificado(a||jsonb_build_object('id_operacao_cliente',op||'2'),p||jsonb_build_object('origem_campo','PROV-COCHO-'||op||'2'));
if not (s?'conferir') then raise exception 'sem aviso'; end if;
s:=public.cocho_enviar_verificado(a,p);
if s->>'id' is distinct from b->>'id' then raise exception 'reenvio'; end if;
reset role;
if (select count(*) from public.lancamentos_cocho where cocho_id=c)<>1 then raise exception 'duplicado'; end if;
end $$;select 'ok' as duplicidade;rollback;
