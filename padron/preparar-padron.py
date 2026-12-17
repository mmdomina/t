#!/usr/bin/env python3
"""
TRISQUELIA · PREPARAR EL PADRÓN PARA CARGARLO EN NEON

Toma la planilla de socios que da el club (CSV) y arma un archivo .sql con
una línea `select padron_cargar(...)` por socio, para pegar en el SQL Editor
de Neon. Corre en la computadora de quien lo carga; no se conecta a nada.

    python3 preparar-padron.py socios.csv            -> padron-carga.sql
    python3 preparar-padron.py socios.csv -o otro.sql

DATOS PERSONALES (ley 25.326)
El CSV y el .sql que sale tienen DNI, nombre, mail y teléfono de personas
reales. NINGUNO de los dos va al repositorio ni se manda por chat o mail.
Se cargan, se comprueba la carga y se borran de la computadora. Si este
programa ve que la salida cae dentro de una carpeta con git, se niega.

COLUMNAS
Reconoce los encabezados más comunes, sin importar mayúsculas ni acentos:
  dni / documento / nro documento
  apellido
  nombre / nombres
  mail / email / correo / e-mail
  telefono / tel / celular / movil
  socio / nro socio / numero de socio
También acepta una sola columna "apellido y nombre" / "nombre completo"
con el formato "Apellido, Nombres".
"""
import argparse, csv, io, os, re, sys, unicodedata

ALIAS = {
    'dni':      ['dni', 'documento', 'nro documento', 'numero de documento', 'nro doc', 'doc'],
    'apellido': ['apellido', 'apellidos'],
    'nombres':  ['nombre', 'nombres'],
    'completo': ['apellido y nombre', 'apellido y nombres', 'nombre completo', 'socio nombre', 'nombre y apellido'],
    'mail':     ['mail', 'email', 'e-mail', 'correo', 'correo electronico'],
    'tel':      ['telefono', 'tel', 'celular', 'movil', 'whatsapp'],
    'socio':    ['socio', 'nro socio', 'numero de socio', 'n socio', 'nro de socio'],
}
MAIL = re.compile(r'^[^@\s,;]+@[^@\s,;]+\.[a-z]{2,}$', re.I)


def llano(t):
    t = unicodedata.normalize('NFKD', str(t or '')).encode('ascii', 'ignore').decode()
    return re.sub(r'[^a-z0-9 ]+', ' ', t.lower()).strip().replace('  ', ' ')


def columnas(encabezado):
    mapa = {}
    for i, h in enumerate(encabezado):
        h2 = llano(h)
        for campo, nombres in ALIAS.items():
            if campo not in mapa and h2 in nombres:
                mapa[campo] = i
    return mapa


def sql(v):
    """Literal SQL: null o 'texto' con las comillas dobladas."""
    if v is None or v == '':
        return 'null'
    return "'" + str(v).replace("'", "''") + "'"


def limpiar_tel(t):
    """Deja sólo dígitos. Seis dígitos sueltos son dudosos: pueden ser un fijo
    viejo de la ciudad o un celular sin característica. No se descartan, pero
    la base no les manda código hasta que alguien los confirme."""
    d = re.sub(r'\D', '', t or '')
    if not d:
        return None, False
    if d.startswith('54'):
        d = d[2:]
    if d.startswith('0'):
        d = d[1:]
    return d, len(d) <= 7


def dentro_de_git(ruta):
    d = os.path.dirname(os.path.abspath(ruta))
    while True:
        if os.path.exists(os.path.join(d, '.git')):
            return d
        arriba = os.path.dirname(d)
        if arriba == d:
            return None
        d = arriba


def leer(ruta):
    crudo = open(ruta, 'rb').read()
    for cod in ('utf-8-sig', 'cp1252', 'latin-1'):
        try:
            texto = crudo.decode(cod)
            break
        except UnicodeDecodeError:
            continue
    try:
        dialecto = csv.Sniffer().sniff(texto[:4096], delimiters=',;\t')
    except csv.Error:
        dialecto = csv.excel
    return list(csv.reader(io.StringIO(texto), dialecto))


