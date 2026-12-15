-- ============================================================
--  TRISQUELIA · SEGURIDAD v28 · se pega UNA vez sobre la base que ya anda
-- ============================================================
--  Neon → SQL Editor → pegar TODO este archivo → Run.
--
--  QUÉ HACE
--  · Revisa forma y rango de todo lo que entra a la ronda —código, id del
--    jugador, llave, vuelta, index, handicap, hoyo, golpes, putts— y corta
--    con error (22023) lo que no tiene forma, sin escribir nada.
--  · Tope de 300 rondas nuevas por hora, en toda la base (error 54000).
--  · `ronda_abrir` ya no entra a una ronda cerrada ni de otro día.
--  · Candado al sumar jugadores: dos a la vez ya no pasan de 8.
--  · `search_path = pg_catalog, public, pg_temp` en todas las security definer.
--  · pgcrypto se muda de `public` a `extensions`, sin acceso de afuera.
--  · Una sola lista de puertas, `cerrar_puertas()`: volver a correr uno de
--    los tres archivos ya no les saca los permisos a los otros dos.
--
--  NO BORRA DATOS. Crea o reemplaza funciones, agrega dos índices y cambia
--  permisos. Lo que sí cambia de acá en adelante: cada ronda NUEVA aplica
--  sola la limpieza que antes era a mano —marca las rondas de más de 30
--  días y destruye las marcadas hace más de 90—, de a 20 por vez.
--
--  Es idempotente y va en una sola transacción (`begin` … `commit`; mudar
--  pgcrypto también es transaccional): si algo falla no queda nada a medias,
--  se corrige y se vuelve a pegar. Si `club.sql` o `padron.sql` no están
--  instalados, su parte se saltea: esto no los instala.
--
--  CÓMO SE COMPRUEBA: el `select` del final lista lo que puede llamar
--  `anonymous`. Tienen que ser las puertas de la app y nada más —seis de la
--  ronda; cinco del panel y tres del alta si están instalados— y ninguna de
--  `extensions`.
--
--  Adentro van, enteros y sin tocar, `esquema.sql`, `club.sql` y `padron.sql`
--  de la v28: si cambia uno de esos, esto se vuelve a armar.
-- ============================================================

begin;

-- ---------- 1. pgcrypto, fuera de public ----------
--  Lo mismo que hace `padron.sql`, pero acá corre aunque el alta no esté
--  instalada: si pgcrypto quedó en `public`, se muda igual.
create schema if not exists extensions;
revoke all on schema extensions from public, anonymous, authenticated;

do $ext$
declare v_esq text;
begin
  select extnamespace::regnamespace::text into v_esq
    from pg_extension where extname = 'pgcrypto';
  if v_esq is not null and v_esq <> 'extensions' then
    begin
      alter extension pgcrypto set schema extensions;
    exception when insufficient_privilege then
      drop extension pgcrypto;          -- no guarda datos; `padron.sql` la vuelve a crear
    end;
  end if;
end $ext$;

-- ============================================================
-- ---------- 2. esquema.sql (v28) ----------
-- ============================================================
-- ============================================================
--  TRISQUELIA · LA RONDA COMPARTIDA
-- ============================================================
--  Esto es lo que hace que la tarjeta se vea entre dos teléfonos.
--
--  LA IDEA, QUE ES LA DEL PAPEL
--  En un torneo cada jugador lleva la tarjeta de OTRO. Entonces por
--  cada jugador y cada hoyo puede haber DOS anotaciones: la que hizo
--  él y la que hizo su marcador. La app las compara en el hoyo y avisa
--  al momento, en vez de descubrirlo en la mesa dos horas después.
--
--  Y trae un regalo: como cada anotación tiene un dueño distinto
--  (`por`), dos teléfonos nunca escriben la misma fila. No hay
--  conflictos que resolver. La regla de papel resuelve sola el
--  problema más feo de sincronizar.
--
--  QUÉ NO VIVE ACÁ
--  Ningún DNI, ningún mail, ningún teléfono. Sólo nombre de pila,
--  handicap y golpes. El padrón del club es otra cosa y viene después,
--  con cuentas de verdad.
--
--  CÓMO SE INSTALA (Neon)
--  1. En el proyecto, habilitar la DATA API. Eso es lo que deja entrar a la
--     app por HTTP, y de paso crea los dos roles que usa: `anonymous` y
--     `authenticated`.
--  2. SQL Editor → pegar todo esto → Run.
--  Si se corre al revés no se rompe nada: el bloque de abajo crea los roles
--  si todavía no existen.
--
--  POR QUÉ `anonymous`
--  La app entra SIN cuentas: el código de la ronda se dicta en voz alta en
--  el tee y con eso alcanza. El rol que atiende esas llamadas es `anonymous`.
--
--  OJO, QUE ACÁ DECÍA CUALQUIER COSA: la Data API **pide un token SIEMPRE**,
--  también para lo anónimo. "Anónimo" no es entrar sin credencial: es un
--  token de una hora que cualquiera pide en `GET <auth>/token/anonymous`,
--  sin registrarse, y que adentro dice `"role":"anonymous"`. Sin el header
--  `Authorization` la Data API responde 401 y nada más. Por eso `NUBE`, en
--  la app, tiene DOS direcciones y no una. La documentación de Neon se
--  contradice sola; manda lo comprobado contra el servidor real.
--
--  Igual no hay ninguna clave secreta en el código: las dos direcciones son
--  públicas y el token lo puede pedir cualquiera. Lo que protege la ronda no
--  es el token, es la `llave` de cada teléfono más los permisos de abajo.
--  (Antes esto estaba escrito para Supabase, donde ese rol se llama `anon`.
--  Es el único cambio de fondo entre las dos plataformas.)
--
--  EL DIBUJO DE LAS TRES TABLAS está en `CLAUDE.md`, sección 6.
-- ============================================================

-- ---------- los dos roles de la Data API ----------
--  Los crea Neon al habilitar la Data API. Este bloque es el seguro para el
--  caso de correr el SQL primero: sin los roles, cada `grant` de abajo
--  cortaría con error y el esquema quedaría a medio instalar.
do $$
begin
  if not exists (select 1 from pg_roles where rolname = 'anonymous') then
    create role anonymous nologin;
  end if;
  if not exists (select 1 from pg_roles where rolname = 'authenticated') then
    create role authenticated nologin;
  end if;
end $$;

-- ---------- las tablas ----------

create table if not exists rondas (
  codigo      text primary key,                    -- 6 letras, lo que se dice en voz alta
  club        text not null,
  cancha      text,
  vuelta      int  not null default 18,
  torneo      boolean not null default false,
  fecha       date not null default current_date,
  creada      timestamptz not null default now(),
  cerrada     boolean not null default false,
  borrado_en  timestamptz                        -- borrado lógico: null = viva
);

create table if not exists jugadores (
  id          text primary key,                    -- lo arma el teléfono, no se repite
  ronda       text not null references rondas(codigo) on delete cascade,
  nombre      text not null,
  iniciales   text,
  index_hcp   numeric,
  hcp_cancha  int,
  salida      text,
  marca_a     text,                                -- a quién le anota este jugador
  visto       timestamptz not null default now(),
  borrado_en  timestamptz,
  llave       text                               -- el secreto de ESE teléfono
);

create table if not exists anotaciones (
  ronda       text not null references rondas(codigo) on delete cascade,
  de          text not null,                       -- de quién es el score
  por         text not null,                       -- quién lo anotó
  hoyo        int  not null check (hoyo between 1 and 18),
  golpes      int  check (golpes between 1 and 20),
  putts       int  check (putts between 0 and 15),
  bunker      int  check (bunker between 0 and 9),
  penal       int  check (penal between 0 and 9),
  salida_fw   text,                                -- dónde quedó el drive
  actualizado timestamptz not null default now(),
  borrado_en  timestamptz,
  primary key (ronda, de, por, hoyo)
);

-- ---------- borrado lógico ----------
--  Nada se borra de verdad cuando lo pide la app. Se le pone fecha en
--  `borrado_en` y deja de existir para todo el mundo, pero la fila sigue
--  ahí y se puede volver atrás. Una tarjeta de golf es la prueba de una
--  vuelta: si alguien toca el botón equivocado en el hoyo 14, se
--  restaura; con un `delete` no hay a dónde volver.
--
--  El `delete` de verdad existe igual, en `purgar_borradas()`: es la única
--  forma de que la base no crezca para siempre. Entre una cosa y la otra
--  hay meses de gracia. Desde la v28 lo corre sola `ronda_abrir`, de a
--  poco (ver "limpieza", más abajo); a mano se puede seguir corriendo.
--
--  Estas tres líneas son la migración: en una base que ya existe agregan
--  la columna sin tocar los datos. En una base nueva no hacen nada,
--  porque las columnas ya están arriba.
alter table rondas      add column if not exists borrado_en timestamptz;
alter table jugadores   add column if not exists borrado_en timestamptz;
alter table anotaciones add column if not exists borrado_en timestamptz;
alter table jugadores   add column if not exists llave      text;

-- ---------- la llave: quién es cada teléfono ----------
--  El código de la ronda son seis letras que se dictan en voz alta y se
--  mandan por WhatsApp. NO es un secreto: es una dirección. Alcanza para
--  entrar a la ronda y nada más.
--
--  Al entrar, cada teléfono recibe una llave propia que sólo él conoce, y
--  que tiene que presentar para escribir. Sin esto, cualquiera que
--  escuchara el código podía anotar en la tarjeta de otro, pisarle el
--  handicap o cerrarle la ronda: el `id` del jugador venía en
--  `ronda_estado`, así que hacerse pasar por él era copiar y pegar.
--
--  La llave NUNCA sale en `ronda_estado`: se devuelve una sola vez, al que
--  entra, y por eso esa función arma el JSON campo por campo en vez de
--  usar `row_to_json`, que la mandaría a todos los teléfonos del grupo.
create or replace function llave_nueva() returns text
language sql as $$
  select replace(gen_random_uuid()::text,'-','') || replace(gen_random_uuid()::text,'-','')
$$;
revoke execute on function llave_nueva() from public, anonymous, authenticated;

