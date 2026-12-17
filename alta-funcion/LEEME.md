# El alta de socios · cómo se prende

Todo esto está listo y probado, pero **apagado**. Se prende recién cuando la comisión aprueba
guardar el DNI, el mail y el teléfono de los socios (ley 25.326).

## Lo que hace falta antes

1. **El OK de la comisión** para guardar DNI, mail y teléfono, y para qué se usan: verificar que
   quien se da de alta es socio y mandarle el código. Nada más.
2. **La planilla de socios** con DNI, apellido, nombres, mail, teléfono y número de socio, y
   **quién del club la mantiene** al día (altas, bajas, mails que cambian).
3. **Una cuenta de Brevo** (el plan gratis manda 300 mails por día) y **una dirección del club
   para mandar** los códigos, verificada en Brevo. De ahí sale la clave de la API.

## Los pasos, en orden

Cada paso es un cambio en la base o en la web de verdad.

1. **Instalar el alta en la base.** En el SQL Editor de Neon (rama `production`), pegar
   `padron.sql` y correr. Es idempotente.
2. **Crear el rol de la Function.** Pegar `alta-funcion/rol.sql` y correr. Al final muestra una
   clave **una sola vez**: copiarla. No va a ningún archivo.
3. **Armar la conexión.** En Neon, *Connect* → rol `alta_funcion`, *Pooled* → copiar la
   dirección y poner la clave del paso 2. Queda algo así:
   `postgresql://alta_funcion:CLAVE@ep-...-pooler....neon.tech/neondb?sslmode=require`
4. **Subir la Function.** Con la Neon CLI (`npm install -g neon@latest`, `neon link`):

   ```bash
   cd alta-funcion
   npm install
   neon functions deploy alta --src index.mjs \
     --env ALTA_DATABASE_URL='postgresql://alta_funcion:...' \
     --env BREVO_API_KEY='xkeysib-...' \
     --env MAIL_DESDE='codigos@el-dominio-del-club' \
     --env MAIL_NOMBRE='Club Trisquelia'
   neon functions get alta      # la dirección es invocation_url
   ```

   Las claves quedan en el historial de la terminal: después de esto, `history -c`.
5. **Cargar el padrón.** En la computadora de quien lo carga, **fuera de la carpeta del
   repositorio**:

   ```bash
   python3 padron/preparar-padron.py socios.csv -o ~/Escritorio/padron-carga.sql
   ```

   Lee el resumen (cuántos sin mail, DNI repetidos, mails mal escritos), pegá el `.sql` en el
   SQL Editor, corré, y **borrá el CSV y el `.sql`**.
6. **Probar con un socio de verdad** (con su permiso) antes de abrirlo: pedir el código, que le
   llegue, crear la cuenta, entrar.
7. **Prender la app.** En `index.html`, poner la dirección del paso 4 en
   `const ALTA = { url: '...' }`, subir `sw.js` de versión y publicar.

## Para volver atrás

- Apagar la app: dejar `ALTA.url` vacío y publicar. Vuelve la maqueta.
- Cortar la Function: `neon functions delete alta`.
- Sacarle el acceso al rol: `revoke execute on function codigo_pedir(text) from alta_funcion;`
- Dar de baja a un socio: `select socio_baja('DNI');` (baja lógica, como pide la ley).
