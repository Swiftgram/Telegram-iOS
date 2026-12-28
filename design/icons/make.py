"""Draws the app icons as SVG, and as PNG with Microsoft Edge (Windows). Usage: python make.py"""
import subprocess, tempfile
from pathlib import Path
out = Path(__file__).resolve().parent; work = Path(tempfile.mkdtemp())
EDGE = next(p for p in ['C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe', 'C:/Program Files/Microsoft/Edge/Application/msedge.exe'] if Path(p).exists())
DEFS = '''<defs>
<radialGradient id="bg" gradientUnits="userSpaceOnUse" cx="512" cy="500" r="720"><stop offset="0" stop-color="#7a0713"/><stop offset=".45" stop-color="#2c0308"/><stop offset="1" stop-color="#050001"/></radialGradient>
<linearGradient id="f1" x1="0" y1="1" x2="0" y2="0"><stop offset="0" stop-color="#d40a1c"/><stop offset="1" stop-color="#6d0410"/></linearGradient>
<linearGradient id="f2" x1="0" y1="1" x2="0" y2="0"><stop offset="0" stop-color="#ff4a4a"/><stop offset=".5" stop-color="#ff1428"/><stop offset="1" stop-color="#d00a1c"/></linearGradient>
<linearGradient id="body" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#1d0206"/><stop offset="1" stop-color="#000"/></linearGradient>
<filter id="b" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="34"/></filter>
<filter id="s" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="13"/></filter>
</defs><rect width="1024" height="1024" fill="url(#bg)"/>'''

TAPER = False
def tongue(x, y, w, h, lean):
    return (f'M{x-w} {y} C{x-w*1.5} {y-h*.38} {x-w*.1+lean*1.3} {y-h*.5} {x+lean} {y-h} '
            f'C{x+lean+w*.35} {y-h*.66} {x+w*1.5} {y-h*.42} {x+w} {y} ' + (f'Q{x+w*.8-lean*.4} {y+h*.2} {x-lean*.9} {y+h*.36} Q{x-w*.8-lean*.4} {y+h*.2} {x-w} {y} Z' if TAPER else 'Z'))

def flames(items):
    """items: x, base y, half width, height, lean."""
    r = []
    big = ' '.join(tongue(*i) for i in items)
    r.append(f'<path d="{big}" fill="#ff1428" opacity=".7" filter="url(#b)"/><path d="{big}" fill="url(#f1)"/>')
    r.append('<path d="%s" fill="url(#f2)"/>' % ' '.join(tongue(x, y, w*.66, h*.74, l*.7) for x, y, w, h, l in items))
    r.append('<path d="%s" fill="#fff"/>' % ' '.join(tongue(x, y, w*.28, h*.42, l*.35) for x, y, w, h, l in items))
    return ''.join(r)

def glow(d, fill='#fff', halo='#ff1428'):
    return f'<path d="{d}" fill="{halo}" stroke="{halo}" stroke-width="26" stroke-linejoin="round" filter="url(#s)"/><path d="{d}" fill="{fill}"/>'

def poly(points): return 'M' + ' L'.join(f'{x:.1f} {y:.1f}' for x, y in points) + ' Z'

def ghost():
    body = ('M262 500 C262 330 372 262 512 262 C652 262 762 330 762 500 L786 900 L712 822 L656 934 L584 838 L512 960 '
            'L440 838 L368 934 L312 822 L238 900 Z')
    eyes = 'M318 432 L482 540 Q396 566 344 512 Z M706 432 L542 540 Q628 566 680 512 Z'
    n = 8; xs = [322 + 380*i/(2*n) for i in range(2*n+1)]
    arc = lambda x, base, depth: base + depth*(1-((x-512)/190)**2)
    top = [(x, arc(x, 606, 40) + (0 if i % 2 == 0 else 30)) for i, x in enumerate(xs)]
    bottom = [(x, arc(x, 612, 118) - (0 if i % 2 else 34*(1-abs((x-512)/190)**3))) for i, x in enumerate(xs)]
    mouth = poly(top + bottom[::-1])
    fl = flames([(322, 400, 62, 210, -70), (420, 330, 74, 270, -30), (520, 310, 80, 290, 34), (622, 332, 72, 262, 40), (708, 404, 60, 220, 84)])
    return fl + f'<path d="{body}" fill="#ff1428" filter="url(#b)" opacity=".8"/><path d="{body}" fill="url(#body)" stroke="#ff1428" stroke-width="14" stroke-linejoin="round"/>' + glow(eyes) + glow(mouth)

