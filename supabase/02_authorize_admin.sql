-- Antes: Authentication > Users > Add user > Create new user.
-- Troque o e-mail abaixo pelo e-mail EXATO desse usuário e execute no SQL Editor.
-- Este comando autoriza essa pessoa a administrar produtos e fotos.
do $$
declare
  admin_email text := 'SUBSTITUA_PELO_EMAIL_DO_ADMIN';
  admin_id uuid;
begin
  if admin_email = 'SUBSTITUA_PELO_EMAIL_DO_ADMIN' then
    raise exception 'Substitua o e-mail antes de executar.';
  end if;
  select id into admin_id from auth.users where lower(email) = lower(btrim(admin_email));
  if admin_id is null then
    raise exception 'Usuário não encontrado. Crie-o em Authentication > Users primeiro.';
  end if;
  insert into public.ioio_admins (user_id) values (admin_id)
    on conflict (user_id) do nothing;
  raise notice 'Administrador autorizado: %', admin_email;
end;
$$;
