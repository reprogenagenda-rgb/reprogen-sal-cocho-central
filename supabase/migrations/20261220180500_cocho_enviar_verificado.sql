create or replace function public.cocho_enviar_verificado(p_item jsonb,p_provisorio jsonb)
returns jsonb language plpgsql security invoker set search_path=pg_catalog,public,pg_temp as $$
declare f uuid:=(p_item->>'propriedade_id')::uuid; lat float8:=(p_provisorio->>'gps_lat')::float8; lng float8:=(p_provisorio->>'gps_lng')::float8; perto jsonb;
begin
 if not exists(select from cocho_privado.ator() where fazenda=f and usuario=(p_item->>'usuario_id')::uuid)
 then raise exception 'ENTRE_NOVAMENTE_COM_O_USUARIO_DO_LANCAMENTO'; end if;
 if p_provisorio is not null then
   perform pg_advisory_xact_lock(hashtextextended(f::text,95));
   if not exists(select from public.cochos where propriedade_id=f and origem_campo=p_provisorio->>'origem_campo') then
     select jsonb_agg(t) into perto from (
       select id,nome_cocho,codigo_cocho,status_cocho,gps_lat,gps_lng,propriedade_id
       from public.cochos where propriedade_id=f and status_cocho in ('ATIVO','PROVISORIO_PENDENTE_CONFIRMACAO')
       and gps_lat is not null and gps_lng is not null
       and power(sin(radians(gps_lat-lat)/2),2)+cos(radians(lat))*cos(radians(gps_lat))*power(sin(radians(gps_lng-lng)/2),2)<=power(sin(30.0/12742000),2)
     ) t;
     if perto is not null then return jsonb_build_object('conferir',perto); end if;
   end if;
 end if;
 return public.cocho_enviar(p_item,p_provisorio);
end $$;
revoke all on function public.cocho_enviar_verificado(jsonb,jsonb) from public;
grant execute on function public.cocho_enviar_verificado(jsonb,jsonb) to anon,authenticated;
