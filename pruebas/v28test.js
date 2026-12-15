/* v28 · Para correrlo sin navegador:  npm install jsdom@24  y después  node pruebas/v28test.js
   No abre ninguna conexión: el servidor está simulado adentro. Prueba lo nuevo de la v28:
   elegir a quién marcás en cualquier hoyo, completar hoyos jugados, el "marcarlo" por
   posición, los datos del servidor saneados, la cola que no se traba, Torneo con 9/18 y
   salida, los avisos de dos renglones, las yardas lejos de la cancha y el inicio. (21 ✓) */
const {JSDOM, VirtualConsole} = require('jsdom');
const fs = require('fs');
const html = fs.readFileSync(require('path').join(__dirname, '..', 'index.html'),'utf8');
const errores = [];
const vc = new VirtualConsole();
vc.on('jsdomError', e => errores.push('jsdomError: '+(e.message||e)));
vc.on('error', e => errores.push('console.error: '+e));
const llamadas = [];
let respuesta = (fn,args)=>({status:200, body:{}});
const dom = new JSDOM(html, {url:'https://prueba.invalid/t/', runScripts:'dangerously', pretendToBeVisual:true, virtualConsole:vc,
  beforeParse(w){
    w.fetch = async (url, opt) => { const fn = String(url).split('/rpc/')[1]; const args = opt && opt.body ? JSON.parse(opt.body):null;
      llamadas.push({url:String(url), fn, args}); if(!fn) return {ok:true,status:200,json:async()=>({token:'t',expires_at:Date.now()/1000+3600})}; const r = respuesta(fn,args);
      return {ok:r.status<300, status:r.status, json: async()=>r.body, text: async()=>JSON.stringify(r.body)}; };
    w.confirm = () => w.__confirmar !== false;
    w.matchMedia = w.matchMedia || (()=>({matches:false, addListener(){}, removeListener(){}, addEventListener(){}, removeEventListener(){}}));
    w.scrollTo = ()=>{};
  }});
