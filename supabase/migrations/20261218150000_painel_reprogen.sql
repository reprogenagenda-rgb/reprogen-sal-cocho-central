-- O painel tem identidade e sessões próprias. Nenhum perfil da fazenda é global.
create table cocho_privado.rg_conta (
 login text primary key, segredo bytea not null,
 alterado timestamptz not null default now()
);
create table cocho_privado.rg_sessao (
 hash bytea primary key, login text not null references cocho_privado.rg_conta on delete cascade,
 vence timestamptz not null default now()+interval '2 hours'
);
create table cocho_privado.rg_log (
 instante timestamptz not null default clock_timestamp(), login text not null,
 acao text not null, fazenda uuid, alvo uuid
);
alter table cocho_privado.rg_conta enable row level security;
alter table cocho_privado.rg_sessao enable row level security;
alter table cocho_privado.rg_log enable row level security;
revoke all on cocho_privado.rg_conta,cocho_privado.rg_sessao,cocho_privado.rg_log from public,anon,authenticated;

create function cocho_privado.rg(d jsonb) returns jsonb
language plpgsql security definer set search_path='' as $rg$
declare
 op text:=d->>'acao'; conta text; token text; h bytea; f uuid; alvo uuid; k text; datafim timestamptz;
 hoje date:=(now() at time zone 'America/Sao_Paulo')::date;
 ini date; res jsonb; estado text;
