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
 a:='{"type":"FeatureCollection","features":[{"type":"Feature","geometry":{"type":"Polygon","coordinates":[[[-47,-1],[-47,-2],[-48,-2],[-47,-1]]]},"properties":{}}]}'::jsonb;
 insert into public.areas_fazenda(propriedade_id,nome_area,tipo_area,geojson) values(f,logint,'PERIMETRO',a) returning id into o;
 update public.areas_fazenda set status_area='ARQUIVADA' where id=o;
 if not exists(select from public.areas_fazenda where id=o and status_area='ARQUIVADA') then raise exception 'arquivar'; end if;
 update public.areas_fazenda set status_area='ATIVA' where id=o;
 if not found then raise exception 'restaurar'; end if;
 begin
 insert into public.areas_fazenda(propriedade_id,nome_area,tipo_area,geojson) values(gen_random_uuid(),logint,'PERIMETRO',a);
 raise exception 'outra fazenda';
 exception when insufficient_privilege then null; end;
 t:=public.cocho_login(k,logint||'c',pin,false);
 if t is null then raise exception 'campo'; end if;
 perform set_config('request.headers',jsonb_build_object('x-cocho-session',t->>'token')::text,true);
 if exists(select from public.areas_fazenda where id=o) then raise exception 'leitura campo'; end if;
 begin
 insert into public.areas_fazenda(propriedade_id,nome_area,tipo_area,geojson) values(f,logint||'c','PERIMETRO',a);
 raise exception 'escrita campo';
 exception when insufficient_privilege then null; end;
 reset role;
end $$;
select 'ok' resultado;
rollback;
