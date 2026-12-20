/* v30 · El cartel de "No se pudo conectar" dice el motivo. npm install jsdom@24 y node pruebas/v30fallatest.js */
const { JSDOM, VirtualConsole } = require('jsdom');
const fs = require('fs');
const html = fs.readFileSync(process.argv[2] || require('path').join(__dirname, '..', 'index.html'), 'utf8');
let modo = 'red';
const errores = [], vc = new VirtualConsole();
vc.on('jsdomError', e => errores.push(String(e.message || e)));
const dom = new JSDOM(html, { url: 'https://mmdomina.github.io/t/', runScripts: 'dangerously', pretendToBeVisual: true, virtualConsole: vc,
  beforeParse(w){
    w.fetch = async (url) => {
      if(/token\/anonymous/.test(url)){
        if(modo==='token') return {ok:false,status:503,json:async()=>({})};
        return {ok:true,status:200,json:async()=>({token:'t',expires_at:Date.now()/1000+3600})};
      }
      if(/rpc\/ronda_abrir/.test(url)){
        if(modo==='red') throw new w.TypeError('Failed to fetch');
        if(modo==='404') return {ok:false,status:404,json:async()=>({message:'Could not find the function public.ronda_abrir in the schema cache'})};
        if(modo==='ok') return {ok:true,status:200,json:async()=>({ronda:{codigo:'X'},jugadores:[],anotaciones:[],llave:'a'.repeat(64),ahora:new Date().toISOString()})};
      }
      return {ok:true,status:200,json:async()=>({})};
    };
    w.matchMedia = w.matchMedia || (() => ({ matches:false, addListener(){}, removeListener(){}, addEventListener(){}, removeEventListener(){} }));
    w.scrollTo = () => {};
  } });
const w = dom.window, E = c => w.eval(c);
const ok = (c, m) => { console.log((c ? 'OK   ' : 'FALLA') + ' ' + m); if(!c) process.exitCode = 1; };
(async () => {
  await new Promise(r => setTimeout(r, 300));
  E(`window.__t=[]; toast = m => window.__t.push(m); S.user.name='Mau'; S.user.ini='MD'; S.user.hcp=13;`);
  for(const [m, re] of [['red',/sin conexión con el servidor/],['token',/permiso del servidor \(token 503\)/],['404',/servidor 404: Could not find/],['ok',/Estás en la ronda/]]){
    modo = m; E('RONDA=null; window.__t=[]; TOKEN=null'); await E('crearRonda()');
    const t = E('window.__t.join(" | ")');
    ok(re.test(t), `${m}: "${t}"`);
    if(m!=='ok') ok(re.test(E('NUBE_ESTADO.error')) || m==='ok', `${m}: el diagnóstico guarda el motivo`);
  }
  ok(errores.length===0, 'sin errores ' + errores.slice(0,2).join('|'));
  w.close();
})();