--  Tijeras para el texto que llega de afuera. Nada de esto necesita ser
--  largo, y sin tope alguien mete megabytes en un nombre.
create or replace function recortar(t text, n int) returns text
language sql immutable as $$ select nullif(left(btrim(coalesce(t,'')), n), '') $$;
revoke execute on function recortar(text,int) from public, anonymous, authenticated;

-- ---------- lo que entra de afuera, revisado ----------
--  Todo lo que llama `anonymous` pasa primero por acá. La app arma estos
--  valores sola, así que algo fuera de forma es un teléfono roto o alguien
--  probando: se corta con error (22023) y no se escribe nada.
--
--  Las formas son las que arma `index.html`: código de seis letras o
--  números, y el id del jugador es `dispositivo() + '-' + código`.

create or replace function ronda_codigo(p text) returns text
language plpgsql immutable as $$
begin
  if p is null or length(p) <> 6 or upper(p) !~ '^[A-Z0-9]{6}$' then
    raise exception 'el código de la ronda son seis letras o números' using errcode = '22023';
  end if;
  return upper(p);
end $$;
revoke execute on function ronda_codigo(text) from public, anonymous, authenticated;

--  `p_nulo`: en `marcar_a`, null quiere decir "no le marco a nadie".
create or replace function ronda_id(p text, p_nulo boolean default false) returns text
language plpgsql immutable as $$
begin
  if p is null and p_nulo then return null; end if;
  if p is null or length(p) > 47 or p !~ '^[A-Za-z0-9_]{1,40}-[A-Z0-9]{6}$' then
    raise exception 'jugador inválido' using errcode = '22023';
  end if;
  return p;
end $$;
revoke execute on function ronda_id(text,boolean) from public, anonymous, authenticated;

--  Null pasa: es "todavía no tengo llave", y lo decide cada función.
create or replace function ronda_llave(p text) returns text
language plpgsql immutable as $$
begin
  if p is not null and (length(p) <> 64 or p !~ '^[0-9a-f]{64}$') then
    raise exception 'llave inválida' using errcode = '22023';
  end if;
  return p;
end $$;
revoke execute on function ronda_llave(text) from public, anonymous, authenticated;

--  Null pasa (el dato es opcional); NaN no, porque no está entre nada.
create or replace function en_rango(v numeric, a numeric, b numeric, que text) returns void
language plpgsql immutable as $$
begin
  if v is not null and not (v between a and b) then
    raise exception '% fuera de rango (% a %)', que, a, b using errcode = '22023';
  end if;
end $$;
revoke execute on function en_rango(numeric,numeric,numeric,text) from public, anonymous, authenticated;

--  El handicap de cancha va hasta 80 y no hasta 54: con index 54 desde
--  negras (slope 128) da 62, y una cancha de slope 155 pasa de 75.
create or replace function jugador_revisar(p_jugador text, p_index numeric, p_hcp int, p_llave text)
returns void
language plpgsql immutable as $$
begin
  perform ronda_id(p_jugador);
  perform ronda_llave(p_llave);
  perform en_rango(p_index, -10, 54, 'index');
  perform en_rango(p_hcp, -20, 80, 'handicap de cancha');
end $$;
revoke execute on function jugador_revisar(text,numeric,int,text) from public, anonymous, authenticated;

--  Los índices van DESPUÉS de la migración y no antes: el de jugadores es
--  parcial (`where borrado_en is null`) y en una base que ya existe la
--  columna todavía no estaba cuando se creaba el índice. Se rompía sólo al
--  actualizar una base con datos, nunca en una instalación limpia — la peor
--  clase de bug.
create index if not exists jugadores_por_ronda   on jugadores (ronda) where borrado_en is null;
create index if not exists anotaciones_por_ronda on anotaciones (ronda, actualizado);
--  Los dos que usa `ronda_abrir`: contar las de la última hora y barrer las viejas.
create index if not exists rondas_por_creada     on rondas (creada);
create index if not exists rondas_borradas       on rondas (borrado_en) where borrado_en is not null;

-- ---------- quién puede tocar qué ----------
--  Las tablas quedan cerradas con llave. Nadie las lee ni las escribe
--  directamente: se entra sólo por las funciones de abajo, y todas piden el
--  código de la ronda, así que nadie puede listar las rondas de los demás.
--
--  Pero el código NO alcanza para escribir. El código es una dirección —se
--  dicta en voz alta en el tee—, y para anotar, marcar o cerrar hay que
--  presentar además la `llave` de ESE teléfono. Ver el bloque de la llave,
--  más arriba: sin eso, cualquiera que escuchara el código anotaba en la
--  tarjeta ajena.

alter table rondas      enable row level security;
alter table jugadores   enable row level security;
alter table anotaciones enable row level security;
-- sin políticas: entrando sin autenticarse no se llega a las tablas.
-- Neon lo dice con estas palabras: RLS activo y sin políticas = todo bloqueado.

revoke all on rondas, jugadores, anotaciones from anonymous, authenticated;

--  Pero para poder LLAMAR a una función hace falta poder ver el esquema. Esto
--  no abre ninguna tabla: sin `select` ni `insert`, `usage` sola no alcanza
--  para leer ni escribir nada. En Supabase venía puesto de fábrica; en Neon
--  hay que darlo a mano, y sin esto la app recibe un error de permisos.
grant usage on schema public to anonymous, authenticated;

-- ---------- abrir una ronda ----------
--  Tres frenos, desde la v28:
--  · el código tiene que ser nuevo de verdad: si es de una ronda borrada,
--    cerrada o de otro día, no se entra ni se reabre; el teléfono saca otro.
--    Resucitarla sería una puerta para recuperar datos adivinando seis letras;
--  · no más de 300 rondas nuevas por hora en toda la base. Un club son
--    decenas por día: 300 es alguien llenando la tabla;
--  · cada ronda nueva barre, de a poco, las viejas (ver "limpieza").
--  El tope es un `count` sin candado: dos llamadas simultáneas pueden pasarlo
--  por una o dos rondas. Es un freno contra el que llena la tabla, no una cuenta exacta.

create or replace function ronda_abrir(
  p_codigo text, p_club text, p_cancha text, p_vuelta int, p_torneo boolean,
  p_jugador text, p_nombre text, p_iniciales text,
  p_index numeric, p_hcp int, p_salida text, p_llave text default null
) returns json
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare v_cod text := ronda_codigo(p_codigo); v_r rondas%rowtype; v_llave text;
begin
  perform jugador_revisar(p_jugador, p_index, p_hcp, p_llave);
  if coalesce(p_vuelta, 18) not in (9, 18) then
    raise exception 'la vuelta es de 9 o de 18 hoyos' using errcode = '22023';
  end if;

  select * into v_r from rondas where codigo = v_cod;
  if found then
    if v_r.borrado_en is not null or v_r.cerrada or v_r.creada < now() - interval '1 day' then
      return json_build_object('error', 'ese código está ocupado');
    end if;
  else
    if (select count(*) from rondas where creada > now() - interval '1 hour') >= 300 then
      raise exception 'demasiadas rondas nuevas en la última hora: probá en un rato'
        using errcode = '54000';
    end if;
    perform limpiar_rondas_viejas(20);
    perform purgar_borradas(90, 20);
    insert into rondas (codigo, club, cancha, vuelta, torneo)
    values (v_cod, recortar(p_club,40), recortar(p_cancha,60),
            coalesce(p_vuelta,18), coalesce(p_torneo,false))
    on conflict (codigo) do nothing;
  end if;

  v_llave := entrar_jugador(v_cod, p_jugador, p_nombre, p_iniciales,
                            p_index, p_hcp, p_salida, p_llave);
  if v_llave is null then
    return json_build_object('error', 'ese jugador ya está en la ronda desde otro teléfono');
  end if;

  return (ronda_estado(v_cod, null)::jsonb
          || jsonb_build_object('llave', v_llave))::json;
end $$;

-- ---------- sumarse a una que ya existe ----------

create or replace function ronda_unirse(
  p_codigo text, p_jugador text, p_nombre text, p_iniciales text,
  p_index numeric, p_hcp int, p_salida text, p_llave text default null
) returns json
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare v_cod text := ronda_codigo(p_codigo); v_existe boolean; v_llave text;
begin
  perform jugador_revisar(p_jugador, p_index, p_hcp, p_llave);
  select true into v_existe from rondas
   where codigo = v_cod and not cerrada and borrado_en is null;
  if v_existe is not true then
    return json_build_object('error', 'no existe esa ronda');
  end if;

  v_llave := entrar_jugador(v_cod, p_jugador, p_nombre, p_iniciales,
                            p_index, p_hcp, p_salida, p_llave);
  if v_llave is null then
    return json_build_object('error', 'ese jugador ya está en la ronda desde otro teléfono');
  end if;

  return (ronda_estado(v_cod, null)::jsonb
          || jsonb_build_object('llave', v_llave))::json;
end $$;

-- ---------- alta o reingreso de un jugador ----------
--  Devuelve la llave del jugador, o null si el puesto ya es de otro teléfono
--  (o la ronda está llena, o ya no está).
--  `on conflict (id) do update` sin verificar nada era el agujero: el `id` de
--  cada jugador viaja en `ronda_estado`, así que cualquiera con el código
--  podía reescribirle el nombre, el handicap y la salida a otro. Ahora, si el
--  jugador ya tiene llave, hay que presentarla.
--
--  El `for update` sobre la ronda pone en fila a los que entran a la vez.
--  Sin él, dos teléfonos contaban 7 al mismo tiempo y la ronda quedaba en 9.
create or replace function entrar_jugador(
  p_codigo text, p_jugador text, p_nombre text, p_iniciales text,
  p_index numeric, p_hcp int, p_salida text, p_llave text
) returns text
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare v_cod text := ronda_codigo(p_codigo); v_viva boolean; v_llave text; v_cuantos int;
begin
  perform jugador_revisar(p_jugador, p_index, p_hcp, p_llave);

  select borrado_en is null into v_viva from rondas where codigo = v_cod for update;
  if v_viva is not true then
    return null;
  end if;

  select llave into v_llave from jugadores where id = p_jugador;

  if v_llave is not null and (p_llave is null or p_llave <> v_llave) then
    return null;                       -- el puesto es de otro teléfono
  end if;
  if v_llave is null then
    v_llave := llave_nueva();
    -- Tope de jugadores por ronda: un grupo de golf son cuatro. Sin tope,
    -- cualquiera con el código infla la ronda hasta hacerla inusable.
    select count(*) into v_cuantos from jugadores
     where ronda = v_cod and borrado_en is null;
    if v_cuantos >= 8 then
      return null;
    end if;
  end if;

  insert into jugadores (id, ronda, nombre, iniciales, index_hcp, hcp_cancha, salida, llave)
  values (p_jugador, v_cod, coalesce(recortar(p_nombre,40),'—'), recortar(p_iniciales,4),
          p_index, p_hcp, recortar(p_salida,12), v_llave)
  on conflict (id) do update
    set nombre = excluded.nombre, iniciales = excluded.iniciales,
        index_hcp = excluded.index_hcp, hcp_cancha = excluded.hcp_cancha,
        salida = excluded.salida, visto = now(), borrado_en = null;

  return v_llave;
