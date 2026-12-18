begin;
do $$
declare f uuid; k text; convite text:=gen_random_uuid()::text; t jsonb; logint text:=gen_random_uuid()::text; pin text:=floor(random()*900000+100000)::text; r jsonb;
 ok jsonb:='{"nome_fazenda":"Fazenda Teste","proprietario":"Fulano","cpf_cnpj":"123.456.789-09","municipio":"Irituia","estado":"pa","car":"PA-1503507-0123.4567.89AB.CDEF.0123.4567.89AB.CDEF","area_ha":"350,5","gps_lat":"-1.77","gps_lng":"-47.44","telefone":"(91) 99999-0000","observacoes":"teste"}';
begin
 select id,chave_fazenda into strict f,k from public.propriedades where status_fazenda='ATIVA' limit 1;
 insert into cocho_privado.convites(fazenda,codigo_hash) values(f,extensions.digest(convite,'sha256')) on conflict(fazenda) do update set codigo_hash=excluded.codigo_hash,expira=now()+interval '1 hour';
 set local role anon;
 begin perform public.cocho_salvar_propriedade(ok); raise exception 'sem sessão'; exception when raise_exception then if sqlerrm<>'SOMENTE_ADMINISTRADOR_DA_FAZENDA' then raise; end if; end;
 if not public.cocho_ativar(convite,'Teste',logint,pin) then raise exception 'ativação'; end if;
 t:=public.cocho_login(k,logint,pin,true);
 perform set_config('request.headers',jsonb_build_object('x-cocho-session',t->>'token')::text,true);
 ok:=ok||jsonb_build_object('versao',(select updated_at from public.propriedades where id=f));
 -- vírgula decimal vem convertida pela tela; aqui conferimos que o servidor recusa
 begin perform public.cocho_salvar_propriedade(ok); raise exception 'virgula'; exception when raise_exception then if sqlerrm<>'NUMERO_INVALIDO' then raise; end if; end;
 ok:=jsonb_set(ok,'{area_ha}','"350.5"');
 r:=public.cocho_salvar_propriedade(ok);
 if r->>'estado'<>'PA' or r->>'cpf_cnpj'<>'12345678909' or r->>'telefone'<>'91999990000' or (r->>'area_ha')::numeric<>350.5 or r->>'chave_fazenda'<>k then raise exception 'gravação %',r; end if;
 if not exists(select from public.propriedades where id=f and car like 'PA-1503507-%') then raise exception 'leitura'; end if;
 begin perform public.cocho_salvar_propriedade(jsonb_set(ok,'{car}','"123"')); raise exception 'car'; exception when raise_exception then if sqlerrm<>'CAR_NO_FORMATO_UF-0000000-CODIGO' then raise; end if; end;
 begin perform public.cocho_salvar_propriedade(jsonb_set(ok,'{gps_lng}','null')); raise exception 'gps'; exception when raise_exception then if sqlerrm<>'INFORME_LATITUDE_E_LONGITUDE' then raise; end if; end;
 begin perform public.cocho_salvar_propriedade(jsonb_set(ok,'{nome_fazenda}','" "')); raise exception 'nome'; exception when raise_exception then if sqlerrm<>'NOME_DA_FAZENDA_DE_2_A_120_LETRAS' then raise; end if; end;
 begin update public.propriedades set car='X' where id=f; if found then raise exception 'update direto'; end if; exception when insufficient_privilege then null; end;
 -- usuário de campo não edita
 perform set_config('request.headers','{}',true);
 reset role;
 insert into public.usuarios_app(propriedade_id,chave_fazenda,nome_usuario,login_usuario,pin_mascarado,perfil_usuario) values(f,k,'Campo',logint||'c',pin,'FUNCIONARIO_CAMPO');
 set local role anon;
 t:=public.cocho_login(k,logint||'c',pin,false);
 perform set_config('request.headers',jsonb_build_object('x-cocho-session',t->>'token')::text,true);
 begin perform public.cocho_salvar_propriedade(ok); raise exception 'campo'; exception when raise_exception then if sqlerrm<>'SOMENTE_ADMINISTRADOR_DA_FAZENDA' then raise; end if; end;
 reset role;
end $$;
select 'ok' resultado;
rollback;

