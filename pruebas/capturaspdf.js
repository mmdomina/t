/* Temporal: capturas de la v31 para el PDF de la comisión. Se borra. */
const { chromium } = require('playwright');
const APP = 'http://localhost:8000/index.html';
const hace = h => new Date(Date.now() - h * 3600e3).toISOString();
const HOY = (d => d.getFullYear() + '-' + String(d.getMonth()+1).padStart(2,'0') + '-' + String(d.getDate()).padStart(2,'0'))(new Date());
const CLUB = { cancha:{ abierta:true, nota:'Greens aireados el martes · juegan normal', por:'Chelo', desde: hace(2) },
  avisos:[{ id:1, ic:'🏆', titulo:'Copa del Club el sábado', detalle:'Inscripción abierta hasta el viernes en secretaría', por:'Daniel', creado: hace(5), socios:false, borrado_en:null },
          { id:2, ic:'⏱️', titulo:'Salidas escalonadas el domingo', detalle:'De 11:30 a 13:30, cada 10 minutos', por:'Félix', creado: hace(26), socios:false, borrado_en:null }] };
const SOCIO = { v:1, onboarded:true, tipo:'socio', tee:'mixta', vuelta:18, hole:1, indexFecha:HOY, playing:true,
  user:{ name:'Mauro Domina', ini:'MD', hcp:12.4, socio:'#1', club:'Trisquelia Golf Club', cat:'cab' },
  R:{ scores:{1:4,2:5,3:3}, putts:{1:2,2:2,3:1}, fw:{}, gir:{}, shots:{}, bunker:{}, penal:{} } };
const CRED = { llave:'k'.repeat(64), puesto:'Administración', persona:'Mauro', rol:'admin',
  permisos:['salidas','result','torneos','avisos','cancha','padron','cuotas','admin'] };
(async () => {
  const b = await chromium.launch({ executablePath: process.env.CHROME_PATH });
  async function tel(cred) {
    const ctx = await b.newContext({ viewport:{ width:390, height:844 }, deviceScaleFactor:2, isMobile:true, hasTouch:true,
      permissions:['geolocation'], geolocation:{ latitude:-35.65590, longitude:-63.78720, accuracy:4 } });
    const p = await ctx.newPage();
    p.on('pageerror', e => console.log('ERROR', e.message));
    await p.addInitScript(([s, c]) => { try { if (!localStorage.getItem('__s')) { localStorage.setItem('__s','1');
      localStorage.setItem('trisquelia_v1', s); if (c) localStorage.setItem('trisquelia_comision', c); } } catch (e) {} },
      [JSON.stringify(SOCIO), cred ? JSON.stringify(cred) : '']);
    await p.route('**/token/anonymous', r => r.fulfill({ status:200, contentType:'application/json',
      body: JSON.stringify({ token:'x.y.z', expires_at: Date.now()/1000 + 3600 }) }));
    await p.route('**/rpc/**', r => {
      const fn = r.request().url().split('/rpc/')[1].split('?')[0];
      if (fn === 'club_estado') return r.fulfill({ status:200, contentType:'application/json',
        body: JSON.stringify(Object.assign({}, CLUB, { ahora: new Date().toISOString() })) });
      r.fulfill({ status:200, contentType:'application/json', body:'{"ok":true}' });
    });
    return { ctx, p };
  }
  const foto = async (p, n, texto) => {
    await p.waitForTimeout(1500);
    if (texto) await p.evaluate(t => { const e = [...document.querySelectorAll('#screen *')].find(x => x.children.length === 0 && x.textContent.includes(t));
      if (e) e.scrollIntoView({ block:'start' }); }, texto);
    await p.waitForTimeout(500);
    const buf = await p.screenshot({ clip:{ x:0, y:0, width:390, height:595 } });
    console.log('IMG-' + n + ':' + buf.toString('base64'));
  };
  let t = await tel(null);
  await t.p.goto(APP, { waitUntil:'load' }); await t.p.waitForTimeout(2500);
  await t.p.evaluate(() => go('home')); await foto(t.p, 1);
  await t.p.evaluate(() => go('play')); await foto(t.p, 2);
  await t.p.evaluate(() => go('tarjeta')); await foto(t.p, 3);
  await t.p.evaluate(() => go('me')); await foto(t.p, 6, '¿Sos de la comisión?');
  await t.ctx.close();
  for (const [n, ir, texto] of [[5, 'dash', null], [4, 'dash', '¿La cancha está abierta?'], [7, 'socios', null], [8, 'torneo', null]]) {
    t = await tel(CRED);
    await t.p.goto(APP + '?ir=' + ir, { waitUntil:'load' }); await t.p.waitForTimeout(2000);
    await foto(t.p, n, texto);
    await t.ctx.close();
  }
  await b.close();
})().catch(e => console.log('FALLA', e.message));
