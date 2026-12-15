-- ============================================================
--  PRUEBAS DE LÍMITES · lo que entra de afuera (v28)
-- ============================================================
--  Cómo correrlo, contra un Postgres vacío:
--
--    createdb t && psql -d t -c 'create role anonymous' -c 'create role authenticated'
--    psql -d t -f esquema.sql
--    psql -d t -f esquema.sql          -- otra vez: tiene que ser idempotente
--    psql -d t -f padron.sql           -- opcional, igual que club.sql: si están,
--    psql -d t -f club.sql             --   se prueban también sus permisos
--    psql -d t -f esquema.sql          -- y otra vez: no les saca los permisos a los otros
--    psql -d t -f pruebas/limitestest.sql
--
--  Hace `set role anonymous` para probar como la Data API: si no se corre como
--  superusuario, el usuario tiene que ser miembro (`grant anonymous to yo`).
--
--  Da una línea por comprobación y un resumen al final. Cualquier ✗ es un bug.
--
--  Todo esto es ADVERSARIO: el que tiene el token anónimo —que se pide sin
--  registrarse— llama a las funciones con lo que quiera. La app arma bien
--  sus valores; lo que se prueba acá es que nadie más pueda meter basura,
--  llenar la base, ni entrar a una puerta que no es de la app.
-- ============================================================

\set ON_ERROR_STOP on
\pset pager off

create temp table _r (ok boolean, que text);
create or replace function _ok(p boolean, q text) returns void
language sql as $$ insert into _r values (p, q) $$;
--  Corre `q` y devuelve el SQLSTATE del error, o null si no falló. Lo que
--  hizo antes de fallar se deshace: es justo lo que se quiere comprobar.
create or replace function _falla(q text) returns text
language plpgsql as $$
begin
  execute q;
  return null;
exception when others then
  return sqlstate;
end $$;

do $$
declare
  j json; n int; m int; c int; ka text; kc text; s text;
  ok_id text := 'dk3j2h1x9mz4q-LIM001';      -- la forma que arma la app
  f text; faltan int;
