#!/usr/bin/env python3
"""Genera el logo de Wareorders: SVG en marca/, iconos PNG de la web y las fuentes de los iconos de las apps.

Uso: python3 herramientas/marca/generar.py   (necesita Playwright con Chromium)
Con --simbolo escribe solo el <symbol> que va en web/index.html.
Los iconos de las apps salen después con: npx tauri icon app-icon.json
"""
import math, pathlib, sys

RAIZ = pathlib.Path(__file__).resolve().parents[2]
TINTA, AMBAR, GRIS = '#1C2733', '#FFB23E', '#A9B5C1'
AMBAR_CLARO, GRIS_CLARO = '#E08A00', '#5E6C7A'   # sobre fondo blanco

W = 'M71 5 L61 33 C58 43 65 46 70 39 L77 29.5 C80 26 82 26 82.5 30 L83.5 38 C84.5 46 91 45 95 38 L112 5'
# Letras de un solo trazo: (ancho, trazo), con la línea base en y=0
LETRAS = {
    'a': (24, 'M20 -10 C20 -23 1 -23 1 -10 C1 3 20 3 20 -10 M20 -20 L20 0'),
    'r': (15, 'M1 -20 L1 0 M1 -10 C2 -17 7 -21 13 -19.5'),
    'e': (23, 'M1.5 -10.5 L19.5 -10.5 C19.5 -23.5 1 -23.5 1 -10 C1 3 14 2.5 18.5 -4.5'),
    'o': (24, 'M20.5 -10 C20.5 3.3 1 3.3 1 -10 C1 -23.3 20.5 -23.3 20.5 -10 Z'),
    'd': (25, 'M20 -10 C20 -23 1 -23 1 -10 C1 3 20 3 20 -10 M20 -35 L20 0'),
    's': (16, 'M14 -16.5 C10 -22 1 -20.5 1.5 -15 C2 -9 14.5 -11.5 14.5 -5 C14.5 1.5 4 1.5 .5 -3.5'),
}


def trazo(d, color, ancho, extra=''):
    return f'<path d="{d}" fill="none" stroke="{color}" stroke-width="{ancho}" stroke-linecap="round" stroke-linejoin="round"{extra}/>'


def marca(blanco, ambar, compacta=False, w=9, hueco=None):
    """La W (horquillas), el timón con asa triangular y la rueda en el codo.

    El hueco alrededor de la rueda es transparente (máscara) o, si se da `hueco`, de ese color.
    """
    cx, cy, hx, hy, largo, medio, q = (58, 68, 35, 36, 20, 13, 8) if compacta else (57, 66, 31, 31, 22, 13, 7)
    dx, dy = hx - cx, hy - cy
    n = math.hypot(dx, dy); dx, dy = dx / n, dy / n
    a = (hx + largo * dx - medio * dy, hy + largo * dy + medio * dx)
    b = (hx + largo * dx + medio * dy, hy + largo * dy - medio * dx)
    asa = f'M{hx} {hy} L{a[0]:.1f} {a[1]:.1f} L{b[0]:.1f} {b[1]:.1f} Z'
    timon = trazo(f'M80 34 L{cx} {cy} L{hx} {hy}', ambar, q)
    if hueco:
        timon += f'<circle cx="{cx}" cy="{cy}" r="12.5" fill="{hueco}"/>'
    else:
        timon = ('<mask id="ware-hueco" maskUnits="userSpaceOnUse" x="-20" y="-20" width="160" height="120">'
                 f'<rect x="-20" y="-20" width="160" height="120" fill="#fff"/><circle cx="{cx}" cy="{cy}" r="12.5" fill="#000"/></mask>'
                 f'<g mask="url(#ware-hueco)">{timon}</g>')
    return (timon + trazo(asa, ambar, q - .5)
            + f'<circle cx="{cx}" cy="{cy}" r="6.35" fill="none" stroke="{ambar}" stroke-width="6.3"/>' + trazo(W, blanco, w))


def nombre(c1, c2):
    x, o = 0, ''
    for i, ch in enumerate('areorders'):
        ancho, d = LETRAS[ch]
        o += trazo(d, c1 if i < 3 else c2, 6, f' transform="translate({x} 0)"')
        x += ancho + 4
    return f'<g transform="translate(113 43) skewX(-14)">{o}</g>'


CAJA = '0 -3 336 82'


def logo(c1, ambar, c2):
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{CAJA}" role="img" aria-label="Wareorders">{marca(c1, ambar)}{nombre(c1, c2)}</svg>\n'


def icono(fondo=TINTA, radio=0, escala=.74, w=9.5, tinta=None):
    """escala .74 llena el icono; .6 deja sitio para los recortes redondos de Android."""
    f = f'<rect width="100" height="100" rx="{radio}" fill="{fondo}"/>' if fondo else ''
    g = marca(tinta or '#fff', tinta or AMBAR, True, w)
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100">{f}<g transform="translate({50 - 64.2 * escala:.2f} {50 - 40 * escala:.2f}) scale({escala})">{g}</g></svg>\n'


def simbolo():
    return f'<symbol id="ware-logo" viewBox="{CAJA}">{marca("#fff", AMBAR, hueco=TINTA)}{nombre("#fff", GRIS)}</symbol>'


if __name__ == '__main__':
    if '--simbolo' in sys.argv:
        print(simbolo()); sys.exit()
    m = RAIZ / 'marca'; m.mkdir(exist_ok=True)
    svgs = {'logo-fondo-oscuro': logo('#fff', AMBAR, GRIS), 'logo-fondo-claro': logo(TINTA, AMBAR_CLARO, GRIS_CLARO),
            'logo-una-tinta': logo(TINTA, TINTA, TINTA), 'logo-una-tinta-blanco': logo('#fff', '#fff', '#fff'),
            'icono': icono(radio=22.5), 'icono-cuadrado': icono(escala=.6)}
    for n, s in svgs.items():
        (m / f'{n}.svg').write_text(s, encoding='utf-8')
    png = [(svgs['icono'], 192, 'web/icon-192.png'), (svgs['icono'], 512, 'web/icon-512.png'),
           (svgs['icono-cuadrado'], 512, 'web/icon-maskable-512.png'), (icono(escala=.72), 180, 'web/icon-apple-180.png'),
           (icono(radio=22.5, w=11), 48, 'web/icon-48.png'),
           (svgs['icono'], 1024, 'app-icon.png'), (icono(None, escala=.52), 1024, 'marca/app-icon-frente.png'),
           (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1 1"><rect width="1" height="1" fill="{TINTA}"/></svg>', 1024, 'marca/app-icon-fondo.png'),
           (icono(None, escala=.52, tinta='#fff'), 1024, 'marca/app-icon-mono.png')]
    from playwright.sync_api import sync_playwright
    with sync_playwright() as p:
        nav = p.chromium.launch(); pag = nav.new_page()
        for s, px, ruta in png:
            pag.set_viewport_size({'width': px, 'height': px})
            pag.set_content(f'<style>body{{margin:0}}svg{{display:block;width:{px}px;height:{px}px}}</style>{s}')
            pag.screenshot(path=str(RAIZ / ruta), omit_background=True)
        pag.set_viewport_size({'width': 2016, 'height': 492})
        for n in ('logo-fondo-oscuro', 'logo-fondo-claro'):
            pag.set_content(f'<style>body{{margin:0}}svg{{display:block;width:2016px;height:492px}}</style>{svgs[n]}')
            pag.screenshot(path=str(m / f'{n}.png'), omit_background=True)
        nav.close()