def letter():
    z = 'M214 372 L826 340 L790 470 L470 736 L818 716 L770 872 L196 896 L236 760 L548 500 L268 514 Z'
    fl = flames([(290, 410, 66, 210, -60), (400, 404, 80, 290, -20), (524, 398, 86, 330, 40), (646, 392, 78, 270, 40), (750, 386, 58, 220, 84)])
    cut = '<path d="M196 896 L236 760 L392 630 L330 896 Z M826 340 L790 470 L640 595 L700 347 Z" fill="#ff1428"/>'
    teeth = [(250 + 38*i, (800 if i % 2 else 846) - 1.5*i) for i in range(15)]
    face = ('<path d="M286 404 L462 474 Q372 512 312 462 Z M716 384 L548 470 Q640 500 694 446 Z" fill="#000"/>'
            '<path d="%s" fill="none" stroke="#000" stroke-width="17" stroke-linejoin="miter"/>' % poly(teeth)[:-2])
    return fl + f'<path d="{z}" fill="#000" stroke="#000" stroke-width="52" stroke-linejoin="miter"/>' + glow(z) + cut + face


def jet():
    half = [(0, -430), (44, -250), (74, -130), (350, 130), (350, 200), (120, 176), (104, 250), (196, 340), (196, 392), (0, 322)]
    hull = poly(half + [(-x, y) for x, y in half[-2:0:-1]])
    lines = 'M0 -250 L34 -120 L0 -40 L-34 -120 Z M74 -130 L58 176 L104 250 M-74 -130 L-58 176 L-104 250'
    tube = lambda d: (f'<path d="{d}" stroke="#ff1428" stroke-width="54" filter="url(#b)"/><path d="{d}" stroke="#ff1428" stroke-width="34" filter="url(#s)"/>'
                      f'<path d="{d}" stroke="#ff1428" stroke-width="26"/><path d="{d}" stroke="#fff" stroke-width="10"/>')
    fire = f'<g transform="translate(0 300) scale(1 -1)">{flames([(-48, 0, 34, 190, -22), (48, 0, 34, 190, 22), (0, 0, 44, 270, 0)])}</g>'
    return f'<g transform="translate(540 478) rotate(38) scale(.98)">{fire}<path d="{hull}" fill="#0a0002"/><g fill="none" stroke-linejoin="round" stroke-linecap="round">{tube(hull+' '+lines)}</g></g>'

def star():
    from math import sin, cos, pi
    c = (512, 560); p = [(c[0]+r*sin(i*pi/4), c[1]-r*cos(i*pi/4)) for i in range(8) for r in [400 if i % 2 == 0 else 124]]
    facets = ''
    for i in range(0, 8, 2):
        facets += f'<path d="{poly([c, p[i-1], p[i]])}" fill="#fff"/><path d="{poly([c, p[i], p[i+1]])}" fill="#ff1428"/>'
    fl = flames([(292, 540, 60, 230, -70), (392, 520, 76, 330, -50), (632, 520, 76, 330, 50), (732, 540, 60, 230, 70)])
    d = poly(p)
    return fl + f'<path d="{d}" fill="#0a0002" stroke="#0a0002" stroke-width="44" stroke-linejoin="round"/><path d="{d}" fill="#ff1428" stroke="#ff1428" stroke-width="16" filter="url(#s)"/>' + facets

