begin;
do $$
declare cod text:=gen_random_uuid()::text; k text:=gen_random_uuid()::text; pin text:=floor(random()*900000+100000)::text; a jsonb; j jsonb;
begin
 insert into cocho_privado.convites_nova_fazenda(codigo_hash,chave) values(extensions.digest(cod,'sha256'),k);
 set local role anon;
 begin perform public.cocho_consultar_car('PA',-1.775,-47.442,500);raise exception 'anon';exception when raise_exception then if sqlerrm<>'CAR_SESSAO' then raise;end if;end;
 perform public.cocho_nova_fazenda(jsonb_build_object('codigo',cod,'fazenda','Teste','nome','Teste','login','teste','pin',pin));
 a:=public.cocho_login(k,'teste',pin,true);
 perform set_config('request.headers',jsonb_build_object('x-cocho-session',a->>'token')::text,true);
 begin perform public.cocho_consultar_car('XX',-1.775,-47.442,500);raise exception 'uf';exception when raise_exception then if sqlerrm<>'CAR_PONTO' then raise;end if;end;
 j:=public.cocho_consultar_car('PA',-1.775,-47.442,500);
 perform set_config('teste.qtd',jsonb_array_length(j->'features')::text,true);
 reset role;
end $$;
select current_setting('teste.qtd') qtd;
rollback;
