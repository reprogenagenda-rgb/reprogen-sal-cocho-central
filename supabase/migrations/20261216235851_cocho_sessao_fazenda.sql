alter function public.normalizar_texto(text) set search_path=pg_catalog,public,pg_temp;
create schema if not exists cocho_privado;
revoke all on schema cocho_privado from public,anon,authenticated;
grant usage on schema cocho_privado to anon,authenticated;
create table cocho_privado.credenciais(
 usuario uuid primary key references public.usuarios_app(id) on delete cascade deferrable initially deferred,
 segredo text not null, tentativas int default 0, bloqueio timestamptz);
create table cocho_privado.sessoes(
 token_hash bytea primary key,usuario uuid not null references public.usuarios_app(id) on delete cascade,
 expira timestamptz not null default now()+interval '7 days');
create table cocho_privado.convites(
 fazenda uuid primary key references public.propriedades(id),codigo_hash bytea unique not null,
 expira timestamptz not null default now()+interval '7 days');
alter table cocho_privado.credenciais enable row level security;
alter table cocho_privado.sessoes enable row level security;
alter table cocho_privado.convites enable row level security;
revoke all on all tables in schema cocho_privado from public,anon,authenticated;
insert into cocho_privado.credenciais(usuario,segredo)
 select id,extensions.crypt(pin_mascarado,extensions.gen_salt('bf',10)) from public.usuarios_app where nullif(pin_mascarado,'') is not null;
update public.usuarios_app set pin_mascarado=null where pin_mascarado is not null;

create function cocho_privado.salvar_pin() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.pin_mascarado is null or new.pin_mascarado !~ '^[0-9]{4,12}$' then raise exception 'PIN_DE_4_A_12_DIGITOS'; end if;
 insert into cocho_privado.credenciais(usuario,segredo) values(new.id,extensions.crypt(new.pin_mascarado,extensions.gen_salt('bf',10)));
 new.pin_mascarado:=null;
 return new;
end $$;
create trigger guardar_pin before insert on public.usuarios_app for each row execute function cocho_privado.salvar_pin();

create function cocho_privado.token() returns bytea language sql stable set search_path='' as $$
 select extensions.digest(nullif(current_setting('request.headers',true),'')::jsonb->>'x-cocho-session','sha256')
$$;
create function cocho_privado.ator() returns table(fazenda uuid,usuario uuid,admin boolean)
language sql stable security definer set search_path='' as $$
 select u.propriedade_id,u.id,u.perfil_usuario in ('PROPRIETARIO','ADMIN_CONSULTORIA')
 from cocho_privado.sessoes s join public.usuarios_app u on u.id=s.usuario
 join public.propriedades p on p.id=u.propriedade_id
 where s.token_hash=cocho_privado.token() and s.expira>now() and u.status_usuario='ATIVO' and p.status_fazenda='ATIVA'
$$;

create function cocho_privado.entrar(chave text,login text,pin text,central boolean) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u public.usuarios_app; p public.propriedades; c cocho_privado.credenciais; t text;
begin
 select * into p from public.propriedades where chave_fazenda=trim(chave) and status_fazenda='ATIVA';
 select * into u from public.usuarios_app where propriedade_id=p.id and login_usuario=trim(login) and status_usuario='ATIVO';
 select * into c from cocho_privado.credenciais where usuario=u.id for update;
 if c.usuario is null or c.bloqueio>now() then return null; end if;
 if pin is null or length(pin)>64 or extensions.crypt(pin,c.segredo) is distinct from c.segredo then
   update cocho_privado.credenciais set tentativas=(tentativas+1)%5,
    bloqueio=case when tentativas>=4 then now()+interval '15 minutes' end where usuario=u.id;
   return null;
 end if;
 if central and u.perfil_usuario not in ('PROPRIETARIO','ADMIN_CONSULTORIA') then return null; end if;
 update cocho_privado.credenciais set tentativas=0,bloqueio=null where usuario=u.id;
 delete from cocho_privado.sessoes where expira<=now();
 t:=encode(extensions.gen_random_bytes(32),'hex');
 insert into cocho_privado.sessoes(token_hash,usuario) values(extensions.digest(t,'sha256'),u.id);
 return jsonb_build_object('token',t,'expira',now()+interval '7 days',
 'usuario',jsonb_build_object('id',u.id,'nome_usuario',u.nome_usuario,'login_usuario',u.login_usuario,'perfil_usuario',u.perfil_usuario,'propriedade_id',p.id),
 'propriedade',jsonb_build_object('id',p.id,'nome_fazenda',p.nome_fazenda,'chave_fazenda',p.chave_fazenda));