begin
  -- ---------- 0. terreno limpio ----------
  delete from rondas where codigo like 'LIM%' or codigo like 'CAP%' or codigo like 'OLD%'
                        or codigo like 'PUR%';

  j  := ronda_abrir('LIM001','Trisquelia','18 hoyos',18,false, ok_id,'Mauro','MD',7.4,8,'negras');
  ka := j->>'llave';
  perform _ok(ka ~ '^[0-9a-f]{64}$', 'una ronda normal se abre y la llave tiene la forma que se exige');
  select count(*) into c from rondas;

  -- ---------- 1. el código de la ronda ----------
  foreach s in array array['ABC','ABCDEFG','AB-CD1','ÑANDÚ1','AB CD1','',repeat('A',100000)] loop
    perform _ok(_falla(format($q$select ronda_estado(%L, null)$q$, s)) = '22023',
       'código "' || left(s,12) || case when length(s) > 12 then '…' else '' end
       || '" (' || length(s) || ' letras) → error 22023');
  end loop;
  perform _ok(_falla($q$select ronda_estado(null, null)$q$) = '22023', 'código null → error');
  perform _ok(_falla($q$select ronda_abrir('ABC','T',null,18,false,'x-ABC','X','X',null,null,null)$q$) = '22023',
     'ronda_abrir con código corto → error');
  perform _ok((ronda_estado('lim001', null))->'ronda'->>'codigo' = 'LIM001',
     'en minúsculas vale: se pasa a mayúsculas');
  select count(*) into n from rondas;
  perform _ok(n = c, 'ningún código malo dejó una ronda escrita');

  -- ---------- 2. el id del jugador ----------
  foreach s in array array['ja','ja-abc123','ja-LIM00','ja-LIM0011','a b-LIM001','x;drop-LIM001',
                           '-LIM001', 'ñandú-LIM001', repeat('a',41) || '-LIM001',
                           repeat('a',200000) || '-LIM001'] loop
    perform _ok(_falla(format($q$select ronda_unirse('LIM001', %L, 'X','X', 10, 10, 'mixta')$q$, s)) = '22023',
       'id "' || left(s,16) || case when length(s) > 16 then '…' else '' end || '" → error 22023');
  end loop;
  perform _ok(_falla($q$select ronda_unirse('LIM001', null, 'X','X', 10, 10, 'mixta')$q$) = '22023',
     'id null → error');
  j := ronda_unirse('LIM001', repeat('a',40) || '-LIM001', 'Cuarenta', 'CU', 10, 10, 'mixta');
  perform _ok(j->>'llave' is not null, 'un id de 40 caracteres + código sí entra (el tope justo)');
  kc := j->>'llave';
  perform _ok(_falla(format($q$select anotar('LIM001', %L, 'mal', %L, 1, 4, 2, 0, 0, 'fw')$q$, ka, ok_id)) = '22023',
     'anotar con p_por malo → error');
  perform _ok(_falla(format($q$select anotar('LIM001', %L, %L, 'mal', 1, 4, 2, 0, 0, 'fw')$q$, ka, ok_id)) = '22023',
     'anotar con p_de malo → error');
  perform _ok(_falla(format($q$select marcar_a('LIM001', %L, %L, 'mal')$q$, ka, ok_id)) = '22023',
     'marcar_a con p_a malo → error');
  perform _ok((marcar_a('LIM001', ka, ok_id, null))->>'ok' is not null,
     'marcar_a con p_a null sigue valiendo: es "no le marco a nadie"');
  select count(*) into n from jugadores where ronda = 'LIM001';
  perform _ok(n = 2, 'ningún id malo dejó un jugador escrito (quedan los 2 buenos)');

  -- ---------- 3. la llave ----------
  foreach s in array array['llave-inventada', upper(ka), left(ka,63), ka || '0', repeat('z',64),
                           repeat('a',1000000)] loop
    perform _ok(_falla(format($q$select ronda_cerrar('LIM001', %L)$q$, s)) = '22023',
       'llave "' || left(s,12) || '…" (' || length(s) || ') → error 22023');
  end loop;
  perform _ok(_falla(format($q$select ronda_unirse('LIM001', %L, 'X','X',10,10,'m', 'no-hex')$q$, ok_id)) = '22023',
     'ronda_unirse con llave mal formada → error');
  perform _ok((anotar('LIM001', null, ok_id, ok_id, 1, 4, 2, 0, 0, 'fw'))->>'error' = 'no sos vos',
     'llave null no es error de forma: sigue siendo "no sos vos"');
  perform _ok((anotar('LIM001', repeat('0',64), ok_id, ok_id, 1, 4, 2, 0, 0, 'fw'))->>'error' = 'no sos vos',
     'una llave bien formada pero inventada: "no sos vos"');
  perform _ok((select not cerrada from rondas where codigo = 'LIM001'), 'la ronda sigue abierta');

  -- ---------- 4. la vuelta, el index y el handicap ----------
  perform _ok(_falla($q$select ronda_abrir('LIM002','T',null,7,false,'x-LIM002','X','X',10,10,null)$q$) = '22023',
     'vuelta de 7 hoyos → error');
  perform _ok(_falla($q$select ronda_abrir('LIM002','T',null,-18,false,'x-LIM002','X','X',10,10,null)$q$) = '22023',
     'vuelta de -18 → error');
  perform _ok(not exists (select 1 from rondas where codigo = 'LIM002'), 'y no quedó la ronda escrita');
  perform _ok((ronda_abrir('LIM002','T',null,9,false,'x-LIM002','X','X',10,5,null))->>'llave' is not null,
     'vuelta de 9 sí');
  perform _ok((ronda_abrir('LIM003','T',null,null,false,'x-LIM003','X','X',null,null,null))->'ronda'->>'vuelta' = '18',
     'vuelta null es 18, como antes; index y handicap null también valen');
  foreach s in array array['999','-11','54.1','NaN','1e300'] loop
    perform _ok(_falla(format($q$select ronda_unirse('LIM001','i-LIM001','X','X',%L::numeric,10,'m')$q$, s)) = '22023',
       'index ' || s || ' → error');
  end loop;
  foreach s in array array['500','-50','81'] loop
    perform _ok(_falla(format($q$select ronda_unirse('LIM001','h-LIM001','X','X',10,%s,'m')$q$, s)) = '22023',
       'handicap de cancha ' || s || ' → error');
  end loop;
  perform _ok(_falla($q$select ronda_unirse('LIM001','h-LIM001','X','X',10,2147483647,'m')$q$) = '22023',
     'handicap de cancha 2147483647 → error');
  j := ronda_unirse('LIM001','i54-LIM001','Index54','IX',54,62,'negras');
  perform _ok(j->>'llave' is not null,
     'index 54 desde negras da handicap 62, y entra (por eso el tope es 80 y no 54)');
  j := ronda_unirse('LIM001','neg-LIM001','Plus','PL',-10,-11,'negras');
  perform _ok(j->>'llave' is not null, 'un +10 de index (handicap -11) también entra');

  -- ---------- 5. anotar fuera de rango ----------
  select count(*) into m from anotaciones where ronda = 'LIM001';
  foreach s in array array['0,4,2,0,0','19,4,2,0,0','null,4,2,0,0','1,0,2,0,0','1,21,2,0,0',
                           '1,4,16,0,0','1,4,-1,0,0','1,4,2,10,0','1,4,2,0,10'] loop
    perform _ok(_falla(format($q$select anotar('LIM001', %L, %L, %L, %s, 'fw')$q$, ka, ok_id, ok_id, s)) = '22023',
       'anotar (hoyo,golpes,putts,bunker,penal) = (' || s || ') → error 22023');
  end loop;
  select count(*) into n from anotaciones where ronda = 'LIM001';
  perform _ok(n = m, 'ninguna anotación fuera de rango quedó escrita');
  perform _ok((anotar('LIM001', ka, ok_id, ok_id, 18, 20, 15, 9, 9, repeat('x',5000)))->>'ok' is not null,
     'los bordes sí valen (hoyo 18, 20 golpes, 15 putts, 9 y 9) y el texto largo se recorta');
  perform _ok((anotar('LIM001', ka, ok_id, ok_id, 1, null, null, null, null, null))->>'ok' is not null,
     'y los datos opcionales pueden ir en null');

  -- ---------- 6. ronda_abrir no entra a cualquier ronda ----------
  perform ronda_cerrar('LIM001', ka);
  select count(*) into n from jugadores where ronda = 'LIM001';
  j := ronda_abrir('LIM001','T',null,18,false,'nuevo-LIM001','Nuevo','NU',10,10,null);
  perform _ok(j->>'error' = 'ese código está ocupado', 'ronda_abrir NO entra a una ronda cerrada');
  perform _ok((select count(*) from jugadores where ronda = 'LIM001') = n, 'y no sumó a nadie');
  perform _ok((select cerrada from rondas where codigo = 'LIM001'), 'ni la reabrió');

  perform ronda_abrir('LIM004','T',null,18,false,'x-LIM004','X','X',10,10,null);
  update rondas set creada = now() - interval '2 days' where codigo = 'LIM004';
  j := ronda_abrir('LIM004','T',null,18,false,'otro-LIM004','Otro','OT',10,10,null);
  perform _ok(j->>'error' = 'ese código está ocupado', 'ni a una ronda de hace dos días, aunque esté abierta');
  j := ronda_abrir('LIM002','T',null,18,false,'y-LIM002','Y','Y',10,10,null);
  perform _ok(j->>'llave' is not null, 'a una abierta de hoy sí, como siempre');

  -- ---------- 7. el tope de 300 rondas por hora ----------
  select count(*) into c from rondas where creada > now() - interval '1 hour';
  faltan := 299 - c;
  insert into rondas (codigo, club, creada)
  select 'CAP' || lpad(i::text, 3, '0'), 'T', now() - (i % 55) * interval '1 minute'
    from generate_series(1, faltan) i;
  j := ronda_abrir('LIM005','T',null,18,false,'x-LIM005','X','X',10,10,null);
  perform _ok(j->>'llave' is not null, 'con 299 rondas en la hora, la 300 se abre');
  perform _ok(_falla($q$select ronda_abrir('LIM006','T',null,18,false,'x-LIM006','X','X',10,10,null)$q$) = '54000',
     'la 301 no: error 54000, "demasiadas rondas nuevas"');
  perform _ok(not exists (select 1 from rondas where codigo = 'LIM006'), 'y no quedó escrita');
  j := ronda_abrir('LIM002','T',null,18,false,'z-LIM002','Z','Z',10,10,null);
  perform _ok(j->>'llave' is not null, 'entrar a una ronda que ya existe no cuenta para el tope');
  update rondas set creada = now() - interval '61 minutes' where codigo like 'CAP%';
  j := ronda_abrir('LIM006','T',null,18,false,'x-LIM006','X','X',10,10,null);
  perform _ok(j->>'llave' is not null, 'pasada la hora, se vuelve a poder');
  delete from rondas where codigo like 'CAP%';

  -- ---------- 8. la limpieza al paso, con tope ----------
  insert into rondas (codigo, club, creada)
  select 'OLD' || lpad(i::text, 3, '0'), 'T', now() - interval '40 days'
    from generate_series(1, 25) i;
  insert into rondas (codigo, club, creada, borrado_en)
  select 'PUR' || lpad(i::text, 3, '0'), 'T', now() - interval '300 days', now() - interval '200 days'
    from generate_series(1, 25) i;
  insert into jugadores (id, ronda, nombre) values ('v-OLD001', 'OLD001', 'Viejo');
  perform ronda_abrir('LIM007','T',null,18,false,'x-LIM007','X','X',10,10,null);
  select count(*) into n from rondas where codigo like 'OLD%' and borrado_en is not null;
  perform _ok(n = 20, 'una ronda nueva marca de a 20 las de más de 30 días (marcó ' || n || ')');
  perform _ok((select borrado_en is not null from jugadores where id = 'v-OLD001'),
     'y sus jugadores también quedan marcados');
  select count(*) into n from rondas where codigo like 'PUR%';
  perform _ok(n = 5, 'y destruye de a 20 las borradas hace más de 90 días (quedan ' || n || ')');
  perform ronda_abrir('LIM008','T',null,18,false,'x-LIM008','X','X',10,10,null);
  perform _ok((select count(*) from rondas where codigo like 'OLD%' and borrado_en is null) = 0
          and (select count(*) from rondas where codigo like 'PUR%') = 0,
     'la siguiente ronda termina el trabajo');
  perform _ok((select count(*) from rondas where codigo like 'OLD%') = 25,
     'las de 40 días siguen en la base: marcar no es borrar');
  perform ronda_abrir('LIM009','T',null,18,false,'x-LIM009','X','X',10,10,null);
  perform _ok((select borrado_en is null from rondas where codigo = 'LIM002'),
     'y no toca una ronda de hoy');
  delete from rondas where codigo like 'OLD%';

  -- ---------- 9. el noveno jugador ----------
  for n in 2..8 loop
    perform ronda_unirse('LIM009', 'p' || n || '-LIM009', 'P' || n, 'P', 10, 10, 'mixta');
  end loop;
  select count(*) into n from jugadores where ronda = 'LIM009' and borrado_en is null;
  perform _ok(n = 8, 'entran ocho');
  j := ronda_unirse('LIM009', 'p9-LIM009', 'P9', 'P', 10, 10, 'mixta');
  perform _ok(j->>'error' is not null, 'el noveno rebota');
  j := ronda_abrir('LIM009','T',null,18,false,'p10-LIM009','P10','P',10,10,null);
  perform _ok(j->>'error' is not null, 'tampoco entra por ronda_abrir');
  select count(*) into n from jugadores where ronda = 'LIM009' and borrado_en is null;
  perform _ok(n = 8, 'y la ronda sigue en 8');
  perform _ok(pg_get_functiondef('entrar_jugador(text,text,text,text,numeric,int,text,text)'::regprocedure)
              ~* 'from rondas where codigo = v_cod for update',
     'entrar_jugador toma el candado de la ronda antes de contar (dos a la vez no pasan de 8)');

  -- ---------- 10. las puertas: exactamente las de la app ----------
  --  La lista que manda vive en `cerrar_puertas()`. Las que existen en esta
  --  base tienen que estar abiertas, y ninguna otra.
  select count(*) into n from unnest(array[
    'ronda_abrir(text,text,text,int,boolean,text,text,text,numeric,int,text,text)',
    'ronda_unirse(text,text,text,text,numeric,int,text,text)',
    'ronda_estado(text,timestamptz)',
    'anotar(text,text,text,text,int,int,int,int,int,text)',
    'marcar_a(text,text,text,text)',
    'ronda_cerrar(text,text)',
    'comision_entrar(text)', 'club_estado(text,timestamptz,boolean)',
    'cancha_poner(text,boolean,text)', 'aviso_poner(text,text,text,text,boolean,int)',
    'aviso_bajar(text,bigint)',
    'codigo_verificar(text,text)', 'cuenta_crear(text,text,text)', 'entrar(text,text)']) w(f)
   where to_regprocedure(w.f) is not null
     and not has_function_privilege('anonymous', to_regprocedure(w.f), 'execute');
  perform _ok(n = 0, 'todas las puertas de la app que existen están abiertas para anonymous ('
                     || n || ' cerradas)');

  select string_agg(p.oid::regprocedure::text, ', ') into s
    from pg_proc p
   where p.pronamespace = 'public'::regnamespace
     and p.proname not in ('_ok','_falla')            -- las de las pruebas
     and has_function_privilege('anonymous', p.oid, 'execute')
     and p.proname not in ('ronda_abrir','ronda_unirse','ronda_estado','anotar','marcar_a',
                           'ronda_cerrar','comision_entrar','club_estado','cancha_poner',
                           'aviso_poner','aviso_bajar','codigo_verificar','cuenta_crear','entrar');
  perform _ok(s is null, 'NINGUNA otra función de public es llamable por anonymous'
                         || coalesce(' — sobran: ' || s, ''));

  foreach f in array array['ronda_codigo(text)','ronda_id(text,boolean)','ronda_llave(text)',
                           'en_rango(numeric,numeric,numeric,text)',
                           'jugador_revisar(text,numeric,int,text)','cerrar_puertas()',
                           'entrar_jugador(text,text,text,text,numeric,int,text,text)',
                           'limpiar_rondas_viejas(int)','purgar_borradas(int,int)',
                           'borrar_ronda(text)','llave_nueva()'] loop
    perform _ok(not has_function_privilege('anonymous', f, 'execute')
            and not has_function_privilege('public', f, 'execute'),
       'ni anonymous ni public pueden llamar ' || f);
  end loop;

  --  pgcrypto, si está instalado: en `extensions`, sin `usage` para afuera.
  if exists (select 1 from pg_extension where extname = 'pgcrypto') then
    perform _ok((select extnamespace::regnamespace::text from pg_extension where extname = 'pgcrypto')
                = 'extensions', 'pgcrypto vive en el esquema extensions');
    perform _ok(to_regprocedure('public.crypt(text,text)') is null
            and to_regprocedure('public.gen_random_bytes(int)') is null,
       'y no quedó nada de pgcrypto en public');
    perform _ok(not has_schema_privilege('anonymous','extensions','usage')
            and not has_schema_privilege('public','extensions','usage'),
       'anonymous no tiene usage sobre extensions');
  else
    perform _ok(true, '(pgcrypto no está instalado: padron.sql no se corrió)');
  end if;

  --  Todas las security definer, con el search_path cerrado.
  select string_agg(p.proname, ', ') into s
    from pg_proc p
   where p.pronamespace = 'public'::regnamespace and p.prosecdef
     and not ('search_path=pg_catalog, public, pg_temp' = any(coalesce(p.proconfig, '{}')));
  perform _ok(s is null, 'todas las security definer tienen search_path = pg_catalog, public, pg_temp'
                         || coalesce(' — faltan: ' || s, ''));
