/* v29 · Sin la dirección de la Function, el alta tiene que seguir siendo la
   maqueta de siempre: mismas pantallas, nada sale del teléfono.
   npm install jsdom@24  y después  node pruebas/altamaquetatest.js */
const { JSDOM, VirtualConsole } = require('jsdom');
const fs = require('fs'), path = require('path');
const html = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
const errores = [], vc = new VirtualConsole(), salidas = [];
vc.on('jsdomError', e => errores.push(String(e.message || e)));
const dom = new JSDOM(html, { url: 'https://prueba.invalid/t/', runScripts: 'dangerously', pretendToBeVisual: true, virtualConsole: vc,
  beforeParse(w){
    w.fetch = async (url) => { salidas.push(String(url)); throw new TypeError('sin red'); };
    w.matchMedia = w.matchMedia || (() => ({ matches: false, addListener(){}, removeListener(){}, addEventListener(){}, removeEventListener(){} }));
    w.scrollTo = () => {};
  } });
const w = dom.window, E = c => w.eval(c);
const ok = (c, m) => { console.log((c ? 'OK   ' : 'FALLA') + ' ' + m); if(!c) process.exitCode = 1; };
(async () => {
  await new Promise(r => setTimeout(r, 300));
  ok(errores.length === 0, 'carga sin errores ' + errores.slice(0, 2).join(' | '));
  ok(E('ALTA_DE_PRUEBA') === true && E('ALTA.url') === '', 'sin dirección, el alta está en modo prueba');
  salidas.length = 0;
  E(`S.onboarded=false; S.tipo='socio'; S.onb=2; S.dni='70000111';`);
  await E('buscarPadron()');
  ok(E('S.padronEstado') === 'codigo' && /Así se vería/.test(E('vOnboard()')), 'buscar muestra la maqueta del código');
  ok(!salidas.some(u => !/neonauth|rest\/v1/.test(u)), 'y no le pide nada a ninguna Function');
  E(`S.codigo='123456'`); E('verificarCodigo()');
  ok(E('S.padronEstado') === 'verificado' && /Modo prueba/.test(E('vOnboard()')), 'verificar sigue en modo prueba');
  for(const est of ['usado', 'sincontacto', 'nopadron']){
    E(`S.padronEstado='${est}'; S.hallado={dni:'70000111', cuenta:'x@ejemplo.test', n:null}`);
    let v = ''; try{ v = E('vOnboard()'); }catch(e){ v = 'ERROR ' + e.message; }
    ok(!/^ERROR/.test(v) && v.length > 200, `la pantalla "${est}" se dibuja`);
  }
  E(`S.padronEstado=null; S.hallado=null; S.onb=3; render()`);
  const p3 = E('vOnboard()');
  ok(/nombre@correo\.com/.test(p3) && /Entrar con código, sin clave/.test(p3), 'paso 3 de la maqueta: con mail y "sin clave"');
  E(`evalClave('mipaloesundriver')`);
  ok(E('CLAVE_TXT') === '', 'en modo prueba la clave ni siquiera se guarda en memoria');
  dom.window.close();
})();