end $$;
revoke execute on function entrar_jugador(text,text,text,text,numeric,int,text,text)
  from public, anonymous, authenticated;

-- ---------- cómo viene la ronda ----------
--  Con p_desde sólo devuelve lo que cambió: en la cancha la señal es
--  mala y no tiene sentido bajar la vuelta entera cada seis segundos.

create or replace function ronda_estado(p_codigo text, p_desde timestamptz)
returns json
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare v_cod text := ronda_codigo(p_codigo); v json; v_borrada boolean;
begin
  select (borrado_en is not null) into v_borrada
    from rondas where codigo = v_cod;

  select json_build_object(
    'ronda', (select row_to_json(r) from rondas r
               where r.codigo = v_cod and r.borrado_en is null),
    -- Que el teléfono pueda DECIRLO. Sin esto, una ronda borrada llega como
    -- una ronda vacía y el jugador ve la tarjeta en blanco sin entender nada,
    -- que es justo lo que este proyecto no hace.
    'borrada', coalesce(v_borrada, false),
    -- Campo por campo y NO `row_to_json`: la fila tiene `llave`, y
    -- `row_to_json` se la mandaría a todos los teléfonos de la ronda, que es
    -- exactamente lo contrario de para qué existe.
    'jugadores', coalesce((select json_agg(json_build_object(
         'id', j.id, 'ronda', j.ronda, 'nombre', j.nombre, 'iniciales', j.iniciales,
         'index_hcp', j.index_hcp, 'hcp_cancha', j.hcp_cancha, 'salida', j.salida,
         'marca_a', j.marca_a, 'visto', j.visto))
       from jugadores j
      where j.ronda = v_cod and j.borrado_en is null), '[]'::json),
    -- En la carga entera van sólo las vivas. En "lo que cambió desde X" van
    -- también las borradas, porque el borrado ES un cambio: si no viajara,
    -- el otro teléfono seguiría mostrando para siempre una anotación que ya
    -- no está. Por eso borrar toca `actualizado`.
    'anotaciones', coalesce((select json_agg(row_to_json(a))
       from anotaciones a
      where a.ronda = v_cod
        and (case when p_desde is null then a.borrado_en is null
                  else a.actualizado > p_desde end)), '[]'::json),
    'ahora', now()
  ) into v;
  return v;
end $$;

-- ---------- anotar un hoyo ----------
--  `p_por` es quien anota y `p_de` de quién es el score. Cuando son
--  distintos, es un marcador llevando la tarjeta de otro.
--  Los rangos son los mismos que los `check` de la tabla; se revisan antes
--  para cortar con un mensaje que se entienda.

create or replace function anotar(
  p_codigo text, p_llave text, p_por text, p_de text, p_hoyo int,
  p_golpes int, p_putts int, p_bunker int, p_penal int, p_salida_fw text
) returns json
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare v_cod text := ronda_codigo(p_codigo);
begin
  perform ronda_llave(p_llave);
  perform ronda_id(p_por);
  perform ronda_id(p_de);
  perform en_rango(coalesce(p_hoyo, 0), 1, 18, 'hoyo');
  perform en_rango(p_golpes, 1, 20, 'golpes');
  perform en_rango(p_putts,  0, 15, 'putts');
  perform en_rango(p_bunker, 0, 9,  'bunker');
  perform en_rango(p_penal,  0, 9,  'penales');

  if not exists (select 1 from rondas
                  where codigo = v_cod and borrado_en is null and not cerrada) then
    return json_build_object('error', 'esa ronda ya no está abierta');
  end if;
  -- La llave, no el código: el código lo tiene cualquiera que lo haya escuchado.
  if not exists (select 1 from jugadores
                  where id = p_por and ronda = v_cod
                    and borrado_en is null and llave is not null and llave = p_llave) then
    return json_build_object('error', 'no sos vos');
  end if;
  -- Y `de` tiene que ser alguien de la ronda: si no, se pueden inventar
  -- jugadores que no existen y llenar la tabla de filas fantasma.
  if not exists (select 1 from jugadores
                  where id = p_de and ronda = v_cod and borrado_en is null) then
    return json_build_object('error', 'ese jugador no está en la ronda');
  end if;

  insert into anotaciones (ronda, de, por, hoyo, golpes, putts, bunker, penal, salida_fw)
  values (v_cod, p_de, p_por, p_hoyo, p_golpes, p_putts, p_bunker, p_penal,
          recortar(p_salida_fw,12))
  on conflict (ronda, de, por, hoyo) do update
    set golpes = excluded.golpes, putts = excluded.putts,
        bunker = excluded.bunker, penal = excluded.penal,
        salida_fw = excluded.salida_fw, actualizado = now(), borrado_en = null;

  update jugadores set visto = now() where id = p_por;
  return json_build_object('ok', true);
end $$;

-- ---------- a quién le marco ----------

create or replace function marcar_a(p_codigo text, p_llave text, p_jugador text, p_a text)
returns json
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare v_cod text := ronda_codigo(p_codigo);
begin
  perform ronda_llave(p_llave);
  perform ronda_id(p_jugador);
  perform ronda_id(p_a, true);
  if p_a is not null and not exists (select 1 from jugadores
        where id = p_a and ronda = v_cod and borrado_en is null) then
    return json_build_object('error', 'ese jugador no está en la ronda');
  end if;
  update jugadores set marca_a = p_a, visto = now()
   where id = p_jugador and ronda = v_cod and borrado_en is null
     and llave is not null and llave = p_llave;
  if not found then return json_build_object('error', 'no sos vos'); end if;
  return json_build_object('ok', true);
end $$;

-- ---------- cerrar ----------

--  Cerrar era gratis para cualquiera con el código, y no hay forma de
--  reabrir desde la app: un tercero dejaba al grupo afuera de su propia
--  ronda con una sola llamada. Ahora hay que ser del grupo.
create or replace function ronda_cerrar(p_codigo text, p_llave text)
returns json
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare v_cod text := ronda_codigo(p_codigo);
begin
  perform ronda_llave(p_llave);
  if not exists (select 1 from jugadores
                  where ronda = v_cod and borrado_en is null
                    and llave is not null and llave = p_llave) then
    return json_build_object('error', 'no sos de esta ronda');
  end if;
  update rondas set cerrada = true
   where codigo = v_cod and borrado_en is null;
  return json_build_object('ok', found);
end $$;

-- ---------- permisos ----------
--  Sólo seis puertas, y todas piden el código. Se dan al final del archivo,
--  en `cerrar_puertas()`, que es la única lista de lo que llama la app.

--  Las firmas viejas, si quedaron de una versión anterior, se van: seguirían
--  concedidas a `anonymous` y serían la misma puerta sin llave que estamos cerrando.
drop function if exists ronda_abrir(text,text,text,int,boolean,text,text,text,numeric,int,text);
drop function if exists ronda_unirse(text,text,text,text,numeric,int,text);
drop function if exists anotar(text,text,text,int,int,int,int,int,text);
drop function if exists marcar_a(text,text,text);
drop function if exists ronda_cerrar(text);

-- ---------- borrar, restaurar, purgar ----------
--  Las tres son de administración: NO se le dan a `anonymous`. Hoy no hay
--  cuentas, así que cualquiera que abra la app es `anonymous`; darle una
--  función que borra rondas sería regalarle el botón. Se corren desde el
--  SQL Editor, que es donde tiene sentido. Cuando existan las cuentas de
--  verdad, `borrar_ronda` puede abrirse a quien creó la ronda.

--  Borrar una ronda: la ronda, sus jugadores y sus anotaciones quedan con
--  fecha de borrado. `actualizado = now()` en las anotaciones es a
--  propósito: así el borrado viaja como un cambio más y los teléfonos que
--  están en la ronda lo ven en el próximo latido.
create or replace function borrar_ronda(p_codigo text)
returns json
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare n_anot int; n_jug int;
begin
  update anotaciones set borrado_en = now(), actualizado = now()
   where ronda = upper(p_codigo) and borrado_en is null;
  get diagnostics n_anot = row_count;

  update jugadores set borrado_en = now()
   where ronda = upper(p_codigo) and borrado_en is null;
  get diagnostics n_jug = row_count;

  update rondas set borrado_en = now()
   where codigo = upper(p_codigo) and borrado_en is null;

  return json_build_object('ok', found, 'jugadores', n_jug, 'anotaciones', n_anot);
end $$;

--  Volver atrás. Esto es todo el punto del borrado lógico.
create or replace function restaurar_ronda(p_codigo text)
returns json
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare n_anot int; n_jug int;
begin
  update rondas set borrado_en = null
   where codigo = upper(p_codigo) and borrado_en is not null;
  if not found then
    return json_build_object('error', 'esa ronda no está borrada');
  end if;

  update anotaciones set borrado_en = null, actualizado = now()
   where ronda = upper(p_codigo) and borrado_en is not null;
  get diagnostics n_anot = row_count;

  update jugadores set borrado_en = null
   where ronda = upper(p_codigo) and borrado_en is not null;
  get diagnostics n_jug = row_count;

  return json_build_object('ok', true, 'jugadores', n_jug, 'anotaciones', n_anot);
end $$;

