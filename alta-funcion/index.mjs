/* ============================================================
   TRISQUELIA · LA FUNCTION DEL ALTA (Neon Functions)
   ============================================================
   Es la única puerta entre el teléfono y `codigo_pedir()`.

   El teléfono manda {dni}. Acá se llama a `codigo_pedir` con una conexión
   propia (el rol `alta_funcion`, que puede llamar a esa función y a nada
   más), y si hay código se manda por mail con Brevo AL MAIL QUE EL CLUB YA
   TENÍA. Al teléfono vuelve solamente {estado, pista}: nunca el código,
   nunca el mail entero, nunca el teléfono.

   Lo que necesita, como variables de entorno de la Function:
     ALTA_DATABASE_URL  conexión con el rol alta_funcion (ver rol.sql)
     BREVO_API_KEY      la clave de la API de Brevo
     MAIL_DESDE         el remitente verificado en Brevo
     MAIL_NOMBRE        opcional, el nombre que se ve (Club Trisquelia)
     ORIGEN_PERMITIDO   opcional, https://mmdomina.github.io por defecto

   NO usa DATABASE_URL, que Neon pone sola: ésa es la del dueño de la base y
   puede todo. Si falta ALTA_DATABASE_URL la Function no arranca a medias:
   contesta error y no toca nada.

   Qué NO hace, a propósito:
   · no escribe en el log ni el DNI, ni el mail, ni el código. Sólo el estado.
   · no manda SMS: la comisión eligió DNI y mail. Un socio que sólo tiene
     teléfono cargado sale como "sincontacto" y lo habilita alguien del club.
   · no lleva la cuenta de cuántos pidieron: eso lo hace la base
     (3 por hora por DNI, 60 por hora en total), donde no se puede saltear.
   ============================================================ */

const ORIGEN_DEFECTO = 'https://mmdomina.github.io';
const MAX_CUERPO = 1024;

/* El mail que llega. Texto llano y HTML mínimo, sin links: un mail de código
   con un botón "entrá acá" es exactamente lo que imita el phishing. */
export function armarMail(codigo, nombreClub){
  const club = nombreClub || 'Club Trisquelia';
  const asunto = `${codigo} es tu código para la app de ${club}`;
  const texto =
`Tu código para darte de alta en la app de ${club} es:

${codigo}

Vence en 10 minutos y sirve una sola vez.

Si no lo pediste vos, no hagas nada: sin el código nadie puede crear la cuenta.
No respondas este mail.`;
  const html =
`<div style="font-family:system-ui,sans-serif;font-size:15px;color:#1b2a1f">
<p>Tu código para darte de alta en la app de ${club} es:</p>
<p style="font-size:28px;font-weight:800;letter-spacing:.3em">${codigo}</p>
<p>Vence en 10 minutos y sirve una sola vez.</p>
<p style="color:#5b6b60;font-size:13px">Si no lo pediste vos, no hagas nada: sin el código nadie puede crear la cuenta. No respondas este mail.</p>
</div>`;
  return { asunto, texto, html };
}

/* Manda el mail por la API transaccional de Brevo. Devuelve true o false;
   el motivo de un fallo va al log sin datos de la persona. */
export async function mandarConBrevo(env, para, codigo){
  const m = armarMail(codigo, env.MAIL_NOMBRE);
  const r = await fetch('https://api.brevo.com/v3/smtp/email', {
    method: 'POST',
    headers: { 'api-key': env.BREVO_API_KEY, 'content-type': 'application/json',
               'accept': 'application/json' },
    body: JSON.stringify({
      sender: { email: env.MAIL_DESDE, name: env.MAIL_NOMBRE || 'Club Trisquelia' },
      to: [{ email: para }],
      subject: m.asunto, textContent: m.texto, htmlContent: m.html,
      tags: ['alta']
    })
  });
  if(!r.ok) console.error('brevo', r.status);
  return r.ok;
}

/* El manejador se arma con sus dos dependencias de afuera —la consulta a la
   base y el envío del mail— para poder probarlo con una base local y un
   cartero de mentira, sin mandar nada a nadie. */
