begin;
do $$
declare f uuid; k text; convite text:=gen_random_uuid()::text; t jsonb; u uuid; logint text:=gen_random_uuid()::text; pin text:=floor(random()*900000+100000)::text; a jsonb; o uuid; 
begin
 select id,chave_fazenda into strict f,k from public.propriedades limit 1;
 insert into cocho_privado.convites(fazenda,codigo_hash) values(f,extensions.digest(convite,'sha256')) on conflict(fazenda) do update set codigo_hash=excluded.codigo_hash,expira=now()+interval '1 hour';
 set local role anon;
 if exists(select from public.propriedades) or exists(select from public.lancamentos_cocho) then raise exception 'anon'; end if;
 if not public.cocho_ativar(convite,'Teste',logint,pin) or public.cocho_ativar(convite,'Teste',logint,pin) then raise exception 'ativação'; end if;
 if public.cocho_login(k,logint,'errado',true) is not null then raise exception 'pin'; end if;
 t:=public.cocho_login(k,logint,pin,true);
 if t is null then raise exception 'admin'; end if;
 perform set_config('request.headers',jsonb_build_object('x-cocho-session',t->>'token')::text,true);
 if not exists(select from public.propriedades where id=f) then raise exception 'leitura'; end if;
 insert into public.usuarios_app(propriedade_id,chave_fazenda,nome_usuario,login_usuario,pin_mascarado,perfil_usuario)
 values(f,k,'Teste',logint||'c',pin,'FUNCIONARIO_CAMPO') returning id into u;
 select id into strict o from public.cochos where propriedade_id=f and status_cocho='ATIVO' limit 1;
 a:=jsonb_build_object('propriedade_id',f,'cocho_id',o,'usuario_id',u,'produto_id',(select id from public.produtos where propriedade_id=f and status_produto='ATIVO' limit 1),'quantidade_kg',2,'data_hora_iso',now(),'id_operacao_cliente',gen_random_uuid());
 if public.cocho_login(k,logint||'c',pin,true) is not null then raise exception 'perfil'; end if;
 t:=public.cocho_login(k,logint||'c',pin,false);
 perform set_config('request.headers',jsonb_build_object('x-cocho-session',t->>'token')::text,true);
 if exists(select from public.lancamentos_cocho) or (select count(id) from public.usuarios_app)<>1 then raise exception 'privacidade'; end if;
 if public.cocho_enviar(a)->>'id' is null then raise exception 'envio'; end if;
 begin
 perform public.cocho_enviar(a||jsonb_build_object('propriedade_id',gen_random_uuid()));
 raise exception 'outra fazenda';
 exception when others then if sqlerrm<>'ENTRE_NOVAMENTE_COM_O_USUARIO_DO_LANCAMENTO' then raise; end if; end;
 update public.cochos set nome_cocho='Teste' where id=o;
 if found then raise exception 'edicao'; end if;
 perform public.cocho_sair();
 if exists(select from public.cochos) then raise exception 'logout'; end if;
 reset role;
end $$;
select 'ok' as resultado;
rollback;