-- ---------- limpieza ----------
--  Una ronda vieja no le sirve a nadie, pero tampoco hace falta destruirla.
--  A los 30 días se marca como borrada y desaparece de la app; la fila
--  sigue estando por si alguien reclama su tarjeta.
--
--  Desde la v28 no hace falta pg_cron: cada `ronda_abrir` que crea una ronda
--  nueva corre esto y `purgar_borradas` con tope de 20 rondas, así la base se
--  limpia sola y ninguna llamada de la app carga con un barrido entero. Sin
--  tope (`p_tope` null) es el barrido completo, para correr a mano.
--  `skip locked`: si dos teléfonos barren a la vez, no se esperan entre ellos.

--  La firma vieja, sin tope, se va para que no queden dos con el mismo nombre.
drop function if exists limpiar_rondas_viejas();

create or replace function limpiar_rondas_viejas(p_tope int default null)
returns int
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare v text[];
begin
  select array_agg(codigo) into v from (
    select codigo from rondas
     where creada < now() - interval '30 days' and borrado_en is null
     order by creada
     limit p_tope
       for update skip locked) s;
  if v is null then return 0; end if;

  update anotaciones set borrado_en = now(), actualizado = now()
   where ronda = any(v) and borrado_en is null;
  update jugadores set borrado_en = now()
   where ronda = any(v) and borrado_en is null;
  update rondas set borrado_en = now()
   where codigo = any(v);
  return cardinality(v);
end $$;

--  El único `delete` que queda. Sin esto el borrado lógico crece para
--  siempre. Por omisión sólo toca lo que se borró hace más de 90 días:
--  entre que una ronda se marca (30 días) y que se destruye pasan cuatro
--  meses. El `on delete cascade` se lleva jugadores y anotaciones.
drop function if exists purgar_borradas(int);

create or replace function purgar_borradas(p_dias int default 90, p_tope int default null)
returns int
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare n int;
begin
  delete from rondas
   where codigo in (
     select codigo from rondas
      where borrado_en is not null
        and borrado_en < now() - (greatest(p_dias, 1) || ' days')::interval
      order by borrado_en
      limit p_tope
        for update skip locked);
  get diagnostics n = row_count;
  return n;
end $$;

--  Postgres le da `execute` a `public` en CADA función nueva, así que estas
--  quedarían abiertas: cualquiera con la clave pública podría llamar a una
--  función `security definer` que BORRA. Ya pasó una vez con
--  `limpiar_rondas_viejas()`. Se lo sacamos siempre, acá y en el cierre.
revoke execute on function borrar_ronda(text)            from public, anonymous, authenticated;
revoke execute on function restaurar_ronda(text)         from public, anonymous, authenticated;
revoke execute on function limpiar_rondas_viejas(int)    from public, anonymous, authenticated;
revoke execute on function purgar_borradas(int,int)      from public, anonymous, authenticated;

-- ---------- cierre: que nada quede abierto por omisión ----------
--  Se le quita `execute` a TODAS las funciones del esquema y se vuelven a dar
--  sólo las puertas de la app. Si mañana alguien agrega una función y se
--  olvida del `revoke`, esto la cierra igual.
--
--  La lista es UNA para los tres archivos y vive acá: `club.sql` y
--  `padron.sql` terminan llamando a esta misma función. Antes cada archivo
--  tenía su cierre, y volver a correr `esquema.sql` les sacaba los permisos
--  a los otros dos. Una puerta que todavía no existe (porque ese archivo no
--  se instaló) se saltea.
--
--  Y el esquema `extensions`, donde vive pgcrypto: sin `usage` para nadie de
--  afuera. Sólo lo usan las funciones del alta, desde adentro.
create or replace function cerrar_puertas() returns void
language plpgsql set search_path = pg_catalog, public, pg_temp as $$
declare f text; r record;
begin
  revoke execute on all functions in schema public from public, anonymous, authenticated;

  if to_regnamespace('extensions') is not null then
    revoke all on schema extensions from public, anonymous, authenticated;
    -- Sólo las que son nuestras: en Neon las de pgcrypto pueden ser del
    -- administrador, y ahí el `revoke` no hace nada. Las cierra el esquema.
    for r in select p.oid::regprocedure as fn from pg_proc p
              where p.pronamespace = 'extensions'::regnamespace
                and pg_has_role(p.proowner, 'MEMBER') loop
      execute format('revoke execute on function %s from public, anonymous, authenticated', r.fn);
    end loop;
  end if;

  foreach f in array array[
    -- esquema.sql · la ronda
    'ronda_abrir(text,text,text,int,boolean,text,text,text,numeric,int,text,text)',
    'ronda_unirse(text,text,text,text,numeric,int,text,text)',
    'ronda_estado(text,timestamptz)',
    'anotar(text,text,text,text,int,int,int,int,int,text)',
    'marcar_a(text,text,text,text)',
    'ronda_cerrar(text,text)',
    -- club.sql · el panel
    'comision_entrar(text)',
    'club_estado(text,timestamptz,boolean)',
    'cancha_poner(text,boolean,text)',
    'aviso_poner(text,text,text,text,boolean,int)',
    'aviso_bajar(text,bigint)',
    -- padron.sql · el alta (`codigo_pedir` NO: ésa es de la Function)
    'codigo_verificar(text,text)',
    'cuenta_crear(text,text,text)',
    'entrar(text,text)'
  ] loop
    if to_regprocedure('public.' || f) is not null then
      execute format('grant execute on function public.%s to anonymous', f);
    end if;
  end loop;
end $$;

select cerrar_puertas();

-- ============================================================
-- ---------- 3. club.sql (v28), sólo si está instalado ----------
-- ============================================================
do $club$
begin
  if to_regclass('public.comision') is null then
    raise notice 'club.sql no está instalado: se saltea';
    return;
  end if;
  execute $sql$
-- ============================================================
--  TRISQUELIA · EL CLUB LE HABLA A LOS SOCIOS
-- ============================================================
--  Se pega DESPUÉS de `esquema.sql`, en el mismo SQL Editor.
--  Usa `recortar()` y `cerrar_puertas()`, que viven allá.
--
--  QUÉ RESUELVE
--  Dos preguntas que un socio se hace todos los sábados:
--  "¿está abierta la cancha?" y "¿hay algo que avisar?".
--
--  Hasta ahora las dos vivían en el teléfono de cada uno. El estado
--  de la cancha lo guardaba cada aparato por su cuenta, así que un
--  sábado de lluvia cada socio veía una respuesta distinta y ninguna
--  era la del club. Y los avisos directamente no existían: el botón
--  mostraba un cartelito y no mandaba nada a ningún lado.
--
--  LA DECISIÓN DE FONDO: EL SERVIDOR NO LE CREE A UN NOMBRE
--  En la app, la puerta del panel la abre comparar el nombre que la
--  persona escribió contra una lista escrita en el código. Eso
--  alcanza para que no se le abra a cualquiera que baja la app, pero
--  no puede sostener una escritura: cualquiera escribe un nombre.
--  Acá cada acceso tiene una **llave** propia —el mismo invento que
--  protege la tarjeta de cada jugador en `esquema.sql`— y sin ella no
--  se publica nada.
--
--  Y LA LLAVE ES DEL PUESTO, NO DE LA PERSONA
--  Ésta es la idea de Mauro y mejora el diseño original. La comisión
--  cambia: Félix no va a ser el profesional para siempre. Si la llave
--  fuera de Félix, el día que deje el puesto habría que rehacer todo.
--  Entonces la fila es el PUESTO —"Profesional de la cancha"— y a él
--  están atados la llave y los permisos. `persona` es sólo quién lo
--  ocupa hoy, y se cambia con un renglón: `comision_persona()`.
--
--  Pero el aviso se firma con la PERSONA, no con el puesto. En un club
--  donde todos se conocen, "lo dijo Chelo" pesa más que "lo dijo la
--  Comisión Directiva". Si el puesto está vacante, ahí sí firma el
--  puesto. Eso es todo lo que hace la línea de `coalesce` que aparece
--  en `cancha_poner` y en `aviso_poner`.
--
--  Y DE PASO, EL CÓDIGO PÚBLICO QUEDA SIN NOMBRES REALES
--  El repositorio es público. Hasta ahora los cuatro nombres de la
--  comisión vivían en `index.html` porque la app los necesitaba para
--  decidir quién entraba. Con la llave ya no los necesita: los nombres
--  viven sólo acá, en la base, que es privada.
--
--  Y LOS PERMISOS LOS DICE EL SERVIDOR
--  La app tiene su tabla de roles para dibujar nombres y descripciones,
--  pero **quién puede qué lo decide `roles_srv()`, acá abajo**. Si la
--  lista viviera en los dos lados, algún día dejarían de coincidir y
--  el que manda sería el equivocado. `comision_entrar()` le devuelve
--  al teléfono la lista de permisos ya resuelta, y la app la usa.
--
--  CÓMO SE REPARTEN LAS LLAVES
--  `comision_alta()` se corre a mano desde el SQL Editor y devuelve la
--  llave UNA vez. Esa cadena se le pasa a la persona que ocupa el
--  puesto y la pega una sola vez en su panel. Es el mismo trato que el
--  código de la ronda: se dicta entre personas que se conocen. Cuando
--  alguien deja el puesto, lo prolijo es rotar: `comision_baja()` del
--  puesto y `comision_alta()` de nuevo, que da una llave nueva.
-- ============================================================

-- ---------- los dos roles de la Data API ----------
do $$
begin
  if not exists (select 1 from pg_roles where rolname = 'anonymous') then
    create role anonymous nologin;
  end if;
  if not exists (select 1 from pg_roles where rolname = 'authenticated') then
    create role authenticated nologin;
  end if;
end $$;

-- ============================================================
--  LAS TABLAS
-- ============================================================

-- ---------- quién tiene acceso al panel ----------
--  Una fila por PUESTO, no por persona. La llave es la clave primaria
--  a propósito: es lo único que se presenta, y así no hay forma de
--  pedir una fila sin tenerla.
create table if not exists comision (
  llave       text primary key,
  club        text not null,
  puesto      text not null default 'Sin puesto',   -- lo durable
  persona     text,                                 -- quién lo ocupa hoy
  rol         text not null,                        -- ver roles_srv()
  creada      timestamptz not null default now(),
  visto       timestamptz,
  borrado_en  timestamptz                           -- borrado lógico
);

