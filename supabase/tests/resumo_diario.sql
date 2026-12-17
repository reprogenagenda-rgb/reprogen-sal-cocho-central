begin;
do $$
declare f uuid;k text;cv text:=gen_random_uuid()::text; lg text:=gen_random_uuid()::text; t jsonb; d date; r jsonb; n integer; saldo numeric;
begin
 select id,chave_fazenda into f,k from public.propriedades limit 1;
 select (coalesce(data_hora_iso,data_hora,created_at) at time zone 'America/Sao_Paulo')::date into d from public.lancamentos_cocho where propriedade_id=f limit 1;
 select count(*) into n from public.lancamentos_cocho where propriedade_id=f and (coalesce(data_hora_iso,data_hora,created_at) at time zone 'America/Sao_Paulo')::date=d;
 select coalesce((select sum(case when tipo_movimento='ENTRADA' or tipo_movimento='AJUSTE_POSITIVO' then quantidade_kg else -quantidade_kg end) from public.movimentacoes_estoque where propriedade_id=f),0)-coalesce((select sum(quantidade_kg) from public.lancamentos_cocho where propriedade_id=f),0) into saldo;
 insert into cocho_privado.convites(fazenda,codigo_hash) values(f,extensions.digest(cv,'sha256')) on conflict(fazenda) do update set codigo_hash=excluded.codigo_hash,expira=now()+interval '1 hour';
 set local role anon;
 if public.cocho_resumo_diario(d) is not null then raise exception 'anon'; end if;
 perform public.cocho_ativar(cv,'teste',lg,'121212');
 t:=public.cocho_login(k,lg,'121212',true);
 perform set_config('request.headers',jsonb_build_object('x-cocho-session',t->>'token')::text,true);
 r:=public.cocho_resumo_diario(d);
 if jsonb_array_length(r->'registros') is distinct from n or (select sum((s->>'saldo')::numeric) from jsonb_array_elements(r->'estoque') s) is distinct from saldo then raise exception 'resumo'; end if;
 reset role;
end $$;
select 'ok' as resultado;
rollback;
