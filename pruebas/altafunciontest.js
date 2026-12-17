/* v29 · EL ALTA DE PUNTA A PUNTA, sin mandar nada a nadie.
   Junta las tres piezas contra un Postgres LOCAL: la Function del alta
   (alta-funcion/index.mjs, con un cartero de mentira en vez de Brevo), las
   funciones de padron.sql y la app (index.html en jsdom).

   Cómo correrlo:
     createdb t
     psql -d t -f esquema.sql -f club.sql -f padron.sql -f seguridad-v28.sql
     psql -d t -f alta-funcion/rol.sql
     npm install jsdom@24 pg@8
     PGHOST=... PGPORT=... PGUSER=postgres PGDATABASE=t node pruebas/altafunciontest.js

   El Postgres de prueba tiene que dejar entrar sin clave (trust) a
   `postgres` y a `alta_funcion`. Los datos son inventados: DNI 70000xxx y
   mails en ejemplo.test, como en altatest.sql. */
const path = require('path'), fs = require('fs');
const { Pool } = require('pg');
const { JSDOM, VirtualConsole } = require('jsdom');

const ORIGEN = 'https://mmdomina.github.io';
const URL_ALTA = 'https://alta.prueba.invalid/';
const ok = (c, m) => { console.log((c ? 'OK   ' : 'FALLA') + ' ' + m); if(!c) process.exitCode = 1; };
const espera = ms => new Promise(r => setTimeout(r, ms));

const admin = new Pool({ max: 2 });
const comoFuncion = new Pool({ max: 2, user: 'alta_funcion' });

/* La Data API corre todo como `anonymous`: acá lo mismo, rol por rol. */
async function rpcComoAnonimo(fn, args){
  if(!/^[a-z_]+$/.test(fn)) throw new Error('fn rara');
  const c = await admin.connect();
  try{
    await c.query('set role anonymous');
    const ks = Object.keys(args || {});
    const q = `select to_json(${fn}(${ks.map((k, i) => `${k} => $${i + 1}`).join(', ')})) as r`;
    const { rows } = await c.query(q, ks.map(k => args[k]));
    return rows[0].r;
  }finally{ await c.query('reset role').catch(()=>{}); c.release(); }
}