begin
 if op='entrar' then
  -- Apenas chaves aleatórias de alta entropia, provisionadas fora do app.
  select a.login into conta from cocho_privado.rg_conta a where a.login=lower(trim(d->>'login'))
    and a.segredo=extensions.digest(d->>'senha','sha256');
  if conta is null then raise exception 'RG_NEGADO';end if;
  token:=encode(extensions.gen_random_bytes(32),'hex');
  delete from cocho_privado.rg_sessao where vence<=now();
  insert into cocho_privado.rg_sessao(hash,login) values(extensions.digest(token,'sha256'),conta) returning vence into datafim;
  insert into cocho_privado.rg_log(login,acao) values(conta,op);
  return jsonb_build_object('token',token,'vence',datafim);
 end if;
 h:=extensions.digest(d->>'token','sha256');
 select s.login into conta from cocho_privado.rg_sessao s where s.hash=h and s.vence>now();
 if conta is null then raise exception 'RG_NEGADO';end if;
 if op='sair' then
  delete from cocho_privado.rg_sessao where hash=h;
  return 'true';
 elsif op='convite' then
  token:=upper(encode(extensions.gen_random_bytes(16),'hex'));
  k:='COCHO-'||upper(encode(extensions.gen_random_bytes(8),'hex'));
  insert into cocho_privado.convites_nova_fazenda(codigo_hash,chave) values(extensions.digest(token,'sha256'),k) returning expira into datafim;
  res:=jsonb_build_object('codigo',token,'chave',k,'expira',datafim);
 elsif op='cancelar' then
  delete from cocho_privado.convites_nova_fazenda where chave=d->>'chave' and expira>now();
  if not found then raise exception 'RG_CONVITE';end if;
  res:='true';
 elsif op='resumo' then
  ini:=hoje-case d->>'dias' when '1' then 0 when '30' then 29 when '90' then 89 else 6 end;
  with consumo as (
   select l.propriedade_id fid, l.produto_id pid,sum(l.quantidade_kg) qtd
   from public.lancamentos_cocho l group by 1,2
  ), mov as (
   select m.propriedade_id fid,m.produto_id pid,sum(case when upper(m.tipo_movimento) in ('AJUSTE_NEGATIVO','SAIDA','SAÍDA') then -m.quantidade_kg else m.quantidade_kg end) qtd
   from public.movimentacoes_estoque m group by 1,2
  ), saldo as (
   select p.propriedade_id fid,p.nome_produto nome,p.saldo_minimo_kg minimo,coalesce(m.qtd,0)-coalesce(c.qtd,0) kg
   from public.produtos p left join mov m on m.fid=p.propriedade_id and m.pid=p.id
   left join consumo c on c.fid=p.propriedade_id and c.pid=p.id
  ), saldos as (
   select fid,sum(kg) kg,count(*) filter(where kg<=coalesce(minimo,0)) baixo,
   jsonb_agg(jsonb_build_object('nome',nome,'kg',kg,'min',minimo) order by nome) produtos from saldo group by fid
  ), reg as (
   select propriedade_id fid,quantidade_kg,created_at,(coalesce(data_hora_iso,data_hora,created_at) at time zone 'America/Sao_Paulo')::date dia from public.lancamentos_cocho
  ), totais as (
   select fid,max(created_at) ultimo,count(*) filter(where dia between ini and hoje) n,
   sum(quantidade_kg) filter(where dia between ini and hoje) kg from reg group by fid
  ), faz as (
   select p.id,p.nome_fazenda nome,p.status_fazenda status,p.municipio,p.estado uf,
    coalesce(t.n,0) n,coalesce(t.kg,0) kg,t.ultimo,coalesce(s.kg,0) saldo,coalesce(s.baixo,0) baixo,coalesce(s.produtos,'[]') produtos
   from public.propriedades p left join totais t on t.fid=p.id left join saldos s on s.fid=p.id
  )
  select jsonb_build_object('agora',now(),'inicio',ini,'fim',hoje,
   'fazendas',coalesce((select jsonb_agg(faz order by faz.nome) from faz),'[]'),
   'convites',coalesce((select jsonb_agg(jsonb_build_object('chave',chave,'expira',expira) order by expira desc) from cocho_privado.convites_nova_fazenda where expira>now()),'[]')) into res;
  return res;
 else
  f:=(d->>'fazenda')::uuid;
  select chave_fazenda into k from public.propriedades where id=f and status_fazenda='ATIVA';
  if k is null then raise exception 'RG_FAZENDA';end if;
  if op='detalhes' then
   return jsonb_build_object('chave',k,
    'equipe',coalesce((select jsonb_agg(jsonb_build_object('id',id,'nome',nome_usuario,'login',login_usuario,'perfil',perfil_usuario,'status',status_usuario) order by nome_usuario) from public.usuarios_app where propriedade_id=f),'[]'),
    'registros',coalesce((select jsonb_agg(r order by r.recebido desc) from (
      select l.created_at recebido,coalesce(l.data_hora_iso,l.data_hora,l.created_at) horario,c.nome_cocho cocho,p.nome_produto produto,u.nome_usuario operador,l.quantidade_kg kg
      from public.lancamentos_cocho l left join public.cochos c on c.id=l.cocho_id and c.propriedade_id=f
      left join public.produtos p on p.id=l.produto_id and p.propriedade_id=f left join public.usuarios_app u on u.id=l.usuario_id and u.propriedade_id=f
      where l.propriedade_id=f order by l.created_at desc limit 30) r),'[]'));
  elsif op='funcionario' then
   if coalesce(length(trim(d->>'nome')),0) not between 2 and 100 or coalesce(d->>'usuario','') !~ '^[A-Za-z0-9_.-]{3,40}$' or coalesce(d->>'pin','') !~ '^[0-9]{6,12}$' then raise exception 'RG_DADOS';end if;
   insert into public.usuarios_app(propriedade_id,chave_fazenda,nome_usuario,login_usuario,pin_mascarado,perfil_usuario,status_usuario)
   values(f,k,trim(d->>'nome'),d->>'usuario',d->>'pin','FUNCIONARIO_CAMPO','ATIVO') returning id into alvo;
   res:='true';
  elsif op in ('bloquear','liberar') then
   alvo:=(d->>'alvo')::uuid;
   estado:=case when op='bloquear' then 'INATIVO' else 'ATIVO' end;
   update public.usuarios_app set status_usuario=estado,updated_at=now()
     where id=alvo and propriedade_id=f and perfil_usuario='FUNCIONARIO_CAMPO' and status_usuario<>estado;
   if not found then raise exception 'RG_FUNCIONARIO';end if;
   delete from cocho_privado.sessoes where usuario=alvo;
   res:='true';
  else raise exception 'RG_OP';end if;
 end if;
 insert into cocho_privado.rg_log(login,acao,fazenda,alvo) values(conta,op,f,alvo);
 return res;
exception when unique_violation then raise exception 'RG_DUPLICADO';
end $rg$;
create function public.cocho_reprogen(p_dados jsonb) returns jsonb language sql security invoker set search_path='' as $$select cocho_privado.rg($1)$$;
revoke all on function cocho_privado.rg(jsonb),public.cocho_reprogen(jsonb) from public;
grant execute on function cocho_privado.rg(jsonb),public.cocho_reprogen(jsonb) to anon,authenticated;

