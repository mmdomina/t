-- ============================================================
--  TRISQUELIA · EL ROL DE LA FUNCTION DEL ALTA
-- ============================================================
--  Se corre UNA vez en el SQL Editor de Neon, DESPUÉS de padron.sql.
--
--  La Function del alta necesita llamar a `codigo_pedir()` y a nada
--  más. Con la conexión del dueño de la base podría todo: leer el
--  padrón entero, borrar rondas. Por eso tiene su propio rol, que
--  puede exactamente una cosa.
--
--  OJO: el rol se crea ACÁ, con SQL, y no desde la consola. Los roles
--  que crea la consola de Neon entran en `neon_superuser` y pueden casi
--  todo; los que se crean con SQL no.
--
--  La clave del rol la inventa la base, se muestra UNA vez al final y
--  va derecho a la variable ALTA_DATABASE_URL de la Function. No se
--  guarda en ningún archivo ni en el repositorio.
-- ============================================================

-- ---------- 1. el rol, con una clave larga al azar ----------
create temp table _clave_alta as
  select encode(extensions.gen_random_bytes(24), 'hex') as clave;

do $$
begin
  if exists (select 1 from pg_roles where rolname = 'alta_funcion') then
    execute format('alter role alta_funcion login password %L',
                   (select clave from _clave_alta));
  else
    execute format('create role alta_funcion login password %L',
                   (select clave from _clave_alta));
  end if;
end $$;

-- ---------- 2. lo único que puede ----------
--  Usar el esquema y llamar a codigo_pedir. Todo lo demás que necesita
--  esa función (el padrón, los códigos, el libro de pedidos) lo hace
--  ella misma como dueña: es `security definer`.
revoke all on all tables    in schema public from alta_funcion;
revoke all on all sequences in schema public from alta_funcion;
revoke execute on all functions in schema public from alta_funcion;
grant usage on schema public to alta_funcion;
grant execute on function public.codigo_pedir(text) to alta_funcion;

--  Si una consulta se cuelga, que no se quede con la conexión.
alter role alta_funcion set statement_timeout = '5s';
alter role alta_funcion connection limit 5;

-- ---------- 3. la clave, una sola vez ----------
--  Copiala ahora: con esto se arma ALTA_DATABASE_URL. Si la perdés,
--  volvé a correr este archivo y sale una nueva.
select clave as "clave de alta_funcion (copiala ahora)" from _clave_alta;
drop table _clave_alta;