def main(argv=None):
    a = argparse.ArgumentParser(description='Arma el .sql para cargar el padrón en Neon.')
    a.add_argument('csv')
    a.add_argument('-o', '--salida', default='padron-carga.sql')
    a.add_argument('--permitir-git', action='store_true', help=argparse.SUPPRESS)
    o = a.parse_args(argv)

    repo = dentro_de_git(o.salida)
    if repo and not o.permitir_git:
        print(f'No escribo datos personales dentro de un repositorio ({repo}).\n'
              f'Elegí otra carpeta con -o, por ejemplo -o ~/Escritorio/padron-carga.sql',
              file=sys.stderr)
        return 2

    filas = leer(o.csv)
    if not filas:
        print('El CSV está vacío.', file=sys.stderr)
        return 1
    m = columnas(filas[0])
    if 'dni' not in m or not ({'apellido', 'nombres'} <= m.keys() or 'completo' in m):
        print('No encuentro las columnas. Hacen falta DNI y apellido/nombre.\n'
              f'Encabezados que vi: {filas[0]}', file=sys.stderr)
        return 1

    def campo(f, k):
        i = m.get(k)
        return f[i].strip() if i is not None and i < len(f) else ''

    lineas, vistos = [], {}
    sin_mail, tel_solo, dudosos, malos, repetidos, mail_raro = [], [], 0, [], [], []
    for n, f in enumerate(filas[1:], start=2):
        if not any(c.strip() for c in f):
            continue
        dni = re.sub(r'\D', '', campo(f, 'dni'))
        if len(dni) < 7 or len(dni) > 8:
            malos.append(n)
            continue
        if dni in vistos:
            repetidos.append((n, vistos[dni]))
            continue
        vistos[dni] = n
        ape, nom = campo(f, 'apellido'), campo(f, 'nombres')
        if (not ape or not nom) and 'completo' in m:
            c = campo(f, 'completo')
            ape, _, nom = c.partition(',') if ',' in c else (c, '', '')
            ape, nom = ape.strip(), nom.strip()
        if not ape:
            malos.append(n)
            continue
        mail = campo(f, 'mail').lower() or None
        if mail and not MAIL.match(mail):
            mail_raro.append(n)
            mail = None
        tel, dudoso = limpiar_tel(campo(f, 'tel'))
        if not mail:
            (tel_solo if tel else sin_mail).append(n)
        if dudoso:
            dudosos += 1
        socio = campo(f, 'socio') or None
        lineas.append('select padron_cargar(%s, %s, %s, %s, %s, %s, %s);' % (
            sql(dni), sql(ape.title() if ape.isupper() else ape),
            sql((nom.title() if nom.isupper() else nom) or '-'),
            sql(mail), sql(tel), 'true' if dudoso else 'false', sql(socio)))

    with open(o.salida, 'w', encoding='utf-8') as s:
        s.write('-- PADRÓN DEL CLUB · DATOS PERSONALES · NO VA AL REPOSITORIO\n')
        s.write('-- Pegar entero en el SQL Editor de Neon y correr. Después, borrar este archivo.\n')
        s.write('begin;\n')
        s.write('\n'.join(lineas))
        s.write('\ncommit;\n')
        s.write('-- Comprobación: tiene que dar %d.\n' % len(lineas))
        s.write("select count(*) as socios_activos from padron where activo;\n")
    try:
        os.chmod(o.salida, 0o600)
    except OSError:
        pass

    print(f'Listo: {len(lineas)} socios en {o.salida}')
    print(f'  con mail: {len(lineas) - len(sin_mail) - len(tel_solo)}')
    if tel_solo:
        print(f'  sólo con teléfono (no reciben código por mail): {len(tel_solo)} · filas {tel_solo}')
    if sin_mail:
        print(f'  sin mail ni teléfono: {len(sin_mail)} · filas {sin_mail}')
    if mail_raro:
        print(f'  mail mal escrito, quedó vacío: {len(mail_raro)} · filas {mail_raro}')
    if dudosos:
        print(f'  teléfonos cortos (dudosos): {dudosos}')
    if malos:
        print(f'  filas salteadas por DNI o apellido inválido: {malos}')
    if repetidos:
        print('  DNI repetidos, quedó la primera: ' + ', '.join(f'fila {a} (igual a {b})' for a, b in repetidos))
    print('Recordá: este archivo tiene datos personales. Cargalo y borralo.')
    return 0


if __name__ == '__main__':
    sys.exit(main())
