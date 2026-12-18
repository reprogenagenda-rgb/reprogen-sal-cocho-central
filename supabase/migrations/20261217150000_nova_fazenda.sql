alter policy leitura on public.propriedades using (id=(select a.fazenda from cocho_privado.ator() a where a.admin));

create table cocho_privado.convites_nova_fazenda(
 codigo_hash bytea primary key, chave text unique not null,
 expira timestamptz not null default now()+interval '14 days');
alter table cocho_privado.convites_nova_fazenda enable row level security;
revoke all on cocho_privado.convites_nova_fazenda from public,anon,authenticated;

create function cocho_privado.nova_fazenda(d jsonb) returns text
language plpgsql security definer set search_path='' as $$
declare
 k text; f uuid; nome text:=trim(d->>'fazenda'); pessoa text:=trim(d->>'nome');
 login text:=trim(d->>'login'); pin text:=d->>'pin';
begin
 if coalesce(length(nome),0) not between 2 and 120 or coalesce(length(pessoa),0) not between 2 and 100
 or coalesce(login,'') !~ '^[a-zA-Z0-9_.-]{3,40}$' or coalesce(pin,'') !~ '^[0-9]{6,12}$'
 then raise exception 'DADOS_INVALIDOS'; end if;
 delete from cocho_privado.convites_nova_fazenda
 where codigo_hash=extensions.digest(trim(d->>'codigo'),'sha256') and expira>now() returning chave into k;
 if k is null then return null; end if;
 insert into public.propriedades(chave_fazenda,nome_fazenda,status_fazenda)
 values(k,nome,'ATIVA') returning id into f;
 insert into public.usuarios_app(propriedade_id,chave_fazenda,nome_usuario,login_usuario,pin_mascarado,perfil_usuario,status_usuario)
 values(f,k,pessoa,login,pin,'PROPRIETARIO','ATIVO');
 return k;
end $$;
create function public.cocho_nova_fazenda(p_dados jsonb) returns text language sql security invoker set search_path='' as $$select cocho_privado.nova_fazenda($1)$$;
revoke all on function public.cocho_nova_fazenda(jsonb),cocho_privado.nova_fazenda(jsonb) from public;
grant execute on function public.cocho_nova_fazenda(jsonb),cocho_privado.nova_fazenda(jsonb) to anon,authenticated;

create or replace function cocho_privado.salvar_propriedade(d jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare
 f uuid; nome text; uf text; v_car text; doc text; fone text; area numeric; lat numeric; lng numeric; r jsonb;
begin
 select a.fazenda into f from cocho_privado.ator() a where a.admin;
 if f is null then raise exception 'SOMENTE_ADMINISTRADOR_DA_FAZENDA'; end if;
 if jsonb_typeof(d) is distinct from 'object' then raise exception 'DADOS_INVALIDOS'; end if;

 if not (d ?& array['nome_fazenda','proprietario','cpf_cnpj','municipio','estado','car','area_ha','gps_lat','gps_lng','telefone','observacoes','versao']) then raise exception 'CADASTRO_INCOMPLETO'; end if;
 nome:=nullif(trim(d->>'nome_fazenda'),'');
 if nome is null or length(nome)<2 or length(nome)>120 then raise exception 'NOME_DA_FAZENDA_DE_2_A_120_LETRAS'; end if;

 uf:=upper(nullif(trim(d->>'estado'),''));
 if uf is not null and uf !~ '^[A-Z]{2}$' then raise exception 'UF_COM_2_LETRAS'; end if;

 v_car:=upper(regexp_replace(coalesce(d->>'car',''),'\s','','g'));
 v_car:=nullif(v_car,'');
 if v_car is not null and (length(v_car)>80 or v_car !~ '^[A-Z]{2}-[0-9]{7}-[0-9A-Z.]{4,}$') then
   raise exception 'CAR_NO_FORMATO_UF-0000000-CODIGO';
 end if;

 doc:=nullif(regexp_replace(coalesce(d->>'cpf_cnpj',''),'[^0-9]','','g'),'');
 if doc is not null and length(doc) not in (11,14) then raise exception 'CPF_COM_11_OU_CNPJ_COM_14_NUMEROS'; end if;

 fone:=nullif(regexp_replace(coalesce(d->>'telefone',''),'[^0-9]','','g'),'');
 if fone is not null and length(fone) not between 10 and 13 then raise exception 'TELEFONE_COM_DDD'; end if;

 begin
   area:=nullif(trim(d->>'area_ha'),'')::numeric;
   lat:=nullif(trim(d->>'gps_lat'),'')::numeric;
   lng:=nullif(trim(d->>'gps_lng'),'')::numeric;
 exception when invalid_text_representation then raise exception 'NUMERO_INVALIDO'; end;
 if area is not null and (area<=0 or area>10000000) then raise exception 'AREA_EM_HECTARES_INVALIDA'; end if;
 if (lat is null)<>(lng is null) then raise exception 'INFORME_LATITUDE_E_LONGITUDE'; end if;
 if lat is not null and (lat not between -90 and 90 or lng not between -180 and 180) then raise exception 'COORDENADAS_INVALIDAS'; end if;

 update public.propriedades set
   nome_fazenda=nome,
   proprietario=nullif(trim(d->>'proprietario'),''),
   cpf_cnpj=doc,
   municipio=nullif(trim(d->>'municipio'),''),
   estado=uf,
   car=v_car,
   area_ha=area,
   gps_lat=lat,
   gps_lng=lng,
   telefone=fone,
   observacoes=nullif(trim(d->>'observacoes'),''),
   updated_at=now()
 where id=f and updated_at is not distinct from (d->>'versao')::timestamptz
 returning jsonb_build_object('id',id,'chave_fazenda',chave_fazenda,'nome_fazenda',nome_fazenda,'proprietario',proprietario,
   'cpf_cnpj',cpf_cnpj,'municipio',municipio,'estado',estado,'car',car,'area_ha',area_ha,'gps_lat',gps_lat,
   'gps_lng',gps_lng,'telefone',telefone,'observacoes',observacoes,'status_fazenda',status_fazenda,'updated_at',updated_at)
 into r;
 if not found then raise exception 'CADASTRO_DESATUALIZADO'; end if;
 return r;
end $$;


