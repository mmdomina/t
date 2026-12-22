/* Temporal: capturas de la v31 para mostrarle a Mau. Se borra. */
const { chromium, devices } = require('playwright');
const HOY = (d => d.getFullYear() + '-' + String(d.getMonth()+1).padStart(2,'0') + '-' + String(d.getDate()).padStart(2,'0'))(new Date());
(async () => {
  const b = await chromium.launch(process.env.CHROME_PATH ? { executablePath: process.env.CHROME_PATH } : {});
  const ctx = await b.newContext({ ...devices['Pixel 7'], permissions: ['geolocation'],
    geolocation: { latitude: -35.65395, longitude: -63.78845, accuracy: 4 } });
  const p = await ctx.newPage();
  p.on('pageerror', e => console.log('ERROR', e.message));
  await p.addInitScript(HOY => {
    try { localStorage.setItem('trisquelia_v1', JSON.stringify({ v: 1, onboarded: true, tipo: 'socio',
      tee: 'mixta', vuelta: 18, hole: 1, indexFecha: HOY, playing: true,
      user: { name: 'Mauro Domina', ini: 'MD', hcp: 7.4, socio: '#1', club: 'Trisquelia Golf Club', cat: 'cab' } })); } catch (e) {}
  }, HOY);
  await p.goto('http://localhost:8000/', { waitUntil: 'load' });
  await p.waitForTimeout(1500);
  const foto = async n => { await p.waitForTimeout(900); const buf = await p.screenshot({ scale: 'css' });
    console.log('IMG-' + n + ':' + buf.toString('base64')); };
  await p.evaluate(() => { R.scores[1] = 4; R.putts[1] = 2; S.hole = 2; go('play'); });
  await foto('jugando');
  await p.evaluate(() => { abrirCierre(2); fijar('sc', 4); fijar('putts', 2); });
  await foto('anotar');
  await p.evaluate(() => { S.cerrando = false; Object.assign(R.scores, {2:3,3:6,4:3,5:5,6:6}); S.hole = 7; go('play'); abrirHoja('tarjeta'); });
  await foto('tarjeta');
  await p.evaluate(() => { cerrarHoja(); go('home'); });
  await foto('inicio');
  await b.close();
})().catch(e => console.log('FALLA', e.message));