end $$;

-- ---------- 11. de verdad, como la Data API ----------
--  `has_function_privilege` dice lo que dice el catálogo; esto lo prueba
--  llamando como `anonymous`. Cada bloque vuelve solo al rol de antes: el
--  error deshace el `set role`.
do $$
begin
  set role anonymous;
  perform ronda_estado('LIM002', null);
  reset role;
  perform _ok(true, 'como anonymous: ronda_estado anda');
exception when others then
  perform _ok(false, 'como anonymous: ronda_estado anda (' || sqlerrm || ')');
end $$;

do $$
begin
  set role anonymous;
  perform purgar_borradas(1, null);
  reset role;
  perform _ok(false, 'como anonymous: purgar_borradas rebota');
exception when insufficient_privilege then
  perform _ok(true, 'como anonymous: purgar_borradas rebota (42501)');
end $$;

do $$
begin
  set role anonymous;
  perform ronda_codigo('ABCDEF');
  reset role;
  perform _ok(false, 'como anonymous: los ayudantes de validación rebotan');
exception when insufficient_privilege then
  perform _ok(true, 'como anonymous: los ayudantes de validación rebotan (42501)');
end $$;

do $$
begin
  if not exists (select 1 from pg_extension where extname = 'pgcrypto') then
    perform _ok(true, '(sin pgcrypto: nada que probar como anonymous)');
    return;
  end if;
  begin
    set role anonymous;
    perform extensions.crypt('x', extensions.gen_salt('bf'));
    reset role;
    perform _ok(false, 'como anonymous: extensions.crypt rebota');
  exception when insufficient_privilege then
    perform _ok(true, 'como anonymous: extensions.crypt rebota (42501)');
  end;
  begin
    set role anonymous;
    perform extensions.gen_random_bytes(16);
    reset role;
    perform _ok(false, 'como anonymous: extensions.gen_random_bytes rebota');
  exception when insufficient_privilege then
    perform _ok(true, 'como anonymous: extensions.gen_random_bytes rebota (42501)');
  end;
end $$;

delete from rondas where codigo like 'LIM%' or codigo like 'CAP%' or codigo like 'OLD%'
                      or codigo like 'PUR%';

\pset tuples_only on
\pset format unaligned
\echo ''
select case when ok then '  ✓ ' else '  ✗ ' end || que from _r;
\echo ''
select count(*) filter (where ok) || ' de ' || count(*) || ' en verde'
       || case when count(*) filter (where not ok) > 0
               then '   ← ' || count(*) filter (where not ok) || ' EN ROJO' else '' end from _r;
\echo ''
