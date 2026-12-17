create function public.cocho_resumo_diario(p_dia date)
returns jsonb language sql stable security invoker set search_path='' as $$
 with fazenda as (
   select fazenda as id from cocho_privado.ator() where admin
 ), dia as (
   select l.id,coalesce(l.data_hora_iso,l.data_hora,l.created_at) as horario,l.cocho_id,
          c.nome_cocho,c.codigo_cocho,p.nome_produto,u.nome_usuario,l.quantidade_kg,
          l.gps_lat,l.gps_lng,c.gps_lat as cocho_lat,c.gps_lng as cocho_lng,l.gps_precisao_m
   from public.lancamentos_cocho l join fazenda f on l.propriedade_id=f.id
   left join public.cochos c on c.id=l.cocho_id and c.propriedade_id=f.id
   left join public.produtos p on p.id=l.produto_id and p.propriedade_id=f.id
   left join public.usuarios_app u on u.id=l.usuario_id and u.propriedade_id=f.id
   where (coalesce(l.data_hora_iso,l.data_hora,l.created_at) at time zone 'America/Sao_Paulo')::date=p_dia
 ), movimentos as (
   select produto_id,sum(case when upper(tipo_movimento) in ('AJUSTE_NEGATIVO','SAIDA','SAÍDA') then -quantidade_kg else quantidade_kg end) as liquido
   from public.movimentacoes_estoque m join fazenda f on m.propriedade_id=f.id group by produto_id
 ), consumo as (
   select produto_id,sum(quantidade_kg) as saida from public.lancamentos_cocho l join fazenda f on l.propriedade_id=f.id group by produto_id
 ), saldos as (
   select p.nome_produto,p.saldo_minimo_kg,coalesce(m.liquido,0)-coalesce(c.saida,0) as saldo
   from public.produtos p join fazenda f on p.propriedade_id=f.id
   left join movimentos m on m.produto_id=p.id left join consumo c on c.produto_id=p.id
 )
 select jsonb_build_object('registros',coalesce((select jsonb_agg(d order by horario desc) from dia d),'[]'::jsonb),
   'estoque',coalesce((select jsonb_agg(s order by nome_produto) from saldos s),'[]'::jsonb)) from fazenda
$$;
revoke all on function public.cocho_resumo_diario(date) from public;
grant execute on function public.cocho_resumo_diario(date) to anon,authenticated;