-- ---------- el estado de la cancha ----------
--  Una sola fila por club: es un estado, no un historial. Quién lo
--  cambió y cuándo quedan registrados, porque un socio que ve "cerrada"
--  un sábado a la mañana tiene derecho a saber quién lo dijo.
create table if not exists cancha (
  club        text primary key,
  abierta     boolean not null default true,
  nota        text,
  por         text,
  desde       timestamptz,
  actualizado timestamptz not null default now()
);

-- ---------- los avisos ----------
--  `socios` separa lo interno de lo público: la cuota y el padrón no se
--  le muestran a cualquiera que abra el link, los resultados sí.
--
--  ⚠️ PERO NO ES UN SECRETO, Y HAY QUE DECIRLO. Quien decide si "es
--  socio" es el teléfono, en el argumento `p_socio` de `club_estado`, y
--  un teléfono miente: cualquiera pide el token anónimo —que se da sin
--  registro— y llama a la función con `p_socio => true`. Lo probó un
--  ataque dirigido el 23/10/2026.
--
--  Hoy no se puede hacer mejor: la Data API atiende a cualquiera y
--  todavía no hay cuentas que distingan a un socio de un desconocido.
--  Cuando `padron.sql` esté conectado, un socio va a tener su `llave` y
--  `club_estado` va a poder pedirla para los avisos internos.
--
--  Mientras tanto la regla es: **este marcador decide qué se MUESTRA, no
--  qué se puede averiguar.** La app lo dice con esas palabras al
--  publicar, para que nadie ponga ahí algo que no quiere que se lea.
create table if not exists avisos (
  id          bigserial primary key,
  club        text not null,
  ic          text,
  titulo      text not null,
  detalle     text,
  socios      boolean not null default false,
  por         text,
  creado      timestamptz not null default now(),
  vence       timestamptz,                          -- null = hasta que lo bajen
  borrado_en  timestamptz,
  actualizado timestamptz not null default now()    -- para "qué cambió desde X"
);

-- ---------- la migración ----------
--  Una base que ya tenía la versión anterior guardaba el nombre de la
--  PERSONA en una columna `nombre`. Acá se renombra, se agrega el
--  puesto, y las llaves que ya se repartieron siguen valiendo: no hay
--  que volver a darlas de alta ni avisarle a nadie.
do $$
begin
  if exists (select 1 from information_schema.columns
              where table_name = 'comision' and column_name = 'nombre')
     and not exists (select 1 from information_schema.columns
              where table_name = 'comision' and column_name = 'persona') then
    alter table comision rename column nombre to persona;
  end if;
end $$;

alter table comision add column if not exists persona    text;
alter table comision add column if not exists puesto     text not null default 'Sin puesto';
alter table comision alter column persona drop not null;
alter table avisos   add column if not exists actualizado timestamptz not null default now();

--  Puestos por omisión, deducidos del rol, para que una base que viene
--  de la versión anterior quede usable sin tocar nada. Son nombres de
--  club genéricos, no de Trisquelia: se renombran con `comision_puesto()`.
update comision set puesto = case rol
    when 'admin'   then 'Administración'
    when 'salidas' then 'Profesional de la cancha'
    when 'avisos'  then 'Comisión Directiva'
    when 'torneos' then 'Subcomisión de Torneos'
    else 'Sin puesto' end
 where puesto = 'Sin puesto' or puesto is null;

-- ---------- los índices ----------
create index if not exists avisos_por_club on avisos (club, actualizado);
create index if not exists comision_viva   on comision (club) where borrado_en is null;
--  Un puesto, una llave viva. Si se rota, la vieja queda con fecha de
--  baja y deja de contar para este índice.
create unique index if not exists comision_un_puesto
  on comision (club, puesto) where borrado_en is null;

-- ============================================================
--  QUIÉN PUEDE QUÉ · la única lista que manda
-- ============================================================
--  Espejo de `ROLES` en `index.html`, pero **ésta es la que decide**.
--  La app la usa para dibujar los nombres lindos de cada permiso; para
--  dejar pasar o no, manda ésta. Si agregás un rol, va acá primero.
--
--  OJO, UN HUECO CONOCIDO: el permiso `result` ("publicar resultados")
--  está en la lista pero todavía no lo mira ninguna función. Hoy sólo
--  `avisos`, `cancha` y los que use el resto del panel hacen algo. Está
--  a propósito: los resultados son parte del torneo y eso no se
--  construyó. El día que se haga, `aviso_poner` va a necesitar saber si
--  el aviso es un resultado para pedir `result` en vez de `avisos` —
--  mientras tanto, el profesional de la cancha NO publica avisos, y eso
--  es lo correcto, no un olvido. Lo comprueba `clubtest`.
create or replace function roles_srv() returns jsonb
language sql immutable as $$
  select '{
    "admin":   ["salidas","result","torneos","avisos","cancha","padron","cuotas","admin"],
    "salidas": ["salidas","result"],
    "avisos":  ["avisos","cancha","padron","cuotas"],
    "torneos": ["torneos"],
    "todo":    ["salidas","result","torneos","avisos","cancha","padron","cuotas"],
    "sin":     []
  }'::jsonb
$$;
revoke execute on function roles_srv() from public, anonymous, authenticated;

-- ---------- con qué se firma ----------
--  El nombre de pila de quien ocupa el puesto. Si está vacante, el
--  puesto. Nunca nada vacío: un aviso sin firma no sirve.
create or replace function firma_de(p_persona text, p_puesto text) returns text
language sql immutable as $$
  select coalesce(nullif(split_part(coalesce(p_persona,''),' ',1),''), p_puesto)
$$;
revoke execute on function firma_de(text,text) from public, anonymous, authenticated;

-- ---------- la puerta ----------
--  Devuelve la fila si la llave vale Y el puesto tiene ese permiso.
--  Null en cualquier otro caso: llave inventada, puesto dado de baja,
--  o rol que no incluye lo que se quiere hacer. Una sola función para
--  que no haya dos criterios distintos dando vueltas.
create or replace function comision_quien(p_llave text, p_permiso text)
returns comision
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare v comision%rowtype;
begin
  select * into v from comision
   where llave = p_llave and borrado_en is null and length(coalesce(p_llave,'')) >= 32;
  if v.llave is null then return null; end if;
  if not (roles_srv() -> v.rol ? p_permiso) then return null; end if;
  return v;
end $$;
revoke execute on function comision_quien(text,text) from public, anonymous, authenticated;

-- ============================================================
--  LO QUE LLAMA EL TELÉFONO
-- ============================================================

-- ---------- entrar al panel ----------
--  El teléfono pega su llave una vez y guarda lo que vuelve. No
--  devuelve la llave (ya la tiene) ni nada de los otros puestos.
create or replace function comision_entrar(p_llave text)
returns json
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare v comision%rowtype;
begin
  select * into v from comision
   where llave = p_llave and borrado_en is null and length(coalesce(p_llave,'')) >= 32;
  if v.llave is null then
    return json_build_object('error', 'esa llave no sirve');
  end if;
  update comision set visto = now() where llave = p_llave;
  return json_build_object('ok', true, 'puesto', v.puesto, 'persona', v.persona,
    'club', v.club, 'rol', v.rol, 'permisos', roles_srv() -> v.rol);
end $$;

-- ---------- lo que ve un socio ----------
--  Sin llave: lo llama cualquiera, es lo que el club le dice al mundo.
--  `p_desde` deja pedir sólo lo que cambió, igual que `ronda_estado`.
--  `p_socio` lo manda la app: en false no salen los avisos internos.
--
--  Los avisos borrados VIAJAN, con su `borrado_en`, para que el
--  teléfono los pueda sacar. Si simplemente dejaran de mandarse, un
--  aviso dado de baja quedaría en pantalla para siempre — es la misma
--  lección que está escrita en `esquema.sql`.
create or replace function club_estado(p_club text, p_desde timestamptz, p_socio boolean)
returns json
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare v_c cancha%rowtype; v_a json;
begin
  select * into v_c from cancha where club = p_club;

  select coalesce(json_agg(json_build_object(
           'id', a.id, 'ic', a.ic, 'titulo', a.titulo, 'detalle', a.detalle,
           'socios', a.socios, 'por', a.por, 'creado', a.creado,
           'borrado_en', a.borrado_en) order by a.creado desc), '[]'::json)
    into v_a
    from avisos a
   where a.club = p_club
     and (p_desde is null or a.actualizado > p_desde)
     and (p_desde is not null or a.borrado_en is null)   -- la primera carga va limpia
     and (a.vence is null or a.vence > now() or a.borrado_en is not null)
     and (coalesce(p_socio,false) or not a.socios);

  return json_build_object(
    'cancha', case when v_c.club is null then null else json_build_object(
        'abierta', v_c.abierta, 'nota', v_c.nota,
        'por', v_c.por, 'desde', v_c.desde) end,
    'avisos', v_a,
    'ahora', now());
end $$;

-- ---------- publicar el estado de la cancha ----------
create or replace function cancha_poner(p_llave text, p_abierta boolean, p_nota text)
returns json
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare v comision%rowtype;
begin
  v := comision_quien(p_llave, 'cancha');
  if v.llave is null then return json_build_object('error','no tenés permiso para esto'); end if;

  insert into cancha (club, abierta, nota, por, desde, actualizado)
  values (v.club, coalesce(p_abierta,true), recortar(p_nota,280),
          firma_de(v.persona, v.puesto), now(), now())
  on conflict (club) do update
    set abierta = excluded.abierta, nota = excluded.nota,
        por = excluded.por, desde = excluded.desde, actualizado = now();

  update comision set visto = now() where llave = p_llave;
  return json_build_object('ok', true);
end $$;

-- ---------- poner un aviso ----------
create or replace function aviso_poner(p_llave text, p_ic text, p_titulo text,
                                       p_detalle text, p_socios boolean, p_dias int)