end $$;
create function cocho_privado.ativar(codigo text,nome text,login text,pin text) returns boolean
language plpgsql security definer set search_path='' as $$
declare f uuid;
begin
 if coalesce(length(trim(nome)),0)<2 or coalesce(length(trim(login)),0)<3 or coalesce(pin,'') !~ '^[0-9]{6,12}$' then return false; end if;
 delete from cocho_privado.convites where codigo_hash=extensions.digest(trim(codigo),'sha256') and expira>now() returning fazenda into f;
 if f is null then return false; end if;
 insert into public.usuarios_app(propriedade_id,chave_fazenda,nome_usuario,login_usuario,pin_mascarado,perfil_usuario)
 select id,chave_fazenda,trim(nome),trim(login),pin,'PROPRIETARIO' from public.propriedades where id=f;
 return true;
end $$;
create function cocho_privado.sair() returns void language sql security definer set search_path='' as $$
 delete from cocho_privado.sessoes where token_hash=cocho_privado.token()
$$;

-- Apenas o servidor pode escrever como operador. Confere identidade antes de chamar a transação.
alter function public.cocho_enviar(jsonb,jsonb) set schema cocho_privado;
alter function cocho_privado.cocho_enviar(jsonb,jsonb) rename to gravar;
create function cocho_privado.enviar(item jsonb,provisorio jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
begin
 if not exists(select from cocho_privado.ator() where fazenda=(item->>'propriedade_id')::uuid and usuario=(item->>'usuario_id')::uuid)
 then raise exception 'ENTRE_NOVAMENTE_COM_O_USUARIO_DO_LANCAMENTO'; end if;
 return cocho_privado.gravar(item,provisorio);
end $$;
revoke all on all functions in schema cocho_privado from public,anon,authenticated;
grant execute on function cocho_privado.ator(),cocho_privado.entrar(text,text,text,boolean),cocho_privado.ativar(text,text,text,text),cocho_privado.sair(),cocho_privado.enviar(jsonb,jsonb) to anon,authenticated;
create function public.cocho_login(p_chave text,p_login text,p_pin text,p_central boolean) returns jsonb language sql security invoker set search_path='' as $$select cocho_privado.entrar($1,$2,$3,$4)$$;
create function public.cocho_ativar(p_codigo text,p_nome text,p_login text,p_pin text) returns boolean language sql security invoker set search_path='' as $$select cocho_privado.ativar($1,$2,$3,$4)$$;
create function public.cocho_sair() returns void language sql security invoker set search_path='' as $$select cocho_privado.sair()$$;
create function public.cocho_enviar(p_item jsonb,p_provisorio jsonb default null) returns jsonb language sql security invoker set search_path='' as $$select cocho_privado.enviar($1,$2)$$;
grant execute on function public.cocho_login(text,text,text,boolean),public.cocho_ativar(text,text,text,text),public.cocho_sair(),public.cocho_enviar(jsonb,jsonb) to anon,authenticated;
do $$
declare t text; coluna text; pol record;
begin
 foreach t in array array['propriedades','usuarios_app','produtos','lotes','cochos','lancamentos_cocho','movimentacoes_estoque','estoque','areas_fazenda','movimentacoes_lote','operacoes_cliente','auditoria','sync_log'] loop
   coluna:=case when t='propriedades' then 'id' else 'propriedade_id' end;
   for pol in select policyname from pg_policies where schemaname='public' and tablename=t and policyname like 'dev_%' loop
     execute format('drop policy %I on public.%I',pol.policyname,t);
   end loop;
   execute format('revoke all on public.%I from public,anon,authenticated',t);
   execute format('grant select on public.%I to anon,authenticated',t);
   execute format('create policy leitura on public.%I for select to anon,authenticated using (%I=(select fazenda from cocho_privado.ator()%s))',t,coluna,
     case when t in ('propriedades','produtos','cochos','lotes') then '' when t='usuarios_app' then ' where admin or usuario=usuarios_app.id' else ' where admin' end);
   if t in ('usuarios_app','produtos','cochos','lotes','lancamentos_cocho','movimentacoes_estoque') then
     execute format('grant insert on public.%I to anon,authenticated',t);
     execute format('create policy inserir on public.%I for insert to anon,authenticated with check (propriedade_id=(select fazenda from cocho_privado.ator() where admin))',t);
     if t<>'usuarios_app' then
       execute format('grant update on public.%I to anon,authenticated',t);
       execute format('create policy editar on public.%I for update to anon,authenticated using (propriedade_id=(select fazenda from cocho_privado.ator() where admin)) with check (propriedade_id=(select fazenda from cocho_privado.ator() where admin))',t);
     end if;
   end if;
 end loop;
end $$;
revoke select on public.usuarios_app from anon,authenticated;
grant select(id,propriedade_id,nome_usuario,login_usuario,status_usuario,perfil_usuario,created_at) on public.usuarios_app to anon,authenticated;

alter table public.cochos add column if not exists comprimento_m numeric,add column if not exists largura_boca_m numeric,add column if not exists foto_url text;
alter table public.produtos add column if not exists preco_kg numeric;