const w = dom.window; const E = c => w.eval(c);
const ok = (c, m) => { console.log((c?'OK   ':'FALLA')+' '+m); if(!c) process.exitCode=1; };
(async()=>{
  await new Promise(r=>setTimeout(r,300));
  ok(errores.length===0, 'carga sin errores '+errores.slice(0,3).join(' | '));
  // 1. jugadores sanos
  const js = E(`jugadoresSanos([{id:"x');alert(1);//-ABCDEF",nombre:'malo'},{id:'dabc123-ABCDEF',nombre:'Ana',iniciales:'AN',hcp_cancha:'12',raro:'<img>'},{id:'dzz9-ABCDEF',nombre:'Beto',marca_a:'dabc123-ABCDEF'}])`);
  ok(js.length===2 && js[0].hcp_cancha===12 && js[0].raro===undefined && js[1].marca_a==='dabc123-ABCDEF', 'jugadoresSanos filtra ids raros y campos desconocidos');
  // armar ronda falsa
  E(`S.torneo = true;
     RONDA = {codigo:'ABCDEF', yo:'dyo1-ABCDEF', llave:'0'.repeat(64), jugadores:jugadoresSanos([
       {id:'dyo1-ABCDEF',nombre:'Yo'},{id:'dabc123-ABCDEF',nombre:'Ana'},{id:'dzz9-ABCDEF',nombre:'Beto'}]), anot:{}, cola:[], desde:null, marcoA:null};`);
  const tg = E('tarjetaGrupo()');
  ok(!/elegirAQuienMarco\('/.test(tg) && /elegirAQuienMarcoN\(1\)/.test(tg), 'tarjetaGrupo usa la posición, no el id');
  // 2. marcar a mitad de vuelta
  E(`R.scores[1]=4; R.scores[2]=5; R.scores[3]=3;`);
  let b = E('bloqueMarcar()');
  ok(/A quién le llevás la tarjeta/.test(b) && /elegirAQuienMarcoN\(2\)/.test(b) && !/completarOtro/.test(b), 'Grupo muestra a quién marcar, sin hoyos todavía');
  E('elegirAQuienMarcoN(1)');
  ok(E('RONDA.marcoA')==='dabc123-ABCDEF', 'elegir en medio de la vuelta');
  b = E('bloqueMarcar()');
  ok(/Te faltan 3/.test(b) && /completarOtro\(1,5\)/.test(b), 'muestra los 3 hoyos jugados para completar');
  respuesta = (fn)=>({status:200, body:{}});
  E('completarOtro(1,5); completarOtro(2,6)');
  await new Promise(r=>setTimeout(r,200));
  ok(E('OTRO[1]')===5 && E('OTRO[2]')===6, 'completa hoyos de la otra tarjeta');
  const env = llamadas.filter(l=>l.fn==='anotar' && l.args.p_de==='dabc123-ABCDEF').map(l=>l.args.p_hoyo);
  ok(env.includes(1) && env.includes(2), 'manda al servidor los hoyos completados ('+env+')');
  ok(/Te falta 1\s/.test(E('bloqueMarcar()')), 'queda 1 hoyo por completar');
  // 3. cambiar de jugador con hoyos anotados
  w.__confirmar = false; E('elegirAQuienMarcoN(2)');
  ok(E('RONDA.marcoA')==='dabc123-ABCDEF' && E('OTRO[1]')===5, 'si dice que no, no cambia nada');
  w.__confirmar = true; E('elegirAQuienMarcoN(2)');
  ok(E('RONDA.marcoA')==='dzz9-ABCDEF' && E('Object.keys(OTRO).length')===0, 'si confirma, cambia y limpia la tarjeta vieja');
  E(`elegirAQuienMarco("x');alert(1);//-ABCDEF")`);
  ok(E('RONDA.marcoA')==='dzz9-ABCDEF', 'un id con forma rara no se acepta');
  // 4. la cola no se traba con un 400
  await new Promise(r=>setTimeout(r,200));
  llamadas.length = 0;
  respuesta = (fn,args)=> (args && args.p_hoyo===7) ? {status:400, body:{message:'dato fuera de rango'}} : {status:200, body:{}};
  E(`RONDA.cola = []; NUBE_ESTADO.mandando = 0;
     RONDA.cola.push({fn:'anotar', args:{p_codigo:'ABCDEF',p_llave:RONDA.llave,p_por:RONDA.yo,p_de:RONDA.yo,p_hoyo:7,p_golpes:4}, clave:'a7', t:1});
     RONDA.cola.push({fn:'anotar', args:{p_codigo:'ABCDEF',p_llave:RONDA.llave,p_por:RONDA.yo,p_de:RONDA.yo,p_hoyo:8,p_golpes:4}, clave:'a8', t:2});`);
  await E('vaciarCola()');
  ok(E('RONDA.cola.length')===0 && llamadas.some(l=>l.args && l.args.p_hoyo===8), 'un 400 se descarta y lo de atrás se manda igual');
  ok(/no aceptó/.test(w.document.getElementById('toast').textContent), 'y avisa: '+w.document.getElementById('toast').textContent);
  // sin señal sí se reintenta
  respuesta = ()=>{ throw new Error('sin red'); };
  w.fetch = async()=>{ throw new TypeError('Failed to fetch'); };
  E(`RONDA.cola.push({fn:'anotar', args:{p_codigo:'ABCDEF',p_llave:RONDA.llave,p_por:RONDA.yo,p_de:RONDA.yo,p_hoyo:9,p_golpes:4}, clave:'a9', t:3}); NUBE_ESTADO.mandando=0;`);
  await E('vaciarCola()');
  ok(E('RONDA.cola.length')===1, 'sin señal queda en la cola para reintentar');
  // 5. absorber limpia lo que llega
  E(`absorber({jugadores:[{id:'dyo1-ABCDEF',nombre:'Yo',marca_a:'dabc123-ABCDEF'},{id:'<b>-ABCDEF',nombre:'x'}], anotaciones:[{de:'dabc123-ABCDEF',por:'dzz9-ABCDEF',hoyo:99,golpes:4},{de:'dabc123-ABCDEF',por:'dzz9-ABCDEF',hoyo:2,golpes:4}]})`);
  ok(E('RONDA.jugadores.length')===1 && E('Object.keys(RONDA.anot).length')===1, 'absorber descarta jugadores y anotaciones sin forma');
  // 6. torneo con recorrido y salida
  E(`RONDA=null; S.torneo=true;`);
  const arr = E('vArranque()');
  ok((arr.match(/>Recorrido</g)||[]).length===1 && /setVuelta\(18\)/.test(arr) && /setTee\(/.test(arr), 'Torneo deja elegir 9/18 y salida');
  E('S.torneo=false'); ok(/setVuelta\(9\)/.test(E('vArranque()')), 'Práctica sigue igual');
  // 7. toast largo
  E(`toast('Un aviso largo de verdad que antes se cortaba en una sola línea y no se llegaba a leer')`);
  const css = [...w.document.styleSheets].map(ss=>[...ss.cssRules].map(r=>r.cssText).join('\n')).join('\n');
  ok(/\.toast[^}]*white-space: normal/.test(css), 'el aviso puede tener dos renglones');
  // 8. gps lejos
  const g = E(`(function(){ POS = {lat:-34.6, lon:-58.4, acc:8}; POS_T = Date.now(); return gps(1); })()`);
  ok(g.lejos && g.mid != null && /tarjeta/.test(E('textoUnidad')(g)), 'lejos de la cancha: yardas de la tarjeta ('+g.mid+') · '+E('textoUnidad')(g));
  // 9. onboarding
  E(`S.onboarded=false; S.onb=0;`); const ob = E('pedirInstalarPrimero()') ? html : E('vOnboard()');
  ok(/onclick="skipOnb\(\)">Empezar</.test(ob) && /Alta de socio/.test(ob), 'onboarding: Empezar primero, alta como secundaria');
  console.log('errores al final:', errores.slice(0,5));
  process.exit();
})().catch(e=>{console.log('EXCEPCION', e); process.exit(1);});