returns json
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare v comision%rowtype; v_id bigint; v_t text;
begin
  v := comision_quien(p_llave, 'avisos');
  if v.llave is null then return json_build_object('error','no tenés permiso para esto'); end if;

  v_t := recortar(p_titulo, 90);
  if v_t is null then return json_build_object('error','el aviso necesita un título'); end if;

  --  Un club chico no manda veinte avisos por día. Si aparecen, algo
  --  anda mal: un botón que se toca solo, o alguien probando.
  --
  --  Es un `count` y después un `insert`, sin bloqueo, así que veinte
  --  llamadas simultáneas pueden pasar todas antes de contarse entre
  --  ellas y meter alguno de más. Queda así a propósito: hace falta una
  --  llave válida para llegar hasta acá, y el peor caso es ruido en la
  --  pantalla de novedades, no un daño. Tomar un lock para esto sería
  --  pagar complejidad por nada.
  if (select count(*) from avisos
       where club = v.club and creado > now() - interval '1 hour') >= 20 then
    return json_build_object('error','demasiados avisos en una hora');
  end if;

  insert into avisos (club, ic, titulo, detalle, socios, por, vence)
  values (v.club, recortar(p_ic,8), v_t, recortar(p_detalle,400),
          coalesce(p_socios,false), firma_de(v.persona, v.puesto),
          case when coalesce(p_dias,0) > 0 then now() + (p_dias || ' days')::interval end)
  returning id into v_id;

  update comision set visto = now() where llave = p_llave;
  return json_build_object('ok', true, 'id', v_id);
end $$;

-- ---------- bajar un aviso ----------
--  Borrado lógico, como todo acá: una cosa que el club dijo y después
--  se arrepintió sigue siendo algo que el club dijo.
create or replace function aviso_bajar(p_llave text, p_id bigint)
returns json
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare v comision%rowtype;
begin
  v := comision_quien(p_llave, 'avisos');
  if v.llave is null then return json_build_object('error','no tenés permiso para esto'); end if;

  update avisos set borrado_en = now(), actualizado = now()
   where id = p_id and club = v.club and borrado_en is null;
  if not found then return json_build_object('error','ese aviso no está'); end if;
  return json_build_object('ok', true);
end $$;

-- ============================================================
--  LO QUE CORRE EL CLUB A MANO · nadie de afuera
-- ============================================================

--  La versión anterior daba de alta personas y recibía tres argumentos.
--  Se saca para que no queden dos funciones con el mismo nombre.
drop function if exists comision_alta(text,text,text);

-- ---------- crear un puesto ----------
--  Devuelve la llave UNA vez. Anotala antes de cerrar la ventana:
--  después sólo se puede leer de la tabla, desde el SQL Editor.
create or replace function comision_alta(p_club text, p_puesto text, p_rol text,
                                         p_persona text default null)
returns json
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare v_ll text; v_p text := recortar(p_puesto,60);
begin
  if not (roles_srv() ? p_rol) then
    return json_build_object('error','ese rol no existe');
  end if;
  if v_p is null then
    return json_build_object('error','el puesto necesita un nombre');
  end if;
  if exists (select 1 from comision
              where club = p_club and puesto = v_p and borrado_en is null) then
    return json_build_object('error','ese puesto ya tiene una llave viva: dalo de baja primero');
  end if;
  v_ll := replace(gen_random_uuid()::text,'-','') || replace(gen_random_uuid()::text,'-','');
  insert into comision (llave, club, puesto, persona, rol)
  values (v_ll, p_club, v_p, recortar(p_persona,60), p_rol);
  return json_build_object('ok', true, 'llave', v_ll,
    'puesto', v_p, 'persona', p_persona, 'rol', p_rol);
end $$;
revoke execute on function comision_alta(text,text,text,text)
  from public, anonymous, authenticated;

-- ---------- cambiar quién ocupa un puesto ----------
--  El renglón que hace que todo esto valga la pena. Félix deja de ser
--  el profesional y entra otro: se corre esto y listo. La llave, los
--  permisos y los avisos que ya publicó no se tocan. Si además querés
--  que la llave cambie —lo prolijo cuando alguien se va del club—
--  usá `comision_baja()` y `comision_alta()`.
create or replace function comision_persona(p_club text, p_puesto text, p_persona text)
returns json
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
begin
  update comision set persona = recortar(p_persona,60)
   where club = p_club and puesto = p_puesto and borrado_en is null;
  if not found then return json_build_object('error','no hay un puesto así'); end if;
  return json_build_object('ok', true, 'puesto', p_puesto, 'persona', p_persona);
end $$;
revoke execute on function comision_persona(text,text,text)
  from public, anonymous, authenticated;

-- ---------- renombrar un puesto ----------
create or replace function comision_puesto(p_club text, p_viejo text, p_nuevo text)
returns json
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
begin
  update comision set puesto = recortar(p_nuevo,60)
   where club = p_club and puesto = p_viejo and borrado_en is null;
  if not found then return json_build_object('error','no hay un puesto así'); end if;
  return json_build_object('ok', true);
end $$;
revoke execute on function comision_puesto(text,text,text)
  from public, anonymous, authenticated;

-- ---------- anular la llave de un puesto ----------
--  Antes el segundo argumento se llamaba `p_nombre` y era el de la
--  persona. Postgres no deja renombrar un parámetro con `create or
--  replace`, así que hay que sacarla primero: sin esto, el archivo
--  corta acá al correrse sobre una base de la versión anterior y los
--  permisos del final NO se aplican. Pasó, y por eso está escrito.
drop function if exists comision_baja(text,text);

create or replace function comision_baja(p_club text, p_puesto text) returns json
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare n int;
begin
  update comision set borrado_en = now()
   where club = p_club and puesto = p_puesto and borrado_en is null;
  get diagnostics n = row_count;
  return json_build_object('ok', true, 'dados_de_baja', n);
end $$;
revoke execute on function comision_baja(text,text) from public, anonymous, authenticated;

-- ---------- ver quién tiene acceso ----------
--  Sin las llaves. Para mirar desde el SQL Editor y nada más.
create or replace function comision_lista(p_club text) returns json
language sql security definer set search_path = pg_catalog, public, pg_temp as $$
  select coalesce(json_agg(json_build_object(
    'puesto', puesto, 'persona', persona, 'rol', rol, 'creada', creada, 'visto', visto)
    order by creada), '[]'::json)
  from comision where club = p_club and borrado_en is null
$$;
revoke execute on function comision_lista(text) from public, anonymous, authenticated;

-- ============================================================
--  QUIÉN PUEDE TOCAR QUÉ
-- ============================================================
--  Mismo criterio que `esquema.sql` y `padron.sql`: RLS prendida, sin
--  políticas, `revoke all`, y se entra sólo por funciones.
--
--  Ojo con `comision`: ahí viven las llaves. Si esa tabla se pudiera
--  leer, cualquiera sería administrador del club.

alter table comision enable row level security;
alter table cancha   enable row level security;
alter table avisos   enable row level security;

revoke all on comision, cancha, avisos from anonymous, authenticated;
revoke all on sequence avisos_id_seq from anonymous, authenticated;

--  Y el cierre: se le saca `execute` a todas las funciones y se devuelven
--  sólo las puertas de la app, las de los tres archivos. La lista vive en
--  `cerrar_puertas()`, en `esquema.sql`; las cinco de acá son
--  `comision_entrar`, `club_estado`, `cancha_poner`, `aviso_poner` y
--  `aviso_bajar`.
select cerrar_puertas();
$sql$;
end $club$;

-- ============================================================
-- ---------- 4. padron.sql (v28), sólo si está instalado ----------
-- ============================================================
do $padron$
begin
  if to_regclass('public.padron') is null then
    raise notice 'padron.sql no está instalado: se saltea';
    return;
  end if;
  execute $sql$
-- ============================================================
--  TRISQUELIA · EL ALTA DE SOCIOS
-- ============================================================
--  Se pega DESPUÉS de `esquema.sql`, en el mismo SQL Editor.
--  Usa `recortar()` y `cerrar_puertas()`, que viven allá.
--
--  QUÉ PROBLEMA RESUELVE
--  Hoy cualquiera con el código de una ronda se suma con el nombre
--  que quiera. Para jugar entre amigos alcanza; para un torneo que
--  cuenta para el handicap, no: el que entra tiene que ser un socio
--  y tiene que poder probarlo.
--
--  LA IDEA, Y ES UNA SOLA
--  El club ya sabe quién es cada socio y cómo contactarlo: está en
--  el padrón. Entonces el que se registra escribe su DNI, y el
--  código de seis dígitos NO va a la dirección que él escribió: va
--  A LA QUE EL CLUB YA TENÍA. Si lo recibe, es él.
--
--  Esa sola distinción es lo que convierte al DNI en una prueba de
--  identidad en vez de en un dato que cualquiera puede copiar de un
--  carnet. Si alguna vez alguien propone "que se mande al mail que
--  puso", se cae todo el edificio: el DNI de otro se consigue.
--
--  POR ESO EL PADRÓN NO SE PUEDE ESPIAR
--  Si se pudiera preguntar DNI por DNI y ver cuáles existen, con
--  paciencia se arma la lista de socios del club. Acá:
--    · misma forma de respuesta exista el DNI o no,
--    · y el mismo tiempo, porque el trabajo caro se hace siempre,
--    · tres pedidos por hora por DNI y sesenta en total por hora,
--    · pasado el límite, respuesta neutra para todos.
--  El mail nunca sale entero: sale `j••••z@gmail.com`, lo justo
--  para que uno reconozca su casilla y nadie más aprenda nada.
--
--  EL CÓDIGO NO SE GUARDA
--  De los seis dígitos se guarda sólo el hash bcrypt, igual que una
--  clave. Vence a los diez minutos y muere al primer uso. Ni yo, ni
--  el que entre a la base, puede leer el código de nadie.
--
--  QUIÉN MANDA EL MAIL
--  Postgres no manda mails. `codigo_pedir()` prepara el código y lo
--  devuelve UNA vez, a quien lo pidió — y a esa función sólo la
--  puede llamar la Neon Function del alta, que corre en el servidor
--  y tiene la clave de Brevo. El teléfono nunca la alcanza: para él
--  existe una sola puerta, la Function, y de ahí vuelve nada más
--  que el estado y la pista del mail.
--
--  DATOS PERSONALES · ley 25.326
--  Acá adentro viven el DNI, el nombre, el mail y el teléfono de
--  123 personas. Este archivo es la ESTRUCTURA y no tiene ni un
--  dato de nadie: el padrón se carga aparte y NUNCA va a un
--  repositorio. Las bajas son lógicas (`activo = false`), nunca un
--  `delete`, igual que en `esquema.sql`.
-- ============================================================