def demon():
    # Rough edges, as if painted.
    rough = ('<filter id="r" x="-10%" y="-10%" width="120%" height="120%"><feTurbulence type="fractalNoise" baseFrequency=".022" numOctaves="3" seed="7"/>'
             '<feDisplacementMap in="SourceGraphic" scale="34" xChannelSelector="R" yChannelSelector="G"/></filter>')
    global TAPER
    TAPER = True
    fl = flames([(214, 560, 62, 330, -74), (300, 520, 84, 400, -60), (404, 490, 92, 420, -10), (512, 470, 92, 440, 26),
                 (620, 490, 92, 430, 20), (724, 520, 84, 400, 66), (810, 560, 62, 340, 84)])
    TAPER = False
    mask = ('M226 418 L420 500 L452 404 L512 330 L572 404 L604 500 L798 418 L806 560 L742 700 L690 770 L664 868 L622 800 L590 942 L548 830 '
            'L512 972 L474 830 L440 930 L404 800 L362 876 L334 770 L282 700 L218 560 Z')
    cracks = 'M150 262 L186 372 L232 470 L238 560 L196 480 L160 380 Z M874 262 L838 372 L792 470 L786 560 L828 480 L864 380 Z'
    eyes = 'M268 468 L470 566 Q426 604 366 590 Q300 566 268 468 Z M756 468 L554 566 Q598 604 658 590 Q724 566 756 468 Z'
    n = 9; xs = [242 + 540*i/(2*n) for i in range(2*n+1)]
    arc = lambda x, base, depth: base + depth*(1-((x-512)/270)**2)
    top = [(x, arc(x, 586, 84) + (0 if i % 2 == 0 else 46)) for i, x in enumerate(xs)]
    long = [0, 0, 8, 34, 10, 58, 14, 30, 24, 84, 20, 34, 10, 62, 14, 30, 8, 0, 0]
    bottom = [(x, arc(x, 594, 124) + long[i]) for i, x in enumerate(xs)]
    return (f'<defs>{rough}</defs><g filter="url(#r)"><g transform="translate(17 17)">{fl}'
            f'<path d="{mask}" fill="#ff1428" filter="url(#b)" opacity=".75"/><path d="{mask}" fill="url(#body)"/>'
            f'{glow(cracks)}{glow(eyes)}{glow(poly(top + bottom[::-1]))}</g></g>')

ICONS = {'demon': demon, 'z': letter, 'ghost': ghost, 'jet': jet, 'star': star}
def shot(html, png, w, h):
    f = work / (Path(png).stem + '.html'); f.write_text(html, encoding='utf-8')
    subprocess.run([EDGE, '--headless=new', '--disable-gpu', '--hide-scrollbars', f'--user-data-dir={work/"edge"}', f'--window-size={w},{h}', f'--screenshot={png}', f.as_uri()], check=True, capture_output=True, timeout=50)
svgs = {}
for name, draw in ICONS.items():
    svgs[name] = f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">{DEFS}{draw()}</svg>'
    (out / f'{name}.svg').write_text(svgs[name], encoding='utf-8')
    shot(f'<body style="margin:0;background:#000">{svgs[name].replace("<svg ", "<svg style=display:block ")}', out / f'{name}.png', 1024, 1024)
u = {n: (out / f'{n}.png').as_uri() for n in ICONS}
row = lambda s, bg: f'<div style="display:flex;gap:40px;align-items:center;justify-content:center;padding:24px;background:{bg}">' + ''.join(f'<img src="{u[n]}" width={s} height={s} style="border-radius:22.5%">' for n in ICONS) + '</div>'
half = lambda bg: f'<div style="flex:1;background:{bg}">{row(120, bg)}{row(60, bg)}</div>'
shot(f'<body style="margin:0;background:#1c1c20">{row(290, "#1c1c20")}<div style="display:flex">{half("#e9e9ee")}{half("#1c1c20")}</div>', out / 'preview.png', 1640, 620)
