begin;

do $$
declare a jsonb; b jsonb; p jsonb; s jsonb; o uuid; f uuid; op text:=gen_random_uuid()::text; orig text:='PROV-COCHO-'||op;
begin
 select propriedade_id,id into strict f,o from public.cochos where status_cocho='ATIVO' limit 1;
 a:=jsonb_build_object('propriedade_id',f,'usuario_id',(select id from public.usuarios_app where propriedade_id=f and status_usuario='ATIVO' limit 1),'produto_id',(select id from public.produtos where propriedade_id=f and status_produto='ATIVO' limit 1),'data_hora_iso',now(),'quantidade_kg',12,'observacoes','nota | COCHO_PROVISORIO_ORIGEM='||orig,'id_operacao_cliente',op);
 p:=jsonb_build_object('origem_campo',orig,'nome_cocho','Teste rollback','codigo_cocho','TESTE','gps_lat',-1,'gps_lng',-44);
 b:=cocho_privado.gravar(a,p);
 if cocho_privado.gravar(a,p)->>'id' <> b->>'id' then raise exception 'duplicado'; end if;
 begin
 perform cocho_privado.gravar(a||'{"quantidade_kg":45}',p);
 raise exception 'duplicado aceito';
 exception when others then if sqlerrm<>'CONFLITO_OPERACAO' then raise; end if; end;
 s:=cocho_privado.gravar(a||jsonb_build_object('id_operacao_cliente',op||'2'),p);
 if s->>'cocho_id'<>b->>'cocho_id' then raise exception 'cocho duplicado'; end if;
 if public.cocho_confirmar(f,array[(b->>'cocho_id')::uuid],o)<>2 then raise exception 'transferencia'; end if;
 s:=cocho_privado.gravar(a||jsonb_build_object('id_operacao_cliente',op||'3'),p);
 if (s->>'cocho_id')::uuid<>o then raise exception 'destino'; end if;
 if (select count(*) from public.lancamentos_cocho where cocho_id=o and observacoes=a->>'observacoes')<>3 then raise exception 'historico'; end if;
 perform cocho_privado.gravar(a||jsonb_build_object('id_operacao_cliente',op||'4','cocho_id',o),null);
end $$;
select 'ok' as resultado;
rollback;