-- ---------- los dos roles de la Data API ----------
--  Mismo seguro que en `esquema.sql`, por si esto se corre solo.
do $$
begin
  if not exists (select 1 from pg_roles where rolname = 'anonymous') then
    create role anonymous nologin;
  end if;
  if not exists (select 1 from pg_roles where rolname = 'authenticated') then
    create role authenticated nologin;
  end if;
end $$;

-- ---------- bcrypt ----------
--  `crypt()` y `gen_salt('bf')` vienen de acá. Se usa para el código
--  de seis dígitos y para la clave de la cuenta: ninguno de los dos
--  se guarda nunca en claro.
--
--  Vive en su propio esquema, `extensions`, y no en `public`: en `public`
--  sus funciones nacían con `execute` para todos, y la Data API podía
--  llamarlas. Acá nadie de afuera tiene `usage`, y las funciones del alta
--  las llaman con nombre completo (`extensions.crypt`).
--
--  Si ya estaba en `public` (hasta la v27), se muda. Si el dueño de la base
--  no puede mudarla —en Neon sus funciones pueden ser del administrador—,
--  se borra y se vuelve a crear: pgcrypto no guarda datos, no se pierde nada.
create schema if not exists extensions;
revoke all on schema extensions from public, anonymous, authenticated;

do $$
declare v_esq text;
begin
  select extnamespace::regnamespace::text into v_esq
    from pg_extension where extname = 'pgcrypto';
  if v_esq is not null and v_esq <> 'extensions' then
    begin
      alter extension pgcrypto set schema extensions;
    exception when insufficient_privilege then
      drop extension pgcrypto;
    end;
  end if;
end $$;

create extension if not exists pgcrypto with schema extensions;

-- ============================================================
--  LAS TABLAS
-- ============================================================

-- ---------- el padrón que da el club ----------
--  Es un espejo de la lista del club, no la verdad del club. Se
--  recarga cuando el club manda una lista nueva. Nadie escribe acá
--  desde la app.
create table if not exists padron (
  dni         text primary key,
  apellido    text not null,
  nombres     text not null,
  mail        text,
  tel         text,
  tel_dudoso  boolean not null default false,  -- 6 dígitos sueltos: ¿celular o fijo?
  socio       text,                            -- número de socio, si el club lo tiene
  activo      boolean not null default true,   -- baja lógica, ley 25.326
  cargado_en  timestamptz not null default now()
);

-- ---------- la cuenta, que es lo que la persona controla ----------
--  Un DNI, una cuenta. `llave` es el mismo invento que en
--  `esquema.sql`: el secreto de ESTE teléfono, que viaja en cada
--  escritura y nunca sale en una consulta.
create table if not exists cuentas (
  dni          text primary key references padron(dni) on delete restrict,
  llave        text not null,
  clave_hash   text not null,
  creada       timestamptz not null default now(),
  ultimo_visto timestamptz,
  borrado_en   timestamptz
);

-- ---------- el código de seis dígitos ----------
--  Uno vivo por DNI como mucho: pedir otro pisa el anterior, así no
--  quedan cinco códigos válidos dando vueltas.
create table if not exists codigos (
  dni       text primary key references padron(dni) on delete cascade,
  hash      text not null,                 -- bcrypt, nunca el código
  vence_en  timestamptz not null,
  intentos  int not null default 0,
  creado_en timestamptz not null default now()
);

-- ---------- el libro de pedidos, que es el freno ----------
--  Una fila por intento, exista el DNI o no. De acá salen los tres
--  límites. `dni_pedido` puede ser un DNI que no existe: eso es
--  justamente lo que hay que contar para que no se pueda barrer.
create table if not exists pedidos (
  id         bigserial primary key,
  dni_pedido text not null,
  cuando     timestamptz not null default now()
);

-- ---------- la migración ----------
--  Mismo criterio que en `esquema.sql`: en una base que ya existe
--  agregan la columna sin tocar los datos; en una nueva no hacen nada.
alter table padron  add column if not exists tel_dudoso boolean not null default false;
alter table padron  add column if not exists activo     boolean not null default true;
alter table cuentas add column if not exists borrado_en timestamptz;

-- ---------- los índices ----------
--  Los dos que usan los frenos, y el del mail para el día que se
--  entre con la dirección en vez del DNI.
create index if not exists pedidos_por_rato  on pedidos (cuando);
create index if not exists pedidos_por_dni   on pedidos (dni_pedido, cuando);
create index if not exists padron_por_mail   on padron (lower(mail)) where mail is not null;

-- ============================================================
--  LOS AYUDANTES · nadie los llama de afuera
-- ============================================================

-- ---------- tapar el mail ----------
--  `juanperez@gmail.com` → `j•••••••z@gmail.com`. Se ven la primera
--  y la última letra y el dominio entero: alcanza para que uno
--  reconozca su casilla y no alcanza para adivinarla.
create or replace function tapar_mail(t text) returns text
language sql immutable as $$
  select case
    when t is null or position('@' in t) = 0 then null
    when length(split_part(t,'@',1)) <= 2
      then left(split_part(t,'@',1),1) || '•••@' || split_part(t,'@',2)
    else left(split_part(t,'@',1),1)
       || repeat('•', greatest(length(split_part(t,'@',1)) - 2, 1))
       || right(split_part(t,'@',1),1) || '@' || split_part(t,'@',2)
  end
$$;
revoke execute on function tapar_mail(text) from public, anonymous, authenticated;

-- ---------- tapar el teléfono ----------
create or replace function tapar_tel(t text) returns text
language sql immutable as $$
  select case when t is null or length(t) < 4 then null
              else repeat('•', greatest(length(t)-4,0)) || right(t,4) end
$$;
revoke execute on function tapar_tel(text) from public, anonymous, authenticated;

-- ---------- seis dígitos al azar ----------
--  `gen_random_bytes` y no `random()`: el segundo es predecible si
--  se conoce la semilla, y acá esto ES la credencial.
create or replace function codigo_nuevo() returns text
language sql as $$
  select lpad((((get_byte(b,0)::int << 16) | (get_byte(b,1)::int << 8) | get_byte(b,2)::int)
               % 1000000)::text, 6, '0')
  from (select extensions.gen_random_bytes(3) as b) _
$$;
revoke execute on function codigo_nuevo() from public, anonymous, authenticated;

-- ---------- el freno ----------
--  Tres capas, y la tercera es la que importa:
--   1. tres pedidos por hora para el MISMO DNI — contra el que
--      insiste con uno solo;
--   2. sesenta pedidos por hora en total — contra el que prueba
--      miles de DNI distintos, que es como se barre un padrón;
--   3. y la respuesta pasado el límite es la misma que la de un DNI
--      que no existe, así el freno tampoco cuenta nada.
create or replace function limite_ok(p_dni text) returns boolean
language plpgsql as $$
declare v_mio int; v_todos int;
begin
  insert into pedidos (dni_pedido) values (p_dni);
  delete from pedidos where cuando < now() - interval '2 hours';
  select count(*) into v_mio   from pedidos
   where dni_pedido = p_dni and cuando > now() - interval '1 hour';
  select count(*) into v_todos from pedidos
   where cuando > now() - interval '1 hour';
  return v_mio <= 3 and v_todos <= 60;
end $$;
revoke execute on function limite_ok(text) from public, anonymous, authenticated;

-- ============================================================
--  LA PUERTA DEL ALTA · sólo la llama la Function del servidor
-- ============================================================

-- ---------- pedir el código ----------
--  Devuelve CUATRO estados, que son los cuatro que la app ya sabe
--  dibujar: `codigo`, `usado`, `sincontacto`, `nopadron`.
--
--  El campo `codigo` del JSON sale UNA sola vez y sólo para quien
--  llama a esta función, que es la Neon Function que manda el mail.
--  El teléfono recibe la respuesta de la Function, no ésta.
--
--  Sobre el tiempo: el `crypt()` es lo caro de todo esto —unos 60
--  milisegundos a propósito— y se corre SIEMPRE, incluso cuando el
--  DNI no existe y el código se tira a la basura. Si sólo se
--  corriera para los que existen, la diferencia de tiempo sería, de
--  hecho, la respuesta: "este DNI tardó más, entonces es socio".
create or replace function codigo_pedir(p_dni text)
returns json
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare
  v_dni text := regexp_replace(coalesce(p_dni,''), '\D', '', 'g');
  v_p   padron%rowtype;
  v_cod text := codigo_nuevo();
  v_h   text;
  v_hay boolean;
begin
  if length(v_dni) < 7 or length(v_dni) > 8 then
    return json_build_object('estado','nopadron');
  end if;

  if not limite_ok(v_dni) then
    -- Misma respuesta que un DNI que no existe: el freno no delata nada.
    perform extensions.crypt(v_cod, extensions.gen_salt('bf', 8));
    return json_build_object('estado','nopadron');
  end if;

  select * into v_p from padron where dni = v_dni and activo;

  -- El trabajo caro, siempre, exista o no el socio.
  v_h := extensions.crypt(v_cod, extensions.gen_salt('bf', 8));

  if v_p.dni is null then
    return json_build_object('estado','nopadron');
  end if;

  if exists (select 1 from cuentas where dni = v_dni and borrado_en is null) then
    return json_build_object('estado','usado');
  end if;

  v_hay := (v_p.mail is not null) or (v_p.tel is not null and not v_p.tel_dudoso);
  if not v_hay then
    return json_build_object('estado','sincontacto');
  end if;

  insert into codigos (dni, hash, vence_en, intentos)
  values (v_dni, v_h, now() + interval '10 minutes', 0)
  on conflict (dni) do update
    set hash = excluded.hash, vence_en = excluded.vence_en,
        intentos = 0, creado_en = now();

  return json_build_object(
    'estado', 'codigo',
    'pista',  coalesce(tapar_mail(v_p.mail), tapar_tel(v_p.tel)),
    -- lo que sigue es para la Function que manda el mail, y muere ahí
    'mail',   v_p.mail,
    'tel',    v_p.tel,
    'codigo', v_cod
  );
end $$;
revoke execute on function codigo_pedir(text) from public, anonymous, authenticated;

-- ============================================================
--  LO QUE SÍ LLAMA EL TELÉFONO
-- ============================================================