export function crearManejador({ consultar, mandarMail, origen }){
  const permitido = origen || ORIGEN_DEFECTO;
  const cabeceras = (o) => ({
    'content-type': 'application/json; charset=utf-8',
    'cache-control': 'no-store',
    'x-content-type-options': 'nosniff',
    ...(o === permitido ? { 'access-control-allow-origin': permitido, 'vary': 'Origin' } : {})
  });
  const responder = (o, status, cuerpo) =>
    new Response(JSON.stringify(cuerpo), { status, headers: cabeceras(o) });

  return async function fetch(request){
    const o = request.headers.get('origin') || '';

    if(request.method === 'OPTIONS'){
      if(o !== permitido) return new Response(null, { status: 403 });
      return new Response(null, { status: 204, headers: {
        'access-control-allow-origin': permitido,
        'access-control-allow-methods': 'POST',
        'access-control-allow-headers': 'content-type',
        'access-control-max-age': '600', 'vary': 'Origin' } });
    }
    /* El Origin lo puede inventar cualquiera fuera de un navegador; esto no es
       la seguridad, es no dejarle la puerta a otras páginas. La seguridad está
       en la base: los límites y que el código va al mail del club. */
    if(o !== permitido) return responder(o, 403, { error: 'origen' });
    if(request.method !== 'POST') return responder(o, 405, { error: 'método' });
    if(!/^application\/json\b/i.test(request.headers.get('content-type') || ''))
      return responder(o, 415, { error: 'formato' });

    let dni;
    try{
      const crudo = await request.text();
      if(crudo.length > MAX_CUERPO) return responder(o, 413, { error: 'tamaño' });
      dni = String((JSON.parse(crudo) || {}).dni || '').replace(/\D/g, '');
    }catch(_){ return responder(o, 400, { error: 'formato' }); }

    /* Un DNI imposible ni llega a la base, y contesta lo mismo que uno que no
       existe. */
    if(dni.length < 7 || dni.length > 8) return responder(o, 200, { estado: 'nopadron' });

    let r;
    try{ r = await consultar(dni); }
    catch(e){ console.error('base', e && e.code || 'sin código'); return responder(o, 503, { estado: 'error' }); }

    const estado = r && r.estado;
    if(estado === 'codigo'){
      if(!r.mail){
        /* Sólo teléfono en el padrón: no mandamos SMS. El código que quedó
           guardado vence solo a los diez minutos. */
        console.log('alta', 'sincontacto');
        return responder(o, 200, { estado: 'sincontacto' });
      }
      let ok = false;
      try{ ok = await mandarMail(r.mail, r.codigo); }catch(e){ ok = false; console.error('mail', 'excepción'); }
      if(!ok) return responder(o, 502, { estado: 'error' });
      console.log('alta', 'codigo');
      return responder(o, 200, { estado: 'codigo', pista: r.pista });
    }
    if(estado === 'usado' || estado === 'sincontacto' || estado === 'nopadron'){
      console.log('alta', estado);
      return responder(o, 200, { estado });
    }
    console.error('alta', 'estado desconocido');
    return responder(o, 503, { estado: 'error' });
  };
}

/* ---------- lo de verdad, en Neon ---------- */
let pool = null;
async function consultarEnNeon(dni){
  const url = process.env.ALTA_DATABASE_URL;
  if(!url) throw Object.assign(new Error('falta ALTA_DATABASE_URL'), { code: 'sin_conexion' });
  if(!pool){
    const { Pool } = await import('pg');
    /* El tope del lado de la base (5 s) lo pone rol.sql en el rol mismo: el
       pooler de Neon no acepta que se lo mande al conectar. Éste es el del
       lado de acá, por si la base ni contesta. */
    pool = new Pool({ connectionString: url, max: 3, connectionTimeoutMillis: 5000,
                      query_timeout: 8000 });
    pool.on('error', () => {});   // una conexión ociosa que se cae no tira abajo la Function
  }
  const { rows } = await pool.query('select codigo_pedir($1) as r', [dni]);
  return rows[0] && rows[0].r;
}

const manejador = crearManejador({
  consultar: consultarEnNeon,
  mandarMail: (para, codigo) => {
    const env = process.env;
    if(!env.BREVO_API_KEY || !env.MAIL_DESDE){ console.error('mail', 'falta configuración'); return false; }
    return mandarConBrevo(env, para, codigo);
  },
  origen: process.env.ORIGEN_PERMITIDO
});

export default { fetch: manejador };
