# CLAUDE.md — cómo trabajar en este repo

App del **Trisquelia Golf Club** (General Pico, La Pampa). Un lado jugador —GPS, tarjeta,
estadísticas, bolsa, handicap— y un lado comisión —salidas, padrón, torneos, avisos, estado de
cancha, cuotas, permisos—. Se instala en el teléfono desde el navegador y funciona sin señal.

Publicada en **https://mmdomina.github.io/t/** (GitHub Pages, rama `main`, carpeta raíz).

---

## 1. La regla más importante

**`index.html` es la fuente de verdad. Se edita directo, a mano.**

Hubo una etapa en que este archivo se generaba con scripts de parcheo desde un `app.html`
anterior. Eso ya no existe y no hay que resucitarlo: el resultado acumulado ES `index.html`.
Si aparece algo que dice "rebuild", ignoralo.

No hay build, ni empaquetador, ni dependencias. Un archivo HTML con todo adentro. Eso no es
descuido: es lo que hace que la app se comparta por link, se guarde entera en el teléfono con
una sola línea de service worker, y ande sin señal. **No lo partas en módulos** hasta que haya
una razón concreta (claves de servidor que no puedan ir en el código, o un despliegue real).

---

## 2. Mapa de `index.html`

Son ~8.000 líneas. Los números se corren al editar; buscá el texto, no la línea.

| Dónde | Qué |
|---|---|
| `FECHAS QUE NO ENVEJECEN` (~375) | Las fechas salen del reloj. **Van primero en el script** (ver las trampas) |
| `PENDIENTE DE CONFIRMAR CON EL CLUB` (~468) | **El acta del proyecto.** `[x]` confirmado, `[ ]` pendiente |
| `const CLUBS_DB` (~642) | Todo lo que cambia de un club a otro. Para otro club se copia este bloque y listo |
| `geo:{` (~748) | Las 65 coordenadas medidas en cancha el 5/8/2026, ±3-4 m |
| `const PADRON` (~913) | Padrón de prueba, **inventado**. Lo usa el alta del jugador, no el panel |
| `QUIÉN SOS` (~957) | Nombre e iniciales del jugador |
| `QUIÉN SOS PARA EL CLUB` (~996) | **La única puerta al panel**: la llave de la comisión, `quien()`, `puede()`, `puedePantalla()` |
| `const BAG` (~1215) | Los 31 palos y la media ponderada |
| `MEDIDA Y HOMOLOGACIÓN` (~1424) | `homologada()`, `teeDelHcp()`, `ratingTxt()` |
| `function ratingDe` (~1465) | Con qué rating y slope se calcula: 18 hoyos o ese nueve |
| `function hcpCancha` (~1481) | Handicap de cancha, fórmula del WHS y regla 6.1b |
| `EL CLIMA EN LA CANCHA` (~1565) | Open-Meteo: `traerClima()`, `climaTarjeta()`, `climaVivo()`. Lo comercial está ahí arriba |
| `LO QUE EL CLUB LE DICE` (~1721) | Estado de cancha y avisos, como los manda el servidor |
| `function gps(` (~1978) | Distancia al frente, centro y fondo del green |
| `function formaHoyo` (~2244) | **La forma medida del hoyo**: largo, green e inclinación desde las coordenadas |
| `function holeSVG` (~2269) | El dibujo del hoyo |
| `function panelCierre` (~2557) | Cerrar el hoyo |
| `function vPlay` (~2673) | **La pantalla de jugar** (referente: Hole19) |
| `const HOJAS` (~2797) | Las hojas que se abren desde jugar |
| `TUS NÚMEROS, DE TUS VUELTAS` (~2922) | Las estadísticas, de "Mis rondas": `hoyosJugados()`, `golpesDe()`. Nada escrito a mano |
| `function vArranque` (~3929) | Empezar la ronda, y la pregunta si quedó una sin terminar |
| `function vSummary` (~4197) | El resumen de la vuelta terminada: todo sale de `R`, nada a mano |
| `PANTALLAS — CLUB` (~4750) | El panel de la comisión |
| `INSTALARLA Y QUE ANDE SIN SEÑAL` (~5843) | Service worker, instalación, actualizaciones |
| `LO PRIMERO, AGREGARLA AL TELÉFONO` (~5969) | Lo primero que ve el que abre el link en un teléfono, y el recordatorio de Inicio |
| `MODO PRUEBA` (~5971) | Medir GPS y batería en la cancha |
| `const NUBE` (~6444) | ⚠️ **Las dos direcciones del servidor**: la Data API y la de autenticación. Vacías = todo local |
| `EL CICLO DE UNA VUELTA` (~6789) | **Dónde empieza y dónde termina una vuelta**: `terminarVuelta()`, "Mis rondas", `COLA_VIEJA` |
| `const LS_KEY` (~7409) | Guardado en el teléfono, y lo que se sanea al cargar |
| `function render()` (~7745) | El render, el portón del panel y el de jugar |

Otros archivos: `sw.js` (offline), `manifest.webmanifest` (instalación), `medir.html`
(herramienta GPS para medir la cancha), `esquema.sql` (la ronda compartida en el servidor),
`padron.sql` (el alta de socios, se instala después del anterior), `pruebas/`.

---

## 3. Publicar

Mauro sube los archivos desde la web de GitHub, arrastrándolos. Por eso **todo va suelto en la
raíz, sin carpetas** (salvo `pruebas/`, que no es parte de la app —
queda publicada igual, pero no la carga nadie).

**Al publicar una versión nueva hay que subir el número de `VERSION` en `sw.js`.**
No es opcional: es lo que le avisa a los teléfonos que ya tienen la app que hay algo nuevo.
**Desde la v26, sin ese número los teléfonos no reciben NADA**: el service worker ya no baja el
`index.html` nuevo "para la próxima vez" y lo guarda en la caché de la versión vieja. Lo hacía, y con
una vuelta en curso la segunda recarga ya corría el código nuevo debajo del service worker viejo,
salteándose el "entra al terminar la vuelta" (revisión adversaria de la v26). Lo nuevo entra sólo
con un service worker nuevo, y su instalación falla —y se reintenta— si no pudo guardar la app.

Va en `trisquelia-vN`. Al día de hoy: **v27**.

---

## 4. Convenciones

**Esto es un producto, no una maqueta.** El plan es que se venda a otros clubes después de
Trisquelia, así que cada pantalla se juzga como se juzga una app que alguien paga: **intuitiva,
linda a la vista, cómoda de jugar, y simple para la comisión**. La vara del lado del jugador es
**Hole19** — si una pantalla nuestra es más confusa que la equivalente de Hole19, está mal, por
más que funcione. Del lado de la comisión la vara es otra: que una persona sin paciencia técnica
haga lo que vino a hacer sin que nadie le explique nada.

**Antes de cada tarea, decidí si hacen falta subagentes — y si hacen falta, usalos.** Este
archivo tiene 5.600 líneas y el esquema otras 400: barrerlos entero para responder una pregunta
es caro y sale peor. La regla es simple: si para empezar hay que *relevar* algo —dónde vive cada
cosa, qué se rompe si toco esto, qué hace hoy tal flujo— eso va a un subagente de exploración, en
paralelo, con un pedido concreto y la orden de devolver hechos y no recomendaciones. Si además el
cambio toca seguridad o datos, mandá uno **adversario**: que ataque lo que hay hoy y liste el daño
posible, sin proponer arreglos. Los dos hallazgos más graves del proyecto —el XSS almacenado por
el nombre del jugador y la suplantación por `on conflict (id)`— salieron de ahí, no de leer el
código de corrido. Decidilo siempre, aunque la respuesta sea que no hacen falta, y decí cuál fue
la decisión.

**El código está en castellano rioplatense** — nombres de función, variables y comentarios.
`homologada`, `teeDelHcp`, `encolar`, `latir`, `cruceHoyo`. Seguí así.

**Los comentarios explican el porqué, no el qué.** El mejor ejemplo está en el service worker
y en la ronda compartida: dicen *por qué* se preguntó cada seis segundos en vez de abrir un
websocket. Esos comentarios son lo que hace mantenible un archivo de 5.000 líneas.