-- ---------- verificar el código ----------
--  Cinco intentos y el código se muere. No devuelve el nombre ni
--  nada del socio: devuelve un TICKET de cinco minutos, que es lo
--  único que sirve para crear la cuenta. Así, aunque alguien
--  adivinara un código, todavía tiene que usarlo ya.
create or replace function codigo_verificar(p_dni text, p_codigo text)
returns json
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare
  v_dni text := regexp_replace(coalesce(p_dni,''), '\D', '', 'g');
  v_c   codigos%rowtype;
  v_t   text;
begin
  --  `intentos >= 0` deja afuera la fila del ticket, que usa -1: un ticket ya
  --  ganado no se puede volver a gastar como si fuera un código.
  select * into v_c from codigos where dni = v_dni and intentos >= 0;

  if v_c.dni is null or v_c.vence_en < now() or v_c.intentos >= 5 then
    -- Se corre igual para que fallar cueste lo mismo que acertar.
    perform extensions.crypt(coalesce(p_codigo,''), extensions.gen_salt('bf', 8));
    delete from codigos where dni = v_dni and (vence_en < now() or intentos >= 5);
    return json_build_object('error', 'ese código no sirve');
  end if;

  update codigos set intentos = intentos + 1 where dni = v_dni;

  if v_c.hash <> extensions.crypt(coalesce(p_codigo,''), v_c.hash) then
    return json_build_object('error', 'ese código no sirve');
  end if;

  -- Acertó: el código muere acá y queda un ticket corto en su lugar.
  v_t := replace(gen_random_uuid()::text, '-', '');
  delete from codigos where dni = v_dni;
  insert into codigos (dni, hash, vence_en, intentos)
  values (v_dni, extensions.crypt(v_t, extensions.gen_salt('bf', 8)), now() + interval '5 minutes', -1);

  return json_build_object('ok', true, 'ticket', v_t);
end $$;

-- ---------- crear la cuenta ----------
--  El nombre sale del PADRÓN, no de lo que escriba la persona: ése
--  es el sentido de haber verificado. La clave se guarda hasheada;
--  el largo mínimo lo comprueba también la app, pero acá se repite
--  porque el servidor no confía en el teléfono.
create or replace function cuenta_crear(p_dni text, p_ticket text, p_clave text)
returns json
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare
  v_dni text := regexp_replace(coalesce(p_dni,''), '\D', '', 'g');
  v_c   codigos%rowtype;
  v_p   padron%rowtype;
  v_ll  text;
begin
  if length(coalesce(p_clave,'')) < 8 then
    return json_build_object('error', 'la clave necesita ocho caracteres');
  end if;

  select * into v_c from codigos where dni = v_dni and intentos = -1;
  if v_c.dni is null or v_c.vence_en < now()
     or v_c.hash <> extensions.crypt(coalesce(p_ticket,''), v_c.hash) then
    return json_build_object('error', 'volvé a pedir el código');
  end if;

  select * into v_p from padron where dni = v_dni and activo;
  if v_p.dni is null then
    return json_build_object('error', 'volvé a pedir el código');
  end if;

  if exists (select 1 from cuentas where dni = v_dni and borrado_en is null) then
    return json_build_object('error', 'ese DNI ya tiene una cuenta');
  end if;

  v_ll := replace(gen_random_uuid()::text,'-','') || replace(gen_random_uuid()::text,'-','');

  insert into cuentas (dni, llave, clave_hash, ultimo_visto)
  values (v_dni, v_ll, extensions.crypt(p_clave, extensions.gen_salt('bf', 10)), now())
  on conflict (dni) do update
    set llave = excluded.llave, clave_hash = excluded.clave_hash,
        borrado_en = null, ultimo_visto = now();

  delete from codigos where dni = v_dni;

  return json_build_object('ok', true, 'llave', v_ll,
    'nombre', v_p.nombres, 'apellido', v_p.apellido,
    'socio', v_p.socio, 'mail', v_p.mail);
end $$;

-- ---------- entrar ----------
--  Con DNI y clave. Devuelve la llave de vuelta: es lo que el
--  teléfono guarda y presenta después. Un DNI que no existe y una
--  clave equivocada dan el mismo error y tardan lo mismo.
create or replace function entrar(p_dni text, p_clave text)
returns json
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare
  v_dni text := regexp_replace(coalesce(p_dni,''), '\D', '', 'g');
  v_cu  cuentas%rowtype;
  v_p   padron%rowtype;
begin
  select * into v_cu from cuentas where dni = v_dni and borrado_en is null;

  if v_cu.dni is null then
    perform extensions.crypt(coalesce(p_clave,''), extensions.gen_salt('bf', 10));
    return json_build_object('error', 'no coinciden el DNI y la clave');
  end if;

  if v_cu.clave_hash <> extensions.crypt(coalesce(p_clave,''), v_cu.clave_hash) then
    return json_build_object('error', 'no coinciden el DNI y la clave');
  end if;

  update cuentas set ultimo_visto = now() where dni = v_dni;
  select * into v_p from padron where dni = v_dni;

  return json_build_object('ok', true, 'llave', v_cu.llave,
    'nombre', v_p.nombres, 'apellido', v_p.apellido,
    'socio', v_p.socio, 'mail', v_p.mail);
end $$;

-- ============================================================
--  LO QUE CORRE EL CLUB A MANO · nadie de afuera
-- ============================================================

-- ---------- cargar el padrón ----------
--  Se llama una vez por socio desde el SQL Editor, con el CSV que
--  sale de `preparar-padron.py`. Vuelve a correrse sin miedo: pisa
--  el contacto y deja las cuentas donde están.
create or replace function padron_cargar(
  p_dni text, p_apellido text, p_nombres text,
  p_mail text, p_tel text, p_tel_dudoso boolean, p_socio text
) returns json
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare v_dni text := regexp_replace(coalesce(p_dni,''), '\D', '', 'g');
begin
  if length(v_dni) < 7 then return json_build_object('error','DNI corto'); end if;
  insert into padron (dni, apellido, nombres, mail, tel, tel_dudoso, socio)
  values (v_dni, recortar(p_apellido,60), recortar(p_nombres,60),
          lower(recortar(p_mail,120)), recortar(p_tel,30),
          coalesce(p_tel_dudoso,false), recortar(p_socio,12))
  on conflict (dni) do update
    set apellido = excluded.apellido, nombres = excluded.nombres,
        mail = excluded.mail, tel = excluded.tel,
        tel_dudoso = excluded.tel_dudoso, socio = excluded.socio,
        activo = true;
  return json_build_object('ok', true);
end $$;
revoke execute on function padron_cargar(text,text,text,text,text,boolean,text)
  from public, anonymous, authenticated;

-- ---------- habilitar a mano ----------
--  Para los que no tienen a dónde recibir el código (dos dominios de
--  empresa muertos y uno sin mail). El club los verifica en persona
--  y les carga un contacto, o les crea la cuenta con una clave que
--  la persona cambia después.
create or replace function habilitar_contacto(p_dni text, p_mail text, p_tel text)
returns json
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare v_dni text := regexp_replace(coalesce(p_dni,''), '\D', '', 'g');
begin
  update padron set mail = lower(recortar(p_mail,120)),
                    tel = recortar(p_tel,30), tel_dudoso = false
   where dni = v_dni and activo;
  if not found then return json_build_object('error','ese DNI no está en el padrón'); end if;
  return json_build_object('ok', true);
end $$;
revoke execute on function habilitar_contacto(text,text,text)
  from public, anonymous, authenticated;

-- ---------- dar de baja ----------
--  Baja lógica, siempre. El socio que se va deja de poder entrar,
--  pero sus tarjetas siguen siendo la prueba de las vueltas que jugó.
create or replace function socio_baja(p_dni text) returns json
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare v_dni text := regexp_replace(coalesce(p_dni,''), '\D', '', 'g');
begin
  update padron  set activo = false     where dni = v_dni;
  update cuentas set borrado_en = now() where dni = v_dni and borrado_en is null;
  delete from codigos where dni = v_dni;
  return json_build_object('ok', true);
end $$;
revoke execute on function socio_baja(text) from public, anonymous, authenticated;

-- ---------- barrer lo vencido ----------
--  Códigos muertos y libro de pedidos viejo. Lo puede correr la
--  Function por reloj, una vez por día, o el club a mano.
create or replace function limpiar_alta() returns json
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare v_c int; v_p int;
begin
  delete from codigos where vence_en < now() - interval '1 hour';
  get diagnostics v_c = row_count;
  delete from pedidos where cuando < now() - interval '2 hours';
  get diagnostics v_p = row_count;
  return json_build_object('codigos', v_c, 'pedidos', v_p);
end $$;
revoke execute on function limpiar_alta() from public, anonymous, authenticated;

-- ============================================================
--  QUIÉN PUEDE TOCAR QUÉ
-- ============================================================
--  Mismo criterio que `esquema.sql`, y acá pesa más: en estas
--  tablas hay datos personales de 123 personas.
--
--  RLS activa y sin políticas = todo bloqueado, más un `revoke all`.
--  Un `select * from padron` desde la app rebota por permisos, no
--  devuelve una lista vacía que después alguien confunda con "no hay
--  socios cargados".

alter table padron  enable row level security;
alter table cuentas enable row level security;
alter table codigos enable row level security;
alter table pedidos enable row level security;

revoke all on padron, cuentas, codigos, pedidos from anonymous, authenticated;
revoke all on sequence pedidos_id_seq from anonymous, authenticated;

--  Y el cierre: se revoca TODO y se devuelven sólo las puertas de la app,
--  de los tres archivos, con `cerrar_puertas()` (vive en `esquema.sql`).
--  Las de acá son tres: `codigo_verificar`, `cuenta_crear` y `entrar`.
--  `codigo_pedir` NO está a propósito: ésa la llama la Function del
--  servidor, con su propia conexión, y el teléfono no la alcanza nunca.
select cerrar_puertas();
$sql$;
end $padron$;

-- ---------- 5. las puertas, una vez más, con todo ya en su lugar ----------
select cerrar_puertas();

commit;

-- ---------- 6. la prueba: qué puede llamar `anonymous` ----------
select n.nspname as esquema, p.oid::regprocedure as funcion
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
 where n.nspname in ('public', 'extensions')
   and has_schema_privilege('anonymous', n.oid, 'usage')
   and has_function_privilege('anonymous', p.oid, 'execute')
 order by 1, 2;