(async () => {
  const { crearManejador, armarMail } = await import(path.join(__dirname, '..', 'alta-funcion', 'index.mjs'));

  // ---------- terreno ----------
  await admin.query(`delete from cuentas where dni like '70000%'; delete from codigos where dni like '70000%';
                     delete from padron where dni like '70000%'; delete from pedidos;`);
  await admin.query(`select padron_cargar('70000101','Prueba','Juan','juan@ejemplo.test',null,false,'21'),
                            padron_cargar('70000102','Prueba','Sólo Tel',null,'2302400001',false,'22'),
                            padron_cargar('70000103','Prueba','Sin Nada',null,null,false,'23'),
                            padron_cargar('70000104','Prueba','Ana','ana@ejemplo.test',null,false,'24')`);

  const buzon = [];
  let brevoAnda = true;
  let consultas = 0;
  const manejar = crearManejador({
    consultar: async dni => { consultas++; const { rows } = await comoFuncion.query('select codigo_pedir($1) as r', [dni]); return rows[0].r; },
    mandarMail: async (para, codigo) => { if(!brevoAnda) return false; buzon.push({ para, codigo }); return true; },
    origen: ORIGEN
  });
  const pedir = (cuerpo, { origen = ORIGEN, metodo = 'POST', tipo = 'application/json' } = {}) =>
    manejar(new Request(URL_ALTA, { method: metodo, headers: { origin: origen, 'content-type': tipo },
                                     body: metodo === 'POST' ? cuerpo : undefined }));

  // ---------- 1. la Function sola ----------
  let r = await manejar(new Request(URL_ALTA, { method: 'OPTIONS', headers: { origin: ORIGEN } }));
  ok(r.status === 204 && r.headers.get('access-control-allow-origin') === ORIGEN, 'el navegador de la app puede preguntar (CORS)');
  r = await manejar(new Request(URL_ALTA, { method: 'OPTIONS', headers: { origin: 'https://otra.invalid' } }));
  ok(r.status === 403, 'otra página no');
  r = await pedir('{"dni":"70000101"}', { origen: 'https://otra.invalid' });
  ok(r.status === 403 && buzon.length === 0, 'un pedido desde otra página rebota y no manda nada');
  r = await pedir(null, { metodo: 'GET' });
  ok(r.status === 405, 'GET no');
  r = await pedir('{"dni":"70000101"}', { tipo: 'text/plain' });
  ok(r.status === 415, 'sin JSON no');
  r = await pedir('{dni');
  ok(r.status === 400, 'JSON roto no');
  r = await pedir(JSON.stringify({ dni: '70000101', x: 'a'.repeat(2000) }));
  ok(r.status === 413, 'un cuerpo gigante no');
  const antes = consultas;
  r = await pedir('{"dni":"123"}');
  ok((await r.json()).estado === 'nopadron' && consultas === antes, 'un DNI imposible ni llega a la base');

  r = await pedir('{"dni":"70.000.999"}');
  ok((await r.json()).estado === 'nopadron', 'un DNI que no está: nopadron');

  r = await pedir('{"dni":"70.000.101"}');
  let b = await r.json();
  ok(r.status === 200 && b.estado === 'codigo', 'un socio con mail: código');
  ok(Object.keys(b).sort().join() === 'estado,pista', 'al teléfono vuelven sólo estado y pista: ' + JSON.stringify(b));
  ok(!/\d{6}/.test(JSON.stringify(b)) && !/juan@/.test(JSON.stringify(b)), 'ni el código ni el mail entero');
  ok(buzon.length === 1 && buzon[0].para === 'juan@ejemplo.test' && /^\d{6}$/.test(buzon[0].codigo),
     'el mail va al que tiene el club, con seis dígitos');
  ok(r.headers.get('access-control-allow-origin') === ORIGEN && r.headers.get('cache-control') === 'no-store', 'cabeceras de la respuesta');
  const m = armarMail(buzon[0].codigo);
  ok(m.asunto.includes(buzon[0].codigo) && !/https?:/.test(m.texto + m.html), 'el mail lleva el código y ningún link');

  r = await pedir('{"dni":"70000102"}');
  ok((await r.json()).estado === 'sincontacto' && buzon.length === 1, 'sólo teléfono: sincontacto, sin SMS ni mail');
  r = await pedir('{"dni":"70000103"}');
  ok((await r.json()).estado === 'sincontacto', 'sin contacto: sincontacto');

  brevoAnda = false;
  r = await pedir('{"dni":"70000104"}');
  ok(r.status === 502 && (await r.json()).estado === 'error', 'si Brevo falla, el teléfono se entera');
  brevoAnda = true;

  // ---------- 2. lo que puede y no puede el rol de la Function ----------
  const prohibido = async (q, m) => {
    let paso = false; try{ await comoFuncion.query(q); paso = true; }catch(_){}
    ok(!paso, m);
  };
  await prohibido('select * from padron', 'alta_funcion NO lee el padrón');
  await prohibido('select * from cuentas', 'alta_funcion NO lee las cuentas');
  await prohibido(`select padron_cargar('70000109','a','b',null,null,false,null)`, 'alta_funcion NO carga el padrón');
  await prohibido(`select codigo_verificar('70000101','000000')`, 'alta_funcion NO verifica códigos');
  await prohibido(`select entrar('70000101','x')`, 'alta_funcion NO entra como nadie');
  await prohibido(`select borrar_ronda('ABCDEF')`, 'alta_funcion NO borra rondas');
  const sup = await admin.query(`select pg_has_role('alta_funcion','anonymous','member') a,
     exists(select 1 from pg_roles where rolname='alta_funcion' and (rolsuper or rolcreaterole or rolcreatedb or rolbypassrls)) b`);
  ok(!sup.rows[0].a && !sup.rows[0].b, 'alta_funcion no tiene poderes de más');

  // ---------- 3. la app, de punta a punta ----------
  await admin.query(`delete from codigos where dni like '70000%'; delete from pedidos;`);
  buzon.length = 0;
  let html = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
  ok(/const ALTA = \{ url: '' \};/.test(html), 'tal como se sube, el alta sigue en modo prueba (sin dirección)');
  html = html.replace(`const ALTA = { url: '' };`, `const ALTA = { url: '${URL_ALTA}' };`);
  const errores = [], vc = new VirtualConsole();
  vc.on('jsdomError', e => errores.push(String(e.message || e)));
  const dom = new JSDOM(html, { url: 'https://mmdomina.github.io/t/', runScripts: 'dangerously', pretendToBeVisual: true, virtualConsole: vc,
    beforeParse(w){
      w.matchMedia = w.matchMedia || (() => ({ matches: false, addListener(){}, removeListener(){}, addEventListener(){}, removeEventListener(){} }));
      w.scrollTo = () => {};
      w.fetch = async (url, opt) => {
        url = String(url);
        if(url === URL_ALTA){
          const res = await manejar(new Request(url, { method: opt.method, headers: { ...opt.headers, origin: ORIGEN }, body: opt.body }));
          const t = await res.text();
          return { ok: res.ok, status: res.status, json: async () => JSON.parse(t) };
        }
        const fn = url.split('/rpc/')[1];
        if(!fn) return { ok: true, status: 200, json: async () => ({ token: 't', expires_at: Date.now() / 1000 + 3600 }) };
        const body = await rpcComoAnonimo(fn, JSON.parse(opt.body));
        return { ok: true, status: 200, json: async () => body };
      };
    } });
  const w = dom.window, E = c => w.eval(c);
  const toast = () => w.document.getElementById('toast').textContent;
  const pantalla = () => E('vOnboard()');
  await espera(300);
  ok(errores.length === 0, 'la app carga sin errores ' + errores.slice(0, 2).join(' | '));
  ok(E('ALTA_DE_PRUEBA') === false, 'con la dirección puesta, el alta es de verdad');

  E(`S.onboarded=false; S.tipo='socio'; S.onb=2; S.dni='70000101'; render();`);
  await E('buscarPadron()');
  ok(E('S.padronEstado') === 'codigo' && buzon.length === 1, 'pedir el código desde la app: ' + toast());
  ok(/•/.test(toast()) && !/juan@/.test(toast()), 'el aviso muestra el mail tapado');
  const html2 = pantalla();
  ok(/Vence en 10 minutos/.test(html2) && !/Hoy no se manda nada/.test(html2), 'la pantalla del código ya no dice que es de prueba');

  E(`S.codigo='000000'`);
  if(buzon[0].codigo === '000000') E(`S.codigo='111111'`);
  await E('verificarCodigo()');
  ok(E('S.padronEstado') === 'codigo' && /no sirve/.test(toast()), 'un código equivocado no pasa');
  E(`S.codigo='${buzon[0].codigo}'`);
  await E('verificarCodigo()');
  ok(E('S.padronEstado') === 'verificado' && E('typeof TICKET') === 'string', 'el código correcto da el ticket');
  ok(/El código es correcto/.test(pantalla()), 'y la pantalla lo dice');

  E(`S.onb=3; render();`);
  const p3 = pantalla();
  ok(!/nombre@correo\.com/.test(p3) && !/Entrar con código, sin clave/.test(p3) && /Entrás con tu DNI/.test(p3),
     'paso 3: sin mail ni "sin clave", entrás con DNI y clave');
  E(`evalClave('mipaloesundriver')`);
  await E('crearCuenta()');
  ok(E('S.onb') === 4 && E('S.user.name') === 'Juan Prueba', 'cuenta creada, con el nombre del padrón: ' + E('S.user.name'));
  ok(E('S.user.socio') === '21' && E('S.email') === 'juan@ejemplo.test', 'y el número de socio y el mail del club');
  const cu = JSON.parse(w.localStorage.getItem('trisquelia_cuenta') || 'null');
  ok(cu && cu.dni === '70000101' && /^[0-9a-f]{64}$/.test(cu.llave), 'el teléfono guarda DNI y llave');
  E('guardarTodo()');
  const todo = Object.keys(w.localStorage).map(k => w.localStorage.getItem(k)).join('\n');
  ok(!todo.includes('mipaloesundriver') && E('CLAVE_TXT') === '' && E('TICKET') === null, 'la clave no queda guardada en ningún lado');
  const enBase = await admin.query(`select clave_hash from cuentas where dni='70000101'`);
  ok(enBase.rows.length === 1 && enBase.rows[0].clave_hash.startsWith('$2'), 'en la base, la clave está hasheada');

  // otra vez el mismo DNI: ya tiene cuenta, se entra con la clave
  w.localStorage.clear();
  E(`CUENTA=null; S.onboarded=false; S.user.name=''; S.onb=2; reiniciarBusqueda(); S.dni='70000101';`);
  await E('buscarPadron()');
  ok(E('S.padronEstado') === 'usado' && /type="password"/.test(pantalla()), 'el DNI con cuenta pide la clave');
  E(`CLAVE_TXT='otraclavecualquiera'`);
  await E('entrarSocio()');
  ok(!E('S.onboarded') && /No coinciden/.test(toast()), 'una clave equivocada no entra');
  E(`CLAVE_TXT='mipaloesundriver'`);
  await E('entrarSocio()');
  ok(E('S.onboarded') === true && E('S.user.name') === 'Juan Prueba' && JSON.parse(w.localStorage.getItem('trisquelia_cuenta')).dni === '70000101',
     'con la clave correcta entra y queda la cuenta en el teléfono');

  // reenviar después del límite: no le dice "no figurás" al que ya recibió un código
  E(`S.onboarded=false; S.onb=2; reiniciarBusqueda(); S.dni='70000104';`);
  await E('buscarPadron()');
  ok(E('S.padronEstado') === 'codigo', 'Ana pide su código');
  await E('reenviarCodigo()'); await E('reenviarCodigo()'); await E('reenviarCodigo()');
  ok(E('S.padronEstado') === 'codigo' && /esperá un rato/.test(toast()), 'pasado el límite, reenviar dice que espere: ' + toast());

  // si la Function no responde
  const fetchViejo = w.fetch;
  w.fetch = async () => { throw new TypeError('Failed to fetch'); };
  E(`S.onb=2; reiniciarBusqueda(); S.dni='70000101';`);
  await E('buscarPadron()');
  ok(E('S.padronEstado') === null && /No pudimos pedir el código/.test(toast()) && E('S.buscando') === false, 'sin señal avisa y no se traba');
  w.fetch = fetchViejo;

  await admin.query(`delete from cuentas where dni like '70000%'; delete from codigos where dni like '70000%';
                     delete from padron where dni like '70000%'; delete from pedidos;`);
  await admin.end(); await comoFuncion.end();
  dom.window.close();
})().catch(e => { console.log('FALLA ' + (e.stack || e)); process.exitCode = 1; admin.end(); comoFuncion.end(); });