**Nunca mostrar un número inventado.** Si no hay dato, la app lo dice: "sin conectar", "sin
medir", "no se puede calcular". Es la disciplina más valiosa del proyecto y la razón por la que
un club puede confiar en esto. No la pierdas por rellenar un hueco. Hasta la v25 se rompía en
cuarenta y pico lugares del lado del socio, y nadie lo veía porque cada pantalla, sola, se veía
razonable: la bolsa decía "Golpes que cargaste: 368 · medidas por vos" en un teléfono recién
instalado, las estadísticas eran un dibujo escrito a mano ("Score promedio 86.4", "Handicap 14.2 ↓
desde 16.1"), las notificaciones eran seis inventadas ("Cuota de octubre $150.000"), la cancha decía
"Greens · Excelente" aunque el club la hubiera cerrado. Lo encontró un relevamiento el 26/10/2026, y
`honestotest` cuida que no vuelva: su última sección dibuja todas las pantallas y busca cuarenta
frases de las que mentían.

**El texto de la interfaz le habla al socio**, no al programador. "¿Estás parado en una estaca?",
"Quedate quieto donde estás", "Dictáselo a los demás".

**Un dibujo puede ser un dibujo; no puede mentir ni contradecirse.** Hay pantallas que todavía
son de ejemplo —padrón, cuotas, tee sheet, torneos— y está bien que existan: es más barato que la
comisión diga "ese número no me sirve" mirando un dibujo. Pero tres cosas no se permiten, y las
tres pasaron hasta la v21: **una fecha fija** ("Viernes 31 de julio" en Inicio, en octubre), **un
número que contradice al club** (412 socios en un club de 123; 53 inscriptos en Torneos y 34 en
el Panel para el mismo torneo) y **un cartel que dice que salió algo que no salió** ("aviso
enviado a 123 socios", "le llegaron a Félix"). Los números de ejemplo salen de `CLUB` y no se
escriben a mano; las fechas, del reloj; y un botón de una pantalla dibujada llama a **`dibujo(que)`**,
que dice "Así se vería · crear torneos todavía no está hecho". En la v23 se pasaron trece botones del
panel a `dibujo()` (crear torneos, generar salidas, mandar recordatorios, cambiar la cuota…). Cuando
una de esas cosas se construya, su botón deja de llamarla. Lo encontró la revisión del PDF para la
comisión, el 23/10/2026. **Y una pantalla dibujada lo dice arriba**, con `cartelEjemplo(título,
texto)`: "Social · así se va a ver", "El torneo · de ejemplo". Desde la v26 las del socio que son
dibujo —la cancha en vivo, las salidas del torneo, Invierno, Torneos, Resultados, Pro shop, Social—
lo dicen, y sus botones pasan por `dibujo()`. **Un botón de una pantalla dibujada nunca llama a una
función que hable con el servidor**: en Cuotas, que es un dibujo, "Cargar y avisar en un paso"
publicaba de verdad un aviso para todos los socios (revisión del PDF, 26/10/2026). **El alta de
socios es un dibujo que se puede recorrer**: con cualquier DNI decía "Código enviado a pr••••@…" y
con cualquier código "Identidad verificada". Ahora `ALTA_DE_PRUEBA` hace que cada paso lo diga
(`cartelAlta()`), y pasa a `false` cuando se enchufe `padron.sql`.

---

## 5. Las trampas

**La forma del hoyo sale de la cancha medida, no de parámetros a ojo.** Desde la v18 `formaHoyo(h)`
proyecta las coordenadas del 5/8/2026 a un plano local con la salida de HOY en el origen y el eje
apuntando al green, y de ahí salen el largo real, el largo del green de frente a fondo, su
inclinación respecto de la línea de juego (de −41° en el 7 a +44° en el 9) y dónde cae cada salida,
**lateral incluido**. `puntoTee(t,h)` elige la coordenada correcta: blancas en la ida y azules en la
vuelta, y el segundo tee de negras en el 13 y el 18. Tres cosas para no romper: el dibujo va **a
escala en el largo y exagerado 1,3 px por yarda en el ancho** —a escala real un hoyo de 400 yardas
es un hilo—, así que el giro dibujado sale más marcado que el real y está bien; el green se dibuja
alargado (1,6 a 1) porque uno redondo esconde la inclinación, que es el dato que medimos; y si un
club no tiene `CLUB.geo`, `formaHoyo` devuelve null y el dibujo cae al esquema de siempre — eso está
probado en `formatest`, y es lo que mantiene la app replicable a otro club. Lo que sigue siendo a
ojo, y lo dice el pie del dibujo: el ancho del green, el contorno del fairway y los obstáculos.

**Los íconos se dibujan, no se ponen con emoji.** Un emoji se ve distinto en cada teléfono —el
trofeo de un Samsung no es el de un iPhone—, es una caricatura de color al lado de un escudo
serio, y no se puede teñir. Desde la v17 las baldosas (`.ico`) llevan un SVG de trazo:
`TRAZO` tiene los dibujos y `ico(e)` los devuelve. **Recibe el emoji que ya estaba en los datos**,
así el código se sigue leyendo de un vistazo (`ic:'🏆'`) y, si todavía no dibujamos ese, devuelve
el emoji tal cual y no se rompe nada — se van agregando de a uno. Si agregás una baldosa, escribila
`<div class="ico">${ico(x)}</div>`, nunca con el emoji pelado. El dibujo toma el color del texto que
lo rodea (`stroke:currentColor`), por eso el mismo sirve en la baldosa verde y en la de un aviso.

**En la pantalla de jugar, el plano ES la pantalla.** Desde la v16: `vPlay` devuelve una
columna (`.jugar`) con el plano (`.mapa`) quedándose con todo el alto que sobra, y encima flotan
la chapa del hoyo, la distancia colgada del borde de arriba (`.dists`, con `#dMid` grande y
`#dUnid` afuera de la tarjeta blanca), el riel de botones (`.riel`) y el palo sugerido
(`.palo.flota`). Abajo, `.barraJugar` con el score y el botón que se toca en cada hoyo. Lo que
antes se apilaba en tarjetas se fue a hojas: **registrar el palo es `HOJAS.golpes`** y **cerrar
la vuelta vive al final de `HOJAS.tarjeta`**. Tres reglas al tocar esto: el SVG del hoyo escala
—si agregás texto adentro usá tamaños de 4 a 5, no de 7, o al estirarse queda enorme—; los
avisos que piden respuesta (tee, cruce, index, prueba) van ARRIBA del plano y lo empujan, porque
tapan menos que un cartel encima; y `playtest` mide `.mapa` arriba de todo, `.dists` dentro de la
ventana y `#dMid` de 50px para arriba.

**La app es CLARA, y el color se toca en un solo lado.** Hasta la v14 era azul oscura en todas
las pantallas; la primera prueba en cancha (24/9/2026) dejó un solo reclamo y fue ése —
"estéticamente no me gusta"—, con todo lo funcional aprobado. La referencia es Hole19, que es
clara en todo salvo los botones que flotan sobre el plano. **Los colores viven en las variables
CSS de `:root` y en `CLUB.theme`, y hay que tocar los dos**: `applyTheme()` pisa nueve tokens con
los del club al arrancar, pero `--txt`, `--red`, `--blue` y los cuatro avisos salen sólo de
`:root`. Si escribís un color a mano en una pantalla, la paleta deja de ser una sola cosa: usá
`var(--...)`. Los cuatro avisos de color tienen sus propios tokens —`--avisoBg/Ln/Ico` (dorado),
`--malBg/Ln` (rojo), `--ojoBg/Ln/Ico` (naranja), `--okBg/Ln` (verde)— porque estaban repetidos a
mano en más de veinte lugares. `--ink` **no es un fondo**: es el color del texto SOBRE el acento,
y en claro vale blanco. El plano del hoyo tiene su propia paleta de día adentro de `holeSVG()`.

**La app no arranca siendo nadie, y no hay nombres de persona escritos a mano.** `S.user`
empieza con `name`, `ini` y `hcp` en `null`, y `S.tipo` también: la app no supone que sos socio
ni te pone el nombre de otro. Hasta la v13 venía cargada con "Mauro Domina" y 7.4 para poder
verla llena sin registrarse, y cuando apareció la ronda compartida ese nombre empezó a **viajar
al servidor**: el socio que entraba a una ronda aparecía en la tarjeta del grupo con el nombre
del que había armado la app. El nombre se escribe por una sola puerta, `ponerNombre()`, y se lee
por `hayNombre()`, `primerNombre()`, `nombreCorto()`, `yoNombre()` y `yoIni()`. En las tablas de
ejemplo, la fila que sos vos se dibuja con `nomDe(j)` y nunca con un nombre literal. `skipOnb()`
es la única puerta a la app y **no se abre sin nombre**; `crearRonda()` y `unirseRonda()`
tampoco. Si agregás una pantalla, usá esos ayudantes: `bugs.js` corre sin nombre cargado y
`identidadtest` barre las quince pantallas del jugador buscando nombres de persona.

**Al panel del club se entra con una LLAVE, y la puerta es una sola.** Dos problemas que se
arreglaron juntos en la v21. El primero: hasta la v20 la app te reconocía comparando el nombre
que habías tecleado contra una lista de cuatro personas escrita en el código, y **un servidor no
le puede creer a un nombre** — cualquiera escribe "Chelo Caballero". Daba igual mientras el panel
no escribiera nada; desde la v21 publica avisos a nombre del club. El segundo: eran cuatro
nombres de personas reales en un repo público, el último lugar donde quedaban. Ahora cada
**puesto** de la comisión tiene una llave que da el servidor (`comision_alta()` en `club.sql`),
la persona la pega una vez (`entrarComision()`), y el servidor contesta puesto, persona, rol y
**la lista de permisos ya resuelta**: `puede()` mira esa lista, no una tabla local, porque si
viviera en los dos lados algún día mandaría la equivocada. La llave es del PUESTO, no de la
persona: cuando cambia el profesional de la cancha, el club corre `comision_persona()` y la
llave sigue valiendo. Y vive en su propia clave de `localStorage`, **fuera de `COPIA_CLAVES`**:
una copia de seguridad compartida no puede llevarse el panel del club.

**El portón sigue siendo uno solo, y eso no se toca.** En la v19 se descubrió que `?ir=permisos`
abría el panel entero diciéndole "sos el administrador" a cualquiera: eran **dos cosas chicas que
se juntaron mal** —el acceso directo de la URL no preguntaba nada, y un `Math.max(0,…)` convertía
"no está en la comisión" en "es el primero del equipo"—. Por eso ahora toda pantalla de club,
venga del nav, de la URL o de un `S.tab` viejo guardado, pasa por **`puedePantalla()`**, que se
chequea en `render()` antes de dibujar y **sin mirar `S.mode`**: ése era el agujero. Si agregás
una pantalla de comisión, va en `PANTALLAS_CLUB` y en el mapa de `puedeVer()`, y nada más: no
inventes un control nuevo al lado. `paneltest` entra por las tres puertas y comprueba además que
**escribir el nombre de alguien de la comisión ya no abre nada**.

**El permiso del teléfono es comodidad; el que protege es el del servidor.** Un socio puede
falsificar su credencial en `localStorage` y ver el cascarón del panel — lo comprobó un ataque
dirigido el 23/10/2026. No consigue nada: las tres escrituras (`aviso_poner`, `aviso_bajar`,
`cancha_poner`) mandan la llave y el servidor la vuelve a verificar con `comision_quien()`. **Si
alguna vez agregás una acción del panel que escriba, tiene que pedir la llave del lado del
servidor.** Sin eso, `puede()` no protege nada.

**El estado de la cancha y los avisos los dice el servidor, y si no dijo nada se dice eso.**
Hasta la v20 el estado vivía en cada teléfono: un sábado de lluvia, 123 socios veían 123
respuestas y ninguna era la del club. Ahora salen de `club_estado()`, se guardan para funcionar
sin señal, y **si nunca llegó nada la pantalla dice "Sin datos"** en vez del viejo valor por
omisión "abierta" — que era exactamente la clase de número inventado que esta app no muestra:
alguien podía manejar hasta la cancha un domingo de tormenta porque el teléfono se lo dijo sin
preguntarle a nadie. Esto **no late cada seis segundos** como la ronda: se pide al abrir, al
volver a la app y después de publicar. Y los avisos borrados **viajan marcados**, como las
anotaciones, o quedarían en pantalla para siempre.

**El marcador "sólo para socios" NO es un secreto, y la app lo dice.** Quien decide si sos socio
es el teléfono, en un argumento de `club_estado()`, y un teléfono miente: cualquiera pide el
token anónimo —que se da sin registro— y llama con `p_socio => true`. No se puede cerrar hasta
que los socios tengan cuenta (`padron.sql`). Mientras tanto el casillero decide **qué se muestra,
no qué se puede averiguar**, y la pantalla de publicar avisa con esas palabras para que nadie
ponga ahí algo que no quiera que se lea. `clubtest` tiene una comprobación que deja escrita esa
limitación: el día que haga falta llave, se pone en rojo sola.

**Las fechas salen del reloj, del teléfono, y sus ayudantes van PRIMERO en el script.** El día de
hoy es `hoyISO()`, nunca `new Date().toISOString().slice(0,10)`: eso es el día en Greenwich, tres horas
adelante, y una vuelta empezada a las 21 quedaba con fecha de mañana. `hoyTxt()`,
`diasAtras()`, `enDias()`, `fechaCorta()`, `fechaBarra()` y `fechaTarjeta()` viven en el bloque
`FECHAS QUE NO ENVEJECEN`, arriba de todo, antes de `const S`. No es prolijidad: `CLUBS_DB` y
`PARA_AAG` las llaman al construirse, y un `const` usado antes de su declaración no queda "sin
definir" — **corta el script entero y la app no abre**. Pasó al escribirlas. Los nombres de mes y
día están a mano porque `toLocaleDateString('es-AR')` devuelve inglés en algunos Android. Y la
fecha de la tarjeta **no** sale del reloj al mirarla: se fija en `S.fecha` cuando `empezarRonda()`
sale al 1, porque la tarjeta del sábado no puede decir "lunes" cuando el socio la muestra el lunes.
**Y `fecha` va en `GUARDAR`**: la primera versión del arreglo la agregó a `S` y se olvidó de la
lista de lo que se guarda, así que la primera recarga de Android en el medio de la vuelta la
borraba. Si agregás algo a `S` que tenga que sobrevivir una vuelta de cuatro horas, va en
`GUARDAR` en el mismo cambio — `identidadtest` sección 9 lo prueba con una recarga de verdad.

**Lo que llega de afuera se dibuja apenas llega, por `redibujarSiSePuede()`.** Dos cosas le llegan
solas a la app: lo que dice el club y el clima. Hasta la v22 el estado del club se pedía al abrir,
pero la pantalla ya estaba dibujada cuando llegaba la respuesta y **nadie la volvía a dibujar**: el
dato quedaba en memoria y la pantalla seguía diciendo "El club todavía no publicó el estado" hasta
que el socio tocara algo. Se midió el 23/10/2026 con un servidor que tarda 600 ms: a los 14 segundos
seguía igual, con el GPS permitido, negado o sin contestar. `traerClub()` y `traerClima()` devuelven
si cambió lo que se ve, y `redibujarSiSePuede(pantallas)` redibuja **sólo si cambió algo, si la app ya pasó el alta (en la bienvenida no se muestra ninguno de
los dos datos, y la v23 la hacía parpadear al segundo de abrir), si nadie
tiene el foco en un campo** (en el panel la nota de la cancha ES un campo, y `render()` lo borraría)
**y si la pantalla de ahora muestra ese dato** — en la de jugar no se toca. Si agregás algo que
llegue solo de afuera, va por ahí, nunca con un `render()` suelto. Y sin respuesta no se afirma
nada: "Preguntando al club…" mientras pregunta, "Hace falta señal para saberlo" si no pudo, y
"todavía no publicó" **sólo** si el servidor contestó y no había nada (`CLUB_VIVO.desde` es la hora
de la última respuesta). `afueratest` cubre las dos cosas y da rojo contra la v22.

**El clima es de Open-Meteo, y es gratis porque Trisquelia no cobra.** Sin clave ni registro;
los términos (verificados el 23/10/2026) ponen como no comercial a las "apps privadas o sin fines
de lucro, sin suscripciones ni publicidad". **El día que la app se le venda a otro club deja de
serlo**, y hay que contratar un plan — no publican precios. La licencia de los datos es CC BY 4.0 y
pide un link a open-meteo.com al lado del dato: está en la tarjeta, no lo saques. Un dato de más de
tres horas no se muestra (`climaVivo()`, la misma idea que `gpsVivo()`), no se pregunta más de una
vez cada 15 minutos, y las coordenadas salen del promedio de los greens de `CLUB.geo` — un club sin
cancha medida no tiene clima, y la tarjeta lo dice. **El viento**: el ángulo es de dónde VIENE (la
convención meteorológica; la documentación de Open-Meteo no lo dice con esas palabras), por eso la
tarjeta dice "del NE". Con menos de 3 km/h dice "Sin viento": el modelo devuelve un ángulo igual,
y "del N" sería inventado. **Antes de usar el viento hoyo por hoyo** ("en contra", "a favor", con
la dirección medida de cada hoyo) hay que confirmar la convención en la cancha un día ventoso.
**En la pantalla de jugar** el clima es un renglón arriba del plano (`climaCorto()`, en `#climaPill`),
sólo con un dato vivo, y tocándolo se abre la hoja con el detalle y el link a Open-Meteo. Se escribe
con `pintarClima()` sin redibujar —la pantalla de jugar no se toca— y el guardián del GPS lo vuelve a
mirar cada cinco segundos, así un dato que vence a las tres horas se va solo. Lo pidió Mau después de
jugar el 27/10/2026: en Inicio estaba, pero durante la vuelta, que es cuando el viento cambia el
palo, no se veía.

**Vacío no es "coincide".** `MARCA` es lo que el marcador anotó de mí, y en un solo teléfono
está vacío: hoy el cruce de verdad vive en la ronda compartida. Hasta la v21 la pantalla de firma
leía ese vacío como acuerdo —"Lo que anotó MD coincide con tus golpes en los 18 hoyos"— y el total
de la fila del marcador sumaba los golpes del jugador. `hayMarca()` separa los tres casos: no anotó
nada (lo dice), anotó y coincide, anotó y no coincide. `identidadtest` sección 8, y se comprobó
que da rojo contra la v21. Desde la v25 `MARCA` y `OTRO` se guardan en `guardarTodo()` —antes no,
y una recarga de Android en el medio de un torneo dejaba la tarjeta del otro en blanco con las
firmas puestas— y se sanean al cargar. Lo que sigue abierto: **en un teléfono solo nadie llena
`MARCA`**. Ninguna pantalla escribe ahí (`resolver()` sólo la corrige cuando ya tenía algo), así
que la firma siempre dice que el marcador no anotó nada, que es verdad. El cruce de verdad vive en
la ronda compartida, y se resuelve cuando los dos sean uno solo.

**Una vuelta tiene principio y fin, y cada uno tiene una sola puerta.** Hasta la v24 no terminaba
nunca: `S.playing` se ponía en true al salir al 1 y no volvía a false en ningún lado, y la tarjeta
(`R`), lo que anotó el marcador, la tarjeta que llevo y las cuatro firmas no se vaciaban jamás.
Después de la primera vuelta Inicio decía "Ronda en curso" para siempre, la siguiente arrancaba con
los golpes de la anterior —en torneo, "Certificada" y "Firmada"—, la ronda compartida le preguntaba
al servidor cada seis segundos para siempre y pisaba hoyo por hoyo lo de la vuelta anterior, y la
app no se actualizaba más (`momentoDeActualizar()` pide que no haya vuelta en curso). El resumen,
además, mostraba números escritos a mano. Lo encontró la simulación de la demo para la comisión,
el 26/10/2026, y una revisión adversaria encontró después cómo perderla o falsearla por otros
caminos: están uno por uno en `vueltatest`, sección 6. Desde la v25, en el bloque
`EL CICLO DE UNA VUELTA`:

- **Empieza sólo en `empezarRonda()`**, que vacía todo lo de la anterior y le da un `S.vueltaId`
  nuevo. Si quedó una vuelta con algo anotado, la pantalla de arranque pregunta antes: "Seguir con
  esa" o "Terminarla y empezar otra". Una vuelta no se pisa nunca en silencio.
- **Termina sólo en `terminarVuelta()`, y es todo o nada**: la copia a "Mis rondas"
  (`trisquelia_vueltas`), suelta la ronda compartida en ESTE teléfono y pone `S.playing` en false.
  Si el teléfono no tiene lugar para guardarla, **no termina**: queda abierta y lo dice. El primer
  borrador decía "quedó guardada" igual, y la vuelta siguiente la borraba. `R` no se vacía al
  terminar —el resumen la está mostrando—: se vacía al empezar la próxima.
- **Jugar y firmar existen sólo con una vuelta empezada**, y se chequea en `render()`, al lado del
  portón del panel y por la misma razón: el "Jugar" del menú de abajo se salteaba el ciclo, y
  anotar en la vuelta terminada la reabría. Anotar (`fijar()`) ya no pone `S.playing` en true; eso
  lo hace sólo `empezarRonda()`.
- **La ronda compartida se suelta sin cerrarla** en el servidor: los demás capaz siguen jugando, y
  `ronda_cerrar` les rechazaría lo que anoten. Lo que quedó sin mandar —terminar en el 18 sin señal
  es lo normal— pasa a `COLA_VIEJA` (`trisquelia_cola_vieja`) y sale solo cuando vuelve la señal:
  cada anotación lleva adentro su código de ronda y su llave. Un rechazo definitivo del servidor
  (400, 403, 404…) la saca y lo dice; sin señal o con un 5xx, se reintenta después.
- **Una respuesta que llega tarde no es de esta vuelta.** `vaciarCola()` y `latir()` se guardan la
  ronda de su pasada (`const r = RONDA`) y, después de cada `await`, no tocan nada si cambió: un
  pedido colgado de la vuelta anterior escribía su `desde` y sus anotaciones en la nueva.
- **Certificar es sobre un número.** Cambiar un golpe con la tarjeta certificada la des-certifica,
  y cambiar uno de la tarjeta que llevo saca la firma de la otra. Las dos cosas lo avisan.

Si agregás algo a la tarjeta —un dato por hoyo, una firma, un estado—, son cinco lugares en el
mismo cambio: vaciarlo en `empezarRonda()`, guardarlo (`GUARDAR` o `guardarTodo()`), sanearlo en
`cargarTodo()`, llevarlo en `archivarVuelta()` si es parte de la tarjeta, y una comprobación en
`vueltatest`. **Lo que vuelve del teléfono entra sano** —`mapaHoyos()`, `vueltaSana()`,
`opSana()`—, porque puede venir de una copia de seguridad, y una copia es un archivo que cualquiera
arma a mano: una con HTML en un score se ejecutaba al abrir la firma, con acceso a la llave del
panel, y una con la clave `__proto__` hacía decir a la firma que el marcador coincidía en los 18
hoyos. Y una vuelta que quedó abierta en una versión anterior se reconoce porque no tiene
`vueltaId`: la v25 le da uno y le borra las firmas, que podían ser de otra vuelta. Los golpes no
se tocan.

**La bolsa arranca vacía, y lo que se inventó antes se saca.** Hasta la v25 cada palo traía `n`
golpes fabricados "como si el jugador ya los hubiera cargado" —368 en total— y `guardarTodo()` los
grababa, así que quedaron en el teléfono de todos los que abrieron la app. Desde la v26 cada palo
arranca en su `base` (el caddie dice "estimado"), y `cargarTodo()` reconoce la lista inventada al
principio de lo guardado y la saca: `golpesDeMentira(b, i)` la vuelve a armar igual que antes, con
la misma fórmula, el mismo `n`, la misma `base` y **el mismo orden de `BAG`**. Si tocás cualquiera de
esas tres cosas, la limpieza deja de reconocer lo viejo y los 368 vuelven a contar como del socio.
Lo que va después de esa lista —lo medido de verdad— no se toca. Las estadísticas salen de "Mis
rondas" (`hoyosJugados()`), y lo de adentro de cada vuelta se vuelve a mirar ahí (`enteroEn`),
porque `VUELTAS` puede venir de una copia armada a mano.

**Lo que publica para todos, pregunta antes.** Los avisos rápidos del panel publicaban con un toque,
y lo publicado lo ve cualquiera que abra la app hasta que alguien lo baje: `avisoRapido()` pregunta.
"Cancha cerrada" dejó de ser un aviso rápido, porque quedaba diciendo "cerrada" después de reabrir
la cancha con su control. Y la aclaración de la cancha es de un estado: al pasar de Cerrada a
Abierta, si nadie escribió una nueva, se vacía (`setCancha()`, `notaCanchaEditando()`). Si no, los
socios veían "Abierta · Prueba en la reunión".

**El index vence el jueves.** Era `S.indexDias: 9`, escrito a mano, y nada lo hacía crecer:
"actualizado hace 0 días" para siempre. Desde la v26 se guarda el día en que se cargó
(`S.indexFecha`), y `indexViejo()` es "se cargó antes del último jueves", que es cuando la federación
lo recalcula. Sin fecha —un teléfono de antes— la app dice que no sabe, no inventa un número.

**Los nombres del torneo salen de la ronda compartida.** `marcado()` y `marcador()` los sacan de
`RONDA.jugadores` (a quién marco: `RONDA.marcoA`; quién me marca: el que tiene `marca_a` igual a
`RONDA.yo`). Hasta la v25 la pantalla de cierre decía "Seguir · la tarjeta de Socio U." —el grupo de
ejemplo de `GROUP()`— aunque estuvieras marcando a alguien de verdad. Sin ronda compartida el grupo
es de ejemplo, y la tarjeta y la firma lo dicen. Son nombres que escribe cualquiera: van con `esc()`.

**El neto es de la vuelta entera.** A mitad de recorrido, restarle el handicap completo a los golpes
que van da un número que no existe. La tarjeta muestra el neto sólo con todos los hoyos, y en 9
hoyos el handicap es el de 9 en todas las pantallas de la vuelta: `hcpJuego()`, nunca
`hcpCancha(S.user.hcp)` a secas, que es el de 18. La columna del grupo que decía "Neto" era golpes
contra el par: ahora dice "Al par".

**Lo que vuelve del teléfono entra sano, TODO.** No sólo la tarjeta: `sanearS()` vuelve a poner cada
campo de `GUARDAR` con su tipo y su rango, y `rondaSana()` hace lo mismo con la ronda compartida
guardada. La revisión adversaria de la v26 armó una copia con HTML en `hole`, `nsocio`, `mat` y
`user.club` —corría en Inicio, Club, Perfil, Mi handicap y el arranque, con la llave del panel en el
teléfono— y otra con el index como texto, que dejaba la app en blanco. Y los nombres que escribe
otro (el de tu marcador, en el aviso del cruce) se escapan donde se dibujan: ése ejecutaba código en
el teléfono del marcado desde la v14. Si agregás un campo a `GUARDAR`, agregalo a `sanearS()`.

**La bolsa mide sólo golpes, no caminatas.** Un golpe se mide con el golpe siguiente, que es donde
quedó la bola. El último del hoyo no se mide al cerrarlo: el socio cierra en el tee siguiente, y un
wedge de 100 entraba a la bolsa como de 129. Y una distancia imposible para ese palo —más de 1,7
veces su media, o más de `TIRO_MAX`— no es un golpe: queda el palo registrado, sin distancia. En el
modo prueba, una estaca marcada sin GPS no se guarda: era la estimación con el largo del hoyo, y
entraba al promedio que valida la cancha medida.

**La firma mira el cruce donde está.** Con la ronda compartida, lo que anotó tu marcador está en lo
que mandó (`marcaDe()`), no en `MARCA`; la firma decía "todavía no anotó nada" y dejaba certificar
con el cruce abierto. Sin elegir a quién marcás no hay paso del marcador ni firma de la otra
tarjeta (`hayAQuienMarcar()`).

**`ico()` escapa lo que no tiene dibujo.** Devolvía el texto tal cual, y el ícono de un aviso viene
del servidor: alguien con una llave de la comisión podía meter HTML que corría en el teléfono de
todos.

**Sin index no se inventan números.** `hcpCancha()` devuelve `null` cuando no hay index, y
`null` **no es cero**: cero significa "juega scratch" y daba un neto igual al gross y un
stableford de scratch para alguien que nunca cargó su handicap. El que muestra números de la
vuelta en curso es `hcpJuego()`, que además usa la salida y los hoyos de HOY (nueve tiene su
propia tabla). Donde no hay número va una raya, nunca un cero disfrazado.

**La Data API pide un token SIEMPRE, incluso sin cuentas.** Lo que Neon llama "anónimo" no es
entrar sin credencial: es un token de una hora que cualquiera pide en `GET
<auth>/token/anonymous`, sin registro, y que adentro dice `"role":"anonymous"`. Por eso `NUBE`
tiene dos direcciones y no una. La documentación de Neon se contradice —una página dice que el
rol anónimo atiende "las peticiones sin header Authorization", la de control de acceso aclara
que *"anonymous access still uses a JWT"*—; manda la segunda, comprobado contra el servidor
real. `tokenAnonimo()` lo pide, lo guarda en memoria con dos minutos de colchón y lo renueva
solo; si igual llega un 401, `rpc()` pide otro y reintenta **una** vez. Una vuelta dura cuatro
horas y el token una: esto se ejercita varias veces por partido, y `nubetest` lo prueba.

**Al habilitar la Data API, la consola de Neon ofrece abrir todas las tablas. Hay que decir que
no.** Son dos casillas, las dos tildadas por omisión. **"Use Neon Auth" va tildada**: es lo que
emite el token anónimo, sin eso la app no entra. **"Grant public schema access" va DESTILDADA**:
le da lectura y escritura sobre todo el esquema público a cualquier usuario autenticado, y en la
misma pantalla Neon avisa que *"cualquiera en la web puede registrarse en tu app"*. Las dos
juntas significan que un desconocido se registra y lee el padrón entero — 123 personas con
nombre, DNI y mail. Nuestro diseño hace lo contrario: RLS sin políticas más `revoke all`, y se
entra sólo por funciones. `esquema.sql` y `padron.sql` revocan esos permisos igual, por las
suyas, pero eso es el segundo cerrojo, no una razón para dejar la puerta abierta. Esto no estaba
documentado porque la consola vieja, en São Paulo, no ofrecía esas casillas.

**No redibujes la pantalla entera con cada posición del GPS.** El teléfono manda una por
segundo, y la animación de entrada (`.fade`) se reinicia en cada `render()`: la pantalla de
arranque **parpadeaba** sin parar y perdía el scroll. De toda esa pantalla, lo único que cambia
es el renglón de la precisión. `refrescarGPS()` lo escribe a mano y sólo redibuja cuando cambia
la FORMA —que el GPS pase a estar listo, o que aparezca un error—, que es lo que `firmaGps()`
resume. La pantalla de jugar ya lo hacía así con `pintarDistancias()`. Probado en
`ubicaciontest`: se marca el elemento y se comprueba que sobreviva a cuatro posiciones.

**El código de la ronda NO es una credencial.** Son seis letras que se dictan en voz alta en el
tee y se mandan por WhatsApp: es una dirección, sirve para entrar y nada más. Lo que prueba quién
sos es la **llave** que el servidor le da a cada teléfono al entrar (`jugadores.llave`), que
viaja en cada escritura y **nunca sale en `ronda_estado`** — por eso esa función arma el JSON
campo por campo en vez de usar `row_to_json`. Si agregás una columna a `jugadores`, fijate si
tiene que salir o no.

**Todo lo que viene del servidor pasa por `esc()` antes de un `innerHTML`.** Los nombres de los
jugadores los escribe cualquiera que tenga el código. Sin esto, un tercero entraba con el nombre
`<img src=x onerror=...>` y ejecutaba código en el teléfono de TODOS los del grupo, con acceso a
la tarjeta y a todo lo guardado. Comprobado con `nubetest`, no teórico.

**Un 200 con `{error:...}` no es un éxito.** `vaciarCola()` lo trataba como bueno: descartaba la
anotación, decía "al día", y el jugador creía que había anotado cuando en el servidor no había
nada. Si agregás una llamada, chequeá `res.error`.

**Datos personales: el repo es público.** Ya pasó una vez: había un DNI, un mail y un teléfono
reales en `PADRON`. En este repo no va ni un dato de nadie. Ni de prueba con números que
parezcan reales.

**No llames a `render()` mientras alguien escribe en un campo.** Redibujar destruye el input y
le borra lo que venía tecleando. Está comentado en el código; tocá sólo lo que cambia.

**El navegador de WhatsApp no da GPS ni deja instalar nada.** El link se comparte por ahí, así
que la app lo detecta (`EN_OTRA_APP`) y explica cómo salir a Chrome. No lo saques.

**Agregarla al teléfono va antes que nada, y en iPhone no es un detalle.** Hasta la v26 el aviso
estaba en Inicio, chico y después del alta; Mau lo vio con el QR de la reunión en la mano
(28/10/2026). Desde la v27, en un teléfono y en el navegador, lo primero es `vInstalarPrimero()`:
"Agregala a tu teléfono", con los pasos de ESE teléfono (`pasosInstalar()`) y "Ahora no" a la vista
en un iPhone 13 y en un Android de 360×640. Tres cosas para no romper. **En iPhone la app del ícono
no comparte los datos con Safari**: WebKit la guarda aparte, y al agregarla copia sólo las cookies.
El que pone su nombre en el navegador y después la agrega arranca de cero en el ícono; por eso la
pantalla dice "hacelo antes de poner tu nombre". **El botón Compartir del iPhone se mueve**: en iOS
26 quedó adentro del menú ⋯ de al lado de la dirección, y en iOS 27 en el de la izquierda. La v26
decía "Tocá Compartir abajo", que ya no era cierto. Los pasos lo describen por su dibujo
(`BOTON_DIBUJO`) y no por el lugar: si Apple lo vuelve a mover, se toca `pasosInstalar()` y nada
más. **El botón de un toque de Android no está al abrir**: Chrome manda `beforeinstallprompt` recién
cuando la persona tocó la página y la miró 30 segundos. Primero van los pasos del menú, que andan
siempre, y el botón aparece después con `pintarComoInstalar()`, que cambia sólo ese bloque: en el
alta no se llama a `render()`, porque la persona puede estar escribiendo su nombre. `appinstalled`
deja `S.seInstalo` (en Android la app instalada comparte los datos con Chrome, así que la pestaña
deja de pedirlo); "Ahora no" deja `S.instalarSalteado`, y queda el recordatorio arriba de todo en
Inicio (`bannerInstalar()`). Los dos van en `GUARDAR` y en `sanearS()`. No aparece instalada, en el
navegador de WhatsApp —que no deja instalar— ni en una computadora. `instalartest` lo cuida.

**Las tres salidas están homologadas desde la v10** (recategorización de la AAG, septiembre de
2026): yardas, rating y slope oficiales, de 18 hoyos y de cada nueve. Las negras dejaron de
tomar prestada la tabla de blancas/azules. `homologada(t)` y `teeDelHcp(t)` se quedan igual —
son las que evitan que la app invente un número si aparece una salida sin medir, acá o en otro
club. **No existe `t.sinMedir`** — era un bug: la función se llamaba `sinMedida` y cinco avisos
nunca aparecieron.

**En 9 hoyos no se divide por dos.** La regla 6.1b pide el rating y el slope DE ESE NUEVE
(`t.nueve.ida`, que no es la mitad del de 18) y la mitad del index redondeada a la décima antes
de calcular. Con index 18.0 en negras la cuenta vieja daba un golpe menos. Está en `ratingDe()`
y probado en `canchatest`.

**La tarjeta vive en dos lados a propósito.** Los números de `CLUBS_DB.trisquelia.cancha` y de
`tees` están copiados en `pruebas/canchatest.js`. Si tocás uno, tocá el otro: es el único
control que hay contra publicar una tarjeta mal cargada, y con la tabla anterior el handicap de
cancha daba hasta 4 golpes de más en la salida que usa la mayoría de los socios.

**Las yardas de la federación no coinciden con las medidas por GPS, y está bien.** La AAG mide
por la línea de juego desde una marca fija; el GPS del 5/8/2026 se tomó en línea recta. En el 1
y el 2 la recta da 30 a 47 yardas menos, en las cuatro salidas por igual. Para la TARJETA manda
la federación; para las DISTANCIAS en cancha manda la medición. No son el mismo número y no hay
que "arreglar" ninguno.

**El corte de negras es por INDEX, hasta 10.3.** Confirmado por el club el 22/9/2026. Venía de
ser el último index que jugaba con 10 de cancha en la tabla vieja —con la nueva ese lugar lo
ocupa el 11.2—, pero la regla del club es por index, así que `CORTE_NEGRAS` no se recalcula
cuando la federación revalúa la cancha. No lo "arregles" a 11.2.

**El cruce son dos filas, no una** (dibujado en la sección 6). Por cada jugador y hoyo puede
haber dos anotaciones: la suya y la de su marcador (`de` y `por`). Por eso dos teléfonos nunca
escriben la misma fila y no hay conflictos que resolver. Si alguna vez te tienta "unificar" eso
en una sola fila, estarías rompiendo lo mejor del diseño.

**Nada se borra con `delete`.** Las tres tablas tienen `borrado_en`: borrar es ponerle fecha.
Una tarjeta es la prueba de una vuelta y tiene que poder volver (`restaurar_ronda`). El único
`delete` vive en `purgar_borradas()`, que hay que correr a mano y por omisión sólo toca lo que
se borró hace más de 90 días. Si agregás una tabla, va con `borrado_en` y sin `delete`.

**El borrado tiene que VIAJAR.** Una anotación borrada se manda igual en "lo que cambió desde
X", con su `borrado_en`, y el teléfono la saca. Si sólo dejás de mandarla, el otro teléfono la
muestra para siempre. Por eso borrar toca `actualizado`.

**Toda función nueva del servidor nace abierta.** Postgres le da `execute` a `public` en cada
`create function`. Si la función no es para la app, hay que sacárselo a mano:
`revoke execute on function x() from public, anon, authenticated`. Ya pasó una vez con
`limpiar_rondas_viejas()`, que borraba rondas y cualquiera con la clave pública podía llamarla.

**Y el mock tiene que mentir igual que el servidor.** `pruebas/mocksupabase.js` imita
`esquema.sql`: si cambiás una función allá, cambiala acá, o `nubetest` va a estar probando un
servidor que no existe. Lo que `anon` no puede llamar tampoco vive en `FN` del mock — va en el
panel `/__test`.

**Una posición vieja no es tu posición.** `POS` vence a los 30 segundos (`gpsVivo()`), y todo lo
que dependa del GPS pregunta por esa función, nunca por `POS` a secas. Antes, cuando el GPS
fallaba, `POS` se quedaba con la última lectura y la app seguía diciendo "GPS ±4 m" midiendo
contra una coordenada congelada. **Dar una distancia falsa con cara de real es lo peor que puede
hacer esta app.** Y vencer no alcanza si nadie se entera: si el teléfono deja de mandar posiciones
sin avisar un error, ningún callback corre y la pantalla seguía diciendo "GPS ±5 m" con la distancia
de hace un rato (lo midió la revisión del 26/10/2026: 36 segundos después, igual). Desde la v26 hay
un **guardián** que cada cinco segundos compara `firmaGps()` con lo último que se dibujó
(`_gpsVisto`, que anota `render()`) y redibuja si cambió. Sin GPS, frente y fondo salen de la
profundidad MEDIDA de cada green (`formaHoyo(h).green.largo`), no de ±12 yardas fijas, y la
pantalla sigue diciendo "estimadas".

**Sin ubicación no se sale a jugar, pero la tarjeta nunca se bloquea.** `empezarRonda()` exige
`gpsVivo()`; `empezarRonda(true)` es la puerta explícita para anotar sin distancias. Está abajo y
en secundario a propósito. La tarjeta es el documento de la vuelta: si a alguien se le apaga el
GPS en el hoyo 12 de un torneo, no puede quedarse sin dónde anotar.

**Los nombres de `pruebas/` van sin guiones** (`nubetest.js`, no `nube-test.js`). No es capricho:
al bajar los archivos y arrastrarlos a GitHub se les caen los guiones, y la primera vez eso hizo
que subieran AL LADO de los viejos en vez de pisarlos — dos versiones desactualizadas quedaron
publicadas sin que nadie lo notara. Se usa el nombre que sobrevive al viaje.

**La app sugiere el hoyo, no lo cambia.** `hoyoDelTee()` usa las 65 coordenadas medidas a pie
para saber en qué tee está parado el socio, y `sugerenciaTee()` le propone cerrar el hoyo que
venía. **Nunca avanza sola:** Garmin lo hace y hay gente que subió tarjetas incompletas sin
enterarse. Dos números de la cancha sostienen el diseño: entre tees de hoyos distintos el par más
cercano está a **80 m** (por eso `TEE_CERCA = 30` es holgado), y el aprieto real es el green
anterior —el tee del 2 está a **25 m** del fondo del green 1—, que no se resuelve con radio sino
exigiendo estar **más cerca del tee que de cualquier green**. `teetest` corre con las coordenadas
reales: si alguien mueve una medición, la suite se entera.

**El socio no anota en el green: anota en el tee siguiente, antes de salir**, para no frenar la
cancha. Eso le da a `panelCierre` un presupuesto de veinte segundos, una mano y un guante, y de ahí
salen sus tres reglas: **entra entero sin scrollear** (medido en `cierretest`, de 360×640 para
arriba), el botón de guardar va pegado abajo (`.guardar`, `position:sticky`) y **el nav se esconde**
porque son 67px y seis blancos para salirse sin querer. Si agregás algo a esa pantalla, corré
`cierretest` y fijate qué sacás a cambio.

**El green en regulación no se pregunta: se calcula.** `girDe(h)` = `(golpes − putts) ≤ (par − 2)`.
Antes era un botón que decía "No" sin que nadie lo tocara, indistinguible de un No de verdad. Sin
putts devuelve `null` y no se guarda nada: la app no inventa.

**Guardar después de cada cambio.** Una vuelta dura cuatro horas y Android recarga la pestaña
si el teléfono se bloquea. `guardarTodo()` corre en cada `render()`. Si el `setItem` falla —sin
espacio, modo incógnito— la app avisa **una sola vez** (`SIN_LUGAR`): antes se lo tragaba en
silencio y la vuelta entera se perdía sin que nadie se enterara.

**La copia de seguridad no se lleva `trisquelia_dispositivo`.** Ese identificador es quién es
ESTE teléfono adentro de una ronda compartida, y `absorber()` lo usa para no pisar lo propio. Si
dos teléfonos tuvieran el mismo, los dos se declararían dueños de la misma tarjeta. Si agregás
una clave nueva a `localStorage`, decidí a conciencia si va en `COPIA_CLAVES` o no. Las dos de la
v25, `trisquelia_vueltas` y `trisquelia_cola_vieja`, van, y al importar **se suman en vez de
reemplazarse**: una copia de una versión anterior no las trae, y reemplazar quería decir borrar
"Mis rondas" sin avisar. Por lo mismo, "Borrar todo" se las lleva junto con la cuenta y la ronda
del grupo, y deja el modo prueba, el identificador del teléfono y lo que es del club.

---

## 6. El servidor en un diagrama

Tres tablas, y las dos decisiones que sostienen la ronda compartida se ven acá mejor que
leyendo `esquema.sql`. **Línea llena = clave foránea declarada. Línea punteada = la relación
existe, pero no como restricción de la base.**

```mermaid
erDiagram
    RONDAS ||--o{ JUGADORES : "el código que se dicta en el tee"
    RONDAS ||--o{ ANOTACIONES : "todo cuelga de la ronda"
    JUGADORES ||..o{ ANOTACIONES : "de · el score es suyo"
    JUGADORES ||..o{ ANOTACIONES : "por · éste lo anotó"
    JUGADORES |o..o| JUGADORES : "marca_a · le lleva la tarjeta"

    RONDAS {
        text codigo PK "seis letras, se dictan en voz alta"
        text club
        text cancha
        int vuelta "9 o 18"
        boolean torneo "en torneo se cruza la tarjeta"
        date fecha
        timestamptz creada
        boolean cerrada "sólo alguien del grupo puede cerrar"
        timestamptz borrado_en "null = viva"
    }

    JUGADORES {
        text id PK "lo arma el teléfono"
        text ronda FK "rondas.codigo · on delete cascade"
        text nombre "sin apellido ni DNI: no hay datos personales"
        text iniciales
        numeric index_hcp
        int hcp_cancha
        text salida "negras, mixta o damas"
        text marca_a "jugadores.id, sin FK: lo valida marcar_a()"
        timestamptz visto
        text llave "el secreto de ESE teléfono, nunca sale en ronda_estado"
        timestamptz borrado_en "null = vivo"
    }

    ANOTACIONES {
        text ronda PK,FK "rondas.codigo · on delete cascade"
        text de PK "de quién es el score"
        text por PK "quién lo anotó: por esto son DOS filas"
        int hoyo PK "1 a 18"
        int golpes "1 a 20"
        int putts "0 a 15"
        int bunker "0 a 9"
        int penal "0 a 9"
        text salida_fw "dónde quedó el drive"
        timestamptz actualizado "el reloj de la sincronización"
        timestamptz borrado_en "null = vale"
    }
```

**La clave primaria de `anotaciones` son cuatro campos, y `por` es uno.** Eso es la regla del
papel escrita en SQL: por cada jugador y cada hoyo puede haber dos filas, la suya y la de su
marcador, y como el dueño es distinto **dos teléfonos nunca escriben la misma fila**. No hay
conflictos que resolver ni "quién ganó" que decidir; el `on conflict (ronda, de, por, hoyo)`
de `anotar()` sólo pisa lo que uno mismo escribió antes. Ahí está el valor del diseño: si
alguien alguna vez propone una fila por jugador y hoyo, se pierde el cruce Y se gana el
problema de sincronización que hoy no existe.

**Las líneas punteadas son relaciones que la base NO hace cumplir.** `anotaciones.de`,
`anotaciones.por` y `jugadores.marca_a` apuntan a `jugadores.id` sin `references`. Quien lo
garantiza hoy son las funciones: `anotar()` corta con "ese jugador no está en la ronda" antes
de insertar, y `marcar_a()` hace lo mismo con el marcador. Alcanza **porque a las tablas no
llega nadie más** (ver abajo). Si algún día se abre otra puerta de escritura, esto se decide de
nuevo a conciencia; no lo "arregles" de pasada.

**A las tablas no se entra.** Tienen `row level security` prendida y **ninguna política** —que
en Neon significa todo bloqueado— más un `revoke all` para `anonymous` y `authenticated`: un
`select` directo rebota por permisos, no devuelve una lista vacía. De las trece funciones, la
app sólo puede llamar seis, todas `security definer`: `ronda_abrir`, `ronda_unirse`,
`ronda_estado`, `anotar`, `marcar_a` y `ronda_cerrar`. Las otras siete están revocadas y se
dividen en dos: `entrar_jugador`, `llave_nueva` y `recortar` son ayudantes internos que llaman
las de arriba, y `borrar_ronda`, `restaurar_ronda`, `limpiar_rondas_viejas` y `purgar_borradas`
se corren a mano desde el editor de Neon. **Una función nueva nace abierta** (Postgres le da
`execute` a `public`): si no es para la app, hay que revocarla en el mismo commit.

**`llave` está en el diagrama para que se vea que existe, no para que viaje.** Es lo único que
prueba quién sos, y `ronda_estado()` arma el JSON campo por campo justamente para no mandarla.
Si agregás una columna a `jugadores`, la pregunta es si tiene que salir o no.

**Las tres tablas terminan en `borrado_en`.** Borrar es ponerle fecha; el único `delete` de
verdad vive en `purgar_borradas()`. Los dos índices acompañan esa idea:
`jugadores_por_ronda` es parcial (`where borrado_en is null`) y `anotaciones_por_ronda` es
`(ronda, actualizado)`, que es exactamente la pregunta que hace la app cada seis segundos:
*qué cambió en esta ronda desde tal hora*.

**Y el servidor ya no son tres tablas: son diez, en tres archivos.** El diagrama de arriba es
`esquema.sql`, la ronda compartida, que es el corazón. Los otros dos se instalan después y
siguen exactamente las mismas reglas —RLS sin políticas, `revoke all`, todo por funciones
`security definer`, borrado lógico— así que no hace falta volver a dibujarlos para entenderlos:

- **`padron.sql`** · `padron`, `cuentas`, `codigos`, `pedidos`. El alta de socios. Construido y
  probado; desde la v29 la Function que manda el mail está en `alta-funcion/`, apagada hasta que
  la comisión apruebe guardar los datos.
- **`club.sql`** · `comision`, `cancha`, `avisos`. El panel: quién tiene acceso a qué, el estado
  de la cancha y las novedades. **Andando desde la v21.**

Los tres comparten `recortar()`, que vive en `esquema.sql`, y por eso ése va siempre primero.

---

## 7. Las pruebas

En `pruebas/`. Necesitan Node, Playwright y la app servida en `http://localhost:8000`:

```bash
python3 -m http.server 8000 &          # desde la carpeta del repo
node pruebas/mocksupabase.js &        # servidor falso, sólo para nubetest
node pruebas/bugs.js                   # barre TODAS las pantallas buscando null/NaN/undefined
node pruebas/test-pwa.js               # instalación y offline          (18 ✓)
node pruebas/playtest.js              # la pantalla de jugar           (23 ✓)
node pruebas/pruebatest.js            # el modo prueba                 (28 ✓)
node pruebas/nubetest.js              # dos teléfonos a la vez         (43 ✓)
node pruebas/exportar-test.js          # sacar los datos del teléfono   (11 ✓)
node pruebas/copiatest.js             # copia de seguridad             (26 ✓)
node pruebas/ubicaciontest.js         # el portón del GPS              (27 ✓)
node pruebas/cierretest.js            # cerrar el hoyo                 (43 ✓)
node pruebas/teetest.js                # el aviso al llegar al tee      (21 ✓)
node pruebas/canchatest.js             # la tarjeta y el handicap       (78 ✓)
node pruebas/identidadtest.js          # quién sos, y no inventar acuerdo (55 ✓)
node pruebas/formatest.js              # la forma medida de los hoyos   (29 ✓)
node pruebas/paneltest.js              # el portón del panel del club   (40 ✓)
node pruebas/afueratest.js             # lo que llega de afuera: club y clima (32 ✓)
node pruebas/vueltatest.js             # que no se pierda una tarjeta   (59 ✓)
node pruebas/honestotest.js            # nada inventado con cara de real (75 ✓)
node pruebas/instalartest.js           # agregarla al teléfono, primero  (46 ✓)
```

El esquema del servidor se prueba aparte, contra un Postgres de verdad — no
alcanza con el mock, porque los permisos y la migración sólo existen en
Postgres:

```bash
createdb t
psql -d t -f esquema.sql
psql -d t -f esquema.sql                    # otra vez: tiene que ser idempotente
psql -d t -f pruebas/esquematest.sql        # borrado, identidad, permisos  (61 ✓)
psql -d t -f padron.sql
psql -d t -f padron.sql                     # el alta también es idempotente
psql -d t -f pruebas/altatest.sql           # el alta de socios              (69 ✓)
psql -d t -f club.sql
psql -d t -f club.sql                       # el panel también es idempotente
psql -d t -f pruebas/clubtest.sql           # avisos y estado de cancha      (78 ✓)
psql -d t -f esquema.sql                    # otra vez: no les saca los permisos a los otros dos
psql -d t -f pruebas/limitestest.sql        # límites, tope por hora, puertas (110 ✓)
```

Para una base que ya anda (Neon), la v28 se aplica pegando `seguridad-v28.sql` una vez.

Los roles los crea el propio `esquema.sql` si faltan, así que no hay que crearlos a mano.
`padron.sql` va **después** de `esquema.sql` porque le usa `recortar()`.

`bugs.js` es el más barato y el que más encuentra: renderiza cada pantalla en una matriz de
estados (tres salidas × ronda vacía/jugando/terminada, cada solapa, el panel de cierre hoyo por
hoyo, el modo club con las cuatro personas, los siete pasos del alta) y busca `null`, `NaN`,
`undefined`, `Infinity` y `[object Object]` en el texto visible. **Corrélo después de cualquier
cambio.** Tiene que dar cero hallazgos.

`canchatest` es el control cruzado de la tarjeta: tiene la tabla oficial copiada a mano y
recalcula el handicap de cancha por su cuenta, en 18 y en 9 hoyos, en las tres salidas. Si
alguien cambia un número en `index.html` y no ahí, se enciende.

`identidadtest` es el que cuida que la app no vuelva a arrancar siendo otro: instala un
teléfono nuevo, prueba los tres atajos que antes dejaban entrar sin nombre, barre las quince
pantallas del jugador buscando un nombre de persona escrito a mano, y comprueba que a una ronda
compartida no se entre con nombre prestado.

`formatest` es el control cruzado de la cancha medida: la app calcula con una proyección plana y
la suite recalcula **todo con haversine**, que es otra matemática; si los dos caminos dan lo mismo,
el error no está en la cuenta. Tiene además un ancla externa —del tee de blancas al centro del
green del 7 nuestras coordenadas dan 403 yardas y la captura de Hole19 marcaba 402— y al final
**imprime qué greens habría que volver a medir** (hoy el 1, el 6 y el 8), que no es un error del
código sino una tarea de cancha.

`altatest` es el control del alta de socios, y su sección adversaria es la que importa: se pone
del lado del que quiere la lista de socios del club. Comprueba que al cuarto pedido del mismo DNI
la puerta conteste **exactamente lo mismo** que para un DNI inventado, que sesenta pedidos en una
hora corten para todos, y que un DNI que existe y uno que no **tarden igual** — el `crypt()` se
corre siempre, incluso cuando el código se tira a la basura, porque si sólo se corriera para los
socios de verdad la demora sería, de hecho, la respuesta.

`paneltest` es el que cuida que el panel de la comisión no se abra solo. Entra con un socio que
no está en el equipo por las **tres** puertas que existen —la dirección con `?ir=`, una pantalla
de club que quedó guardada en el teléfono, y el simulador de "ver como" puesto a mano— y las tres
tienen que rebotar. Después comprueba lo otro, que es igual de importante: que a Félix se le abran
las salidas y no los permisos, y a Chelo el padrón y no las salidas.

`vueltatest` es el que cuida que no se pierda una tarjeta. Juega de punta a punta una vuelta de
práctica y dos de torneo seguidas, recarga en el medio, termina adentro de una ronda compartida sin
señal, abre una vuelta que quedó abierta en la v24, y repite uno por uno los ataques de la
revisión adversaria del 26/10/2026: el "Jugar" del menú, la vuelta archivada dos veces, el
teléfono sin lugar, la copia de una versión anterior, la cola que el servidor rechaza para
siempre, el pedido colgado de la vuelta anterior, la copia armada con HTML y con `__proto__`, la
fecha que no existe, "Borrar todo", certificar y después cambiar un golpe. Y que la firma no
prometa una entrega que no existe. Los cinco síntomas de
la vuelta que no terminaba se midieron aparte, el mismo día, contra la v23 publicada y la v24:
aparecen los cinco en las dos, y en la v25 ninguno.

`honestotest` es el guardián de la regla más vieja: nada inventado con cara de real. Arranca un
teléfono nuevo y comprueba que la bolsa está vacía y el caddie dice "estimado"; siembra lo que
guardaba la v25 —los 368 golpes inventados con lo medido atrás— y comprueba que sólo queda lo medido;
siembra dos vueltas y comprueba cada promedio de las estadísticas contra la cuenta; mira que cada
pantalla de ejemplo lo diga arriba; toca los botones del panel dibujado y comprueba que no sale
ningún pedido al servidor, y que los avisos rápidos pregunten; recorre el alta con un DNI cualquiera;
deja vencer el GPS sin que llegue ninguna posición; juega 9 hoyos y mira el handicap; arma una ronda
compartida con un nombre con HTML; cuenta cuántas veces se carga la primera visita; y al final dibuja
todas las pantallas del socio y del panel buscando cuarenta frases de las que mentían. Contra la v25
publicada da rojo en la primera sección y se corta en la segunda (ahí no existe
`golpesDeMentira`).

`instalartest` abre la app como la abre el que escanea el QR: un iPhone, un Android con Chrome, uno
con el navegador de Samsung, un iPhone chico de 320, la app ya instalada, el navegador de WhatsApp y
una computadora. En los teléfonos lo primero tiene que ser "Agregala a tu teléfono", con los pasos de
ese teléfono y "Ahora no" a la vista. El aviso de Chrome se imita, y tiene que cambiar sólo el bloque
de los pasos, sin borrarle el nombre al que está escribiendo. "Ahora no" no vuelve a preguntar y deja
el recordatorio arriba en Inicio. Contra la v26 da rojo desde la primera comprobación.

Entre las diecisiete suites son **654 comprobaciones**, más las **61** del esquema, las **69** del
alta y las **78** del panel: **862** en total. Si alguna se pone en rojo después de un cambio
tuyo, es un bug tuyo: estaban todas en verde el 28/10/2026, con la v27. **La primera visita ya no se
recarga sola.** Hasta la v25, cuando el service worker tomaba el control por primera vez la página
se recargaba (`controllerchange` → `location.reload()`): no servía para nada —la página ya tenía el
código más nuevo—, cada pedido de la primera visita salía dos veces, y al que escaneaba el QR se le
borraba el nombre que estaba escribiendo. Ahora se recarga sólo si ya había un service worker
controlando (`habiaControl`), que es cuando llega una versión nueva. Igual, al contar pedidos de red
en una prueba, contá los NUEVOS después de que la app se asentó.
`test-pwa` es la única caprichosa, y tiene dos caprichos distintos: a
veces corta a mitad de camino por un `ERR_ABORTED` del contenedor (da 9 o 14 en vez de 18, sin
rojos), y a veces da **un** rojo, siempre el mismo: *"el atajo del ícono abre la pantalla pedida"*,
con `S.tab = home`. Ese segundo **es un bug de verdad y es viejo**: el atajo `./?ir=arranque` del
ícono a veces cae en Inicio en vez de en Empezar ronda. Se midió el 23/10/2026: 2 de 6 en la v22
y 1 de 8 en la v21 publicada, o sea que no lo trajo ningún cambio de ese día. Huele a carrera
entre el `?ir=` y algo que redibuja al arrancar; no se persiguió porque no estaba en el camino
de la presentación. Una hipótesis ya descartada, para no volver a probarla: **no** es que se borre el `?ir=` de la
dirección antes de la recarga del service worker — no hay ningún `replaceState`. En la v23 dio 1 de
14 corridas en la batería del 26/10, y en la v25 3 de 7, parecido a la v22. Ojo, que la
prueba no usa el atajo de verdad: abre `?ir=stats`, no `?ir=arranque`.

Si Playwright no encuentra Chromium solo, pásale la ruta en `CHROME_PATH`.

---

## 8. Dónde está el resto del contexto

- **El acta de las decisiones del club** está adentro de `index.html`, en el bloque de
  comentarios de arriba de `CLUBS_DB`. Reglamento, tarjeta, salidas, personas, qué está
  confirmado y qué falta. **Léelo antes de tocar cualquier dato del club, y escribí ahí cada
  decisión nueva.**
- **El plan de producto, el análisis de competencia y el detalle de cada etapa** están en el
  proyecto de Claude llamado **App Golf**: `plan-producto.md`, `bugs-corregidos.md`,
  `modo-prueba.md`, `ronda-compartida.md`.

---

## 9. Estado y qué sigue

**Anda de verdad:** la cancha de la recategorización oficial de la AAG (septiembre de 2026)
cargada y verificada —las tres salidas con yardas, rating y slope, y la valuación nueva—, las
distancias por GPS con coordenadas medidas a pie, el handicap de cancha en 18 y en 9 hoyos, la
bolsa que se autocorrige, el registro de golpes, la app instalable que funciona sin señal, el
modo prueba, y la ronda compartida entre teléfonos con el cruce de tarjetas.

**El servidor es Neon**, no Supabase: proyecto `trisquelia` (`mute-darkness-79549796`), rama
`production`, **región AWS US East 1 · Virginia**, con la Data API prendida y `esquema.sql`
corriendo adentro. Las dos direcciones ya están en `const NUBE`. Si alguna vez quedan vacías, la
app funciona igual que siempre, todo local. El porqué del cambio a Neon y lo que costó —la Data
API pide token hasta para lo público— está en `neon.md`, en el proyecto de Claude.

**Por qué Virginia y no São Paulo**, que es la región de acá: el proyecto vivió en São Paulo
hasta el 29/9/2026 y la base andaba perfecto, pero **las Functions y el Object Storage de Neon no
existen en esa región** — sólo en Ohio, Virginia, Frankfurt y Singapur. Y son justo las dos
piezas que faltan: una Function es lo único que puede mandar el mail del código del alta (Postgres
no manda mails y Neon no tiene `pg_net`), y el Object Storage es donde va a vivir la tarjeta
firmada. Se mudó con la base vacía a propósito: con los 123 socios cargados habría sido una
migración de datos personales en vez de un botón. Se pierden unos 100 ms de distancia, que en una
app que juega sin señal y sincroniza cada seis segundos no se notan.

**La v28 (15/12/2026)**, armada para la demo y la seguridad:
- **A quién marcás se elige en cualquier hoyo**, desde la hoja Grupo (`bloqueMarcar()`), y ahí se
  completan los hoyos ya jugados de esa tarjeta (`completarOtro()`). Cambiar de jugador con hoyos
  anotados pide confirmar y vacía `OTRO`. La prueba del 21/11 no cruzaba por esto.
- **Torneo deja elegir 9/18 y la salida** en el arranque (antes sólo Práctica).
- **Seguridad en la app**: el botón "marcarlo" manda la posición (`elegirAQuienMarcoN(k)`), nunca
  el id; lo que llega del servidor pasa por `jugadoresSanos()` y `anotSana()` con las mismas reglas
  que `esquema.sql`; un rechazo definitivo (400…) se saca de la cola en vez de trabarla; `rpc()`
  deja el mensaje del servidor en `e.detalle`.
- **Diseño**: avisos de dos renglones que duran según el largo; lejos de la cancha se ven las
  yardas de la tarjeta desde el tee; en el panel va primero lo que funciona y los dibujos juntos
  bajo "Lo que viene"; el inicio dice "Empezar" y el alta de socio queda como secundaria.
- **El bloque "Apuestas del grupo" sigue igual a propósito**: se decide con Mauro.

**La v29 (16/12/2026): el alta de verdad, lista pero apagada.** Mauro eligió que la cuenta del
socio sea **DNI y el mail del padrón** (sin SMS). Está todo armado y probado contra un Postgres
local, pero no se prende hasta que la comisión dé el OK para guardar DNI, mail y teléfono:
- **`alta-funcion/`** · la Neon Function del alta (`index.mjs`). Recibe `{dni}`, llama a
  `codigo_pedir()` con el rol `alta_funcion` (lo crea `alta-funcion/rol.sql`: puede llamar a esa
  función y a nada más; se crea con SQL y no desde la consola, que lo metería en
  `neon_superuser`), manda el código por Brevo **al mail que tiene el club** y devuelve sólo
  `{estado, pista}`. Sólo atiende pedidos de `https://mmdomina.github.io`. Un socio que sólo
  tiene teléfono sale como `sincontacto`. Los pasos para instalarla están en `alta-funcion/LEEME.md`.
- **`padron/preparar-padron.py`** · arma el `.sql` de carga (`padron_cargar` por socio) desde la
  planilla del club. Se niega a escribir dentro de un repositorio. `.gitignore` deja afuera
  `*.csv`, `*.xlsx` y `padron-carga*.sql`. El CSV de ejemplo tiene datos inventados.
- **La app**: `const ALTA = { url: '' }` y `ALTA_DE_PRUEBA = !ALTA.url`. **Mientras la dirección
  esté vacía todo sigue siendo la maqueta**, así que la v29 se puede subir sin prender nada. Con
  la dirección: el código se pide a la Function, se verifica con `codigo_verificar`, la cuenta
  se crea con `cuenta_crear` (nombre, socio y mail salen del padrón; el usuario es el DNI) y un
  DNI que ya tiene cuenta entra con `entrar`. La cuenta queda en `trisquelia_cuenta` (DNI y
  llave). La clave y el ticket viven sólo en memoria (`CLAVE_TXT`, `TICKET`), nunca en `S`.
- **Pruebas**: `pruebas/altafunciontest.js` (46 ✓, Function + base local + app de punta a punta,
  con un cartero de mentira) y `pruebas/altamaquetatest.js` (10 ✓, la maqueta sin cambios).
- **No está hecho**: "Olvidé la clave" y "No fui yo" siguen siendo dibujos; el código por SMS.

**La v30 (20/12/2026)**, chica: en la prueba del 19/12 "Abrir una ronda" falló con "No se pudo conectar.
Probá de nuevo" en la cancha, y desde el servidor no se veía nada (ninguna ronda nueva, `ronda_abrir`
anda como `anonymous`). El cartel ahora dice el motivo (`motivoFalla()`: sin conexión, token, o
"servidor NNN" con el mensaje) y lo mismo queda en el diagnóstico de Perfil. Prueba: `pruebas/v30fallatest.js`.

La causa de fondo de la v30 apareció el mismo día: Neon Auth tenía vacía la lista de dominios de
confianza y no le contestaba a `mmdomina.github.io`. Se agregó con el sí de Mau. **Si la app vuelve a
"no conectar", mirar primero esa lista.**

**La v31 (22/12/2026)**, estilo nuevo, el de la maqueta que Mau eligió (lienzo "Trisquelia ·
propuesta de diseño", referente Hole19). Sólo cambia el aspecto, no la lógica:
- Jugar: el plano en verde oscuro (`--mapa`), la distancia en una tarjeta blanca flotante (fondo
  arriba, centro de 62px, frente abajo), las pastillas de arriba oscuras y **una sola barra abajo**:
  `#barra` ahora tiene adentro `.bj` con las flechas, el número del hoyo grande, cómo vas y el botón
  **Anotar** (antes estaba en `.barraJugar`, que se borró). Los selectores que usa `playtest` siguen
  iguales (`#barra .fl:first-child`, `:last-child`, `.mid .h`) y la barra sigue pegada al menú.
- En todas: tarjetas sin borde con sombra (el borde queda transparente para que los avisos lo
  pinten), botones redondos, lo elegido (`.chip.on`) en verde lleno, birdie en círculo azul lleno y
  bogey en cuadrado naranja.
- **El panel de anotar sigue sin tarjetas por bloque a propósito**: con tarjetas no entraba sin
  scroll en 360×640 y 375×667 (`cierretest`). El estilo llega por los botones.
- Pruebas corridas en un runner de GitHub (Chrome del runner, rama temporal): 18 archivos, mismo
  resultado que la v30. En las dos fallan igual 1 de `nubetest` (pedir el token solo) y 5 de
  `honestotest` (el nombre de quien te marca): **vienen de antes, no de la v31**; quedan por revisar.
- Las imágenes satelitales (Esri World Imagery) quedaron para más adelante: hace falta que Mau cree
  una cuenta gratis de ArcGIS Location Platform. La maqueta está en el lienzo, tablero 4.

**Lo próximo, en orden:**

1. **Jugar 18 hoyos con el modo prueba prendido.** Es el paso que sigue pendiente desde el
   principio y el que más va a enseñar. Nada de lo construido vio una cancha todavía. **Con la
   v26 o más nueva**: hasta la v24 la segunda vuelta arrancaba con la tarjeta de la primera y la
   ronda compartida no se soltaba nunca, y hasta la v25 la bolsa medía el último palo de cada hoyo
   hasta el tee siguiente y un GPS que dejaba de mandar seguía diciendo "±5 m". La guía está en
   `prueba-18-hoyos.md`, en el proyecto de Claude.
2. Firma y entrega: que la tarjeta firmada le llegue de verdad al club.
3. Cuentas de verdad: padrón real y verificación por DNI. Con la llave por teléfono ya nadie
   puede anotar en la tarjeta de otro ni suplantarlo, y desde la v14 nadie entra a una ronda sin
   haber escrito su nombre, pero ese nombre lo elige la persona: cualquiera con el código sigue
   pudiendo **sumarse** con el nombre que quiera. Para un torneo oficial hace falta que el que
   entra sea un socio verificado contra el padrón.
4. ~~El panel de la comisión, funcionando contra el servidor.~~ **Andando desde la v21**: llave
   por puesto, estado de cancha y avisos contra Neon, probado el 23/10/2026 cerrando la cancha
   desde una computadora y viéndolo en un teléfono sin llave. Lo que queda: dos de los ocho
   permisos —`result` y `admin`— **no tienen nada detrás** (en el servidor sólo se verifican
   `avisos` y `cancha`), y no hay notificaciones: un aviso se ve al abrir la app, el teléfono
   no suena.

**El lunes 26/10/2026 (o el martes 27) se le presenta a la comisión** con un PDF y desde el
teléfono de Mauro, sin repartir llaves. La condición que se propone para abrirla a los socios es
una sola y concreta: **que salga limpia una vuelta de 18 hoyos con dos teléfonos.** (Si estás
leyendo esto después de esa fecha, lo que la comisión haya dicho va acá.) Desde la v27, el que
escanea el QR ve primero cómo agregarla al teléfono: para la demo alcanza con "Ahora no, seguir en
el navegador" y después "Empezar" (desde la v28; antes era "Ya tengo cuenta · entrar"). La reunión se corrió
a más adelante en la semana. La v25 se publicó el 26/10 a la noche, y la v26 —la que saca lo
inventado de todas las pantallas— es la que conviene tener arriba para la reunión: si alguien
escanea el QR, recorre la app solo. El PDF y el guion se rehacen contra la v26. El PDF y la lista de lo que el
verificador encontró están en el proyecto de Claude, en `presentacion-comision.md`.
5. ~~Rating y slope oficiales de las tres salidas.~~ **Resueltos en la v10**, y el club cerró
   las dos preguntas que quedaban el 22/9/2026: la tarjeta de papel nueva **ya está impresa**
   (el papel y la app coinciden) y el corte para salir de negras es **por index, hasta 10.3**.
   De la cancha no queda nada abierto con el club.
6. Medir el tee de damas del 18 con `medir.html`: es el único punto de la cancha sin medir.
7. **Volver a medir los greens 1, 6 y 8.** Los tres tienen el punto del centro sospechoso: en el 1
   y el 6 está empujado contra el fondo (13 y 14 yardas del frente contra 7 y 5 del fondo, cuando
   en los demás está partido al medio) y en el 8 está corrido 3,1 yardas al costado del eje
   frente-fondo. El del 6 lo confirmó la prueba en cancha del 24/9: la app dijo 163 donde la estaca
   decía 150. `formatest` los lista al final cada vez que corre.

**Abierto y conocido**, sin apuro pero sin olvidarlo:

- **"Mis rondas" vive en un solo teléfono.** No viaja al servidor: la copia de seguridad es lo
  único que la saca de ahí.
- **La entrega de la tarjeta firmada al club no está construida.** Desde la v25 la pantalla de
  firma lo dice y desde la v26 también el arranque del torneo; hasta la v24 prometían "le llegan a
  Félix al toque, sin caminar hasta la secretaría".
- **Las estadísticas son pocas**: las que se pueden sacar de "Mis rondas" (promedios, mejor vuelta,
  fairways, greens, putts). Strokes gained, el patrón del driver, el embocado por distancia, la
  historia del index y el plan de práctica necesitan datos que la app no guarda, y lo dicen.
- En un teléfono solo nadie llena `MARCA` (ver "Vacío no es coincide").
- El atajo del ícono que a veces cae en Inicio (ver las pruebas).

**Personas:** Mauro Domina (admin), Félix Córdoba (pro y oficial de reglas; salidas y
resultados), Chelo Caballero (avisos, cancha, padrón, cuotas), Daniel Rodríguez (torneos).
