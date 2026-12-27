import json, re, os
HERE = os.path.dirname(os.path.abspath(__file__))
W = '#fff'; D = '#3A2A2A'; C = '#FF7A59'; Y = '#FFC94D'; R = '#E0413A'

def st(d, w=14, col=W, cap='round', join='round'):
    return f'<path d="{d}" fill="none" stroke="{col}" stroke-width="{w}" stroke-linecap="{cap}" stroke-linejoin="{join}"/>'
def rect(x, y, w, h, f, rx=0, extra=''):
    return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{rx}" fill="{f}"{extra}/>'
def circ(x, y, r, f, extra=''):
    return f'<circle cx="{x}" cy="{y}" r="{r}" fill="{f}"{extra}/>'
def star(x, y, s, f=Y):
    return f'<path transform="translate({x} {y}) scale({s})" fill="{f}" d="M0 -82 Q11.5 -11.5 82 0 Q11.5 11.5 0 82 Q-11.5 11.5 -82 0 Q-11.5 -11.5 0 -82Z"/>'
def text(x, y, t, size=110, f=R, rot=0):
    return f'<text x="{x}" y="{y}" font-size="{size}" font-weight="900" fill="{f}" font-family="Nunito, system-ui, sans-serif" transform="rotate({rot} {x} {y})">{t}</text>'
def g(inner, t):
    return f'<g transform="{t}">{inner}</g>'

LX = (450, 574)   # centri delle lenti
CY = 650
def frames(fill=W):
    o = ''
    for cx in LX:
        o += rect(cx - 48, CY - 42, 96, 84, fill, 22, f' stroke="{Y}" stroke-width="10"')
    return o + st("M498 648 H526", 10, Y)
def pup(dx=2, dy=4, s=34, which=(0, 1)):
    o = ''
    for i in which:
        cx = LX[i]
        o += rect(cx - s / 2 + dx, CY - s / 2 + dy, s, s, D, s * 0.27) + rect(cx + dx + s / 2 - 14, CY + dy - s / 2 + 5, 10, 10, W, 3)
    return o
def arc_up(i):    # occhio chiuso felice ^
    cx = LX[i]; return st(f"M{cx-24} {CY+12} Q{cx} {CY-22} {cx+24} {CY+12}", 11, D)
def arc_down(i):  # occhio chiuso che dorme
    cx = LX[i]; return st(f"M{cx-24} {CY-4} Q{cx} {CY+22} {cx+24} {CY-4}", 11, D)
blush = rect(366, 712, 34, 18, C, 7, ' opacity="0.85"') + rect(624, 712, 34, 18, C, 7, ' opacity="0.85"')
smile = st("M474 722 V734 Q474 752 492 752 H532 Q550 752 550 734 V722")
flat = st("M490 744 H534")
big = f'<path d="M460 716 H564 V734 Q564 768 530 768 H494 Q460 768 460 734 Z" fill="{C}"/>' + rect(460, 716, 104, 16, W, 5)
oh = rect(484, 718, 56, 46, C, 12)
wavy = st("M472 746 Q486 730 500 746 T528 746 T556 746", 12)
frown = st("M476 754 V744 Q476 728 492 728 H532 Q548 728 548 744 V754")
def brow(i, tilt):
    cx = LX[i]; return st(f"M{cx-38} {586+tilt} L{cx+38} {586-tilt}", 12)
def waves(x, sign):
    return ''.join(st(f"M{x+sign*k*30} {620-k*14} Q{x+sign*(k*30+22)} 660 {x+sign*k*30} {700+k*14}", 10, R) for k in range(3))
heart = lambda cx: f'<path transform="translate({cx} {CY-2}) scale(2.3)" fill="{R}" d="M0 10 C-18 -4 -8 -18 0 -7 C8 -18 18 -4 0 10Z"/>'
hand = g(rect(-24, -34, 48, 62, W, 22, f' stroke="{D}" stroke-width="6"') + circ(-26, 6, 12, W, f' stroke="{D}" stroke-width="6"'), "translate(782 620) rotate(18) scale(1.7)") + st("M716 548 Q734 516 764 508", 10, R) + st("M820 520 Q846 536 856 566", 10, R)
confetti = ''.join(g(rect(-18, -10, 36, 20, f, 6), f"translate({x} {y}) rotate({r})") for x, y, r, f in [(230, 450, 20, R), (290, 580, -30, Y), (210, 700, 50, D), (800, 450, -20, Y), (740, 580, 35, R), (820, 700, -50, D), (380, 420, 70, Y), (650, 420, -65, R), (512, 410, 10, D)])
drop = lambda x, y, s=1: f'<path transform="translate({x} {y}) scale({s})" fill="#BFE3F5" stroke="{D}" stroke-width="4" d="M0 -22 Q16 4 0 14 Q-16 4 0 -22Z"/>'
book = rect(430, 764, 80, 62, W, 6, f' stroke="{R}" stroke-width="8"') + rect(514, 764, 80, 62, W, 6, f' stroke="{R}" stroke-width="8"') + ''.join(st(f"M{x} {y} h44", 6, '#FFD3C7') for x in (448, 532) for y in (784, 798, 812))
magn = circ(574, 650, 60, W, f' stroke="{Y}" stroke-width="14"') + st("M620 696 L672 752", 20, Y) + rect(574 - 23, 650 - 21, 46, 46, D, 12) + rect(574 + 5, 650 - 15, 13, 13, W, 4)
left_frame = rect(402, 608, 96, 84, W, 22, f' stroke="{Y}" stroke-width="10"')
spin = lambda cx: st(f"M{cx-18} {CY} A18 18 0 1 1 {cx} {CY+18}", 10, D)
tri = f'<path d="M760 470 L816 566 H704 Z" fill="{Y}" stroke="{D}" stroke-width="8" stroke-linejoin="round"/>' + rect(754, 500, 12, 34, D, 5) + circ(760, 548, 7, D)
wifi = st("M716 520 Q760 480 804 520", 10, R) + st("M734 544 Q760 522 786 544", 10, R) + circ(760, 566, 8, R) + st("M712 580 L808 470", 10, D)
wand = st("M690 740 L800 560", 16, D) + st("M784 586 L800 560", 16, W) + star(812, 528, 0.5)
cloud = lambda x, y, r: circ(x, y, r, W, f' stroke="{D}" stroke-width="5"')

S = [
 ("Ciao!", "Ti saluta con la manina quando lo apri.",
  frames() + st("M426 658 Q450 634 474 658", 11, D) + pup(which=(1,)) + blush + smile + hand),
 ("Contento", "La faccia di sempre, mentre aspetta una domanda.",
  frames() + pup() + blush + smile),
 ("Ci sto pensando", "Guarda in su e fa le nuvolette.",
  frames() + pup(10, -12) + brow(1, 7) + flat + cloud(722, 566, 14) + cloud(758, 516, 22) + cloud(806, 446, 36)),
 ("Leggo la guida", "Controlla la guida di Apple prima di rispondere.",
  frames() + pup(0, 16) + blush + book),
 ("Guardo lo schermo", "Tira fuori la lente quando gli fai vedere lo schermo.",
  left_frame + pup(which=(0,), dx=10) + magn + rect(486, 728, 34, 30, C, 10)),
 ("Ho capito!", "Occhi grandi e una stellina: ha trovato la soluzione.",
  frames() + pup(0, 0, 44) + blush + oh + star(512, 432, 0.62) + st("M430 440 L396 424 M594 440 L628 424", 10, Y)),
 ("Fatto!", "Festa con i coriandoli quando hai finito i passi.",
  frames() + arc_up(0) + arc_up(1) + blush + big + confetti),
 ("Ops, scusa", "Occhiali storti e gocciolina: qualcosa non è andato.",
  g(frames() + pup(-8, 12), "rotate(9 512 650)") + wavy + drop(716, 610, 2.2)),
 ("Non ho capito", "Ti chiede di spiegarglielo in un altro modo.",
  frames() + pup(2, 2, 26) + brow(0, -8) + st("M486 748 L536 738", 14) + text(716, 600, "?", 200, R, 12)),
 ("Oh!", "Gli saltano su gli occhiali dalla sorpresa.",
  g(frames() + pup(2, 6, 22), "translate(0 -26)") + st("M410 706 v16 M450 712 v16 M574 712 v16 M614 706 v16", 7, Y) + rect(488, 724, 48, 44, 'none', 18, f' stroke="{W}" stroke-width="11"')),
 ("Ci penso io", "Occhiolino furbo quando apre lui la cosa giusta.",
  frames() + pup(which=(0,)) + st("M550 658 Q574 634 598 658", 11, D) + blush + st("M478 730 Q520 766 556 720", 14) + star(760, 520, 0.6)),
 ("Un attimo…", "Le lenti girano mentre aspetta la risposta.",
  frames() + spin(450) + spin(574) + flat + ''.join(rect(x, 440, 26, 26, R, 7) for i, x in enumerate((716, 756, 796)))),
 ("Zzz…", "Si appisola se non gli chiedi niente da un po'.",
  frames() + arc_down(0) + arc_down(1) + blush + rect(500, 734, 24, 22, W, 9) + text(700, 590, "Z", 90, R, -8) + text(762, 520, "z", 70, R, -8) + text(806, 468, "z", 50, R, -8)),
 ("Ti ascolto", "Quando gli parli invece di scrivere.",
  frames() + pup(-8, 2) + blush + smile + g(waves(0, 1), "translate(248 0)")),
 ("Te lo leggo", "Bocca aperta mentre legge ad alta voce.",
  frames() + pup() + blush + f'<path d="M470 718 H554 V736 Q554 768 524 768 H500 Q470 768 470 736 Z" fill="{C}"/>' + rect(494, 748, 36, 20, '#E0413A', 9) + waves(716, 1)),
 ("Attenzione", "Faccia seria prima di una cosa delicata.",
  frames() + pup(2, 6) + brow(0, 9) + brow(1, -9) + flat + tri),
 ("Grazie a te!", "Occhi a cuore quando gli dici grazie.",
  frames() + heart(450) + heart(574) + blush + big),
 ("Abracadabra", "Stelline negli occhi quando fa una piccola magia.",
  frames() + star(450, 650, 0.3, R) + star(574, 650, 0.3, R) + blush + big + wand),
 ("Non c'è Internet", "Lenti appannate: senza rete non riesce a rispondere.",
  frames('#E4DAD6') + st("M428 664 L470 636 M552 664 L594 636", 8, W) + frown + g(wifi, "translate(-330 -260) scale(1.45)")),
 ("Che ridere!", "Ride fino alle lacrime, per le domande buffe.",
  frames() + st("M430 632 L466 650 L430 668", 11, D) + st("M594 632 L558 650 L594 668", 11, D) + blush + big + drop(296, 660, 2) + drop(728, 660, 2)),
]
corpo = '<path d="M322 510 H702 L674 798 a22 22 0 0 1 -22 22 H372 a22 22 0 0 1 -22 -22 Z" fill="#3A2A2A"/><path d="M322 510 H702 L696 560 H328 Z" fill="#FFC94D"/><rect x="232" y="485" width="560" height="50" rx="25" fill="#3A2A2A"/>'
tiles = ''
for name, desc, face in S:
    tiles += f'''<div style="background: #FFF1EC; border-radius: 24px; padding: 14px 16px 18px; display: flex; flex-direction: column; gap: 6px">
<svg viewBox="152 380 720 480" style="width: 100%; display: block" role="img" aria-label="{name}">{corpo}{face}</svg>
<div style="font-size: 26px; font-weight: 800">{name}</div>
<div style="font-size: 19px; line-height: 1.35; color: #5A4A4A">{desc}</div>
</div>
'''
hero = frames() + pup() + blush + smile
H = 2060
html = f'''<!doctype html>
<html lang="it">
<head>
<meta charset="utf-8">
<title>Il cappello con gli occhiali: venti situazioni</title>
<script src="./support.js"></script>
</head>
<body>
<x-dc>
<helmet>
<link href="https://fonts.googleapis.com/css2?family=Nunito:wght@500;700;800;900&display=swap" rel="stylesheet">
<style>
body{{margin:0;font-family:Nunito,system-ui,sans-serif}}
</style>
</helmet>
<div style="width: 1440px; min-height: {H}px; box-sizing: border-box; padding: 64px; background: #fff; display: flex; flex-direction: column; gap: 36px; color: #3A2A2A">
<div style="display: flex; gap: 40px; align-items: center">
<div style="flex: 0 0 260px; background: #F2604A; border-radius: 60px; padding: 8px">
<svg viewBox="132 110 760 760" style="width: 100%; display: block" role="img" aria-label="Il cappello con gli occhiali gialli"><rect x="350" y="170" width="324" height="360" rx="32" fill="#fff"/><rect x="400" y="228" width="170" height="28" rx="14" fill="#FFD3C7"/><rect x="400" y="280" width="224" height="28" rx="14" fill="#FFD3C7"/><rect x="400" y="332" width="190" height="28" rx="14" fill="#FFD3C7"/><rect x="400" y="384" width="214" height="28" rx="14" fill="#FFD3C7"/>{corpo}{hero}{star(748, 220, 1)}{star(264, 300, 0.68, W)}</svg>
</div>
<div style="display: flex; flex-direction: column; gap: 14px">
<div style="font-size: 20px; font-weight: 800; letter-spacing: 0.08em; text-transform: uppercase; color: #C8352E">Stile B1 + B2</div>
<h1 style="margin: 0; font-size: 62px; line-height: 1.05; font-weight: 900">Il cappello con gli occhiali, in venti situazioni</h1>
<p style="margin: 0; font-size: 24px; line-height: 1.4; color: #5A4A4A; max-width: 880px">Occhi squadrati e dolci dentro due occhialoni gialli, guanciotte e bocca a quadretto. Ogni situazione ha la sua faccia e il suo piccolo oggetto.</p>
</div>
</div>
<div style="display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 20px">
{tiles}</div>
</div>
</x-dc>
<script type="text/x-dc" data-dc-script data-props='{{"$preview":{{"width":1440,"height":{H}}}}}'>
class Component extends DCLogic {{
renderVals() {{ return {{}}; }}
}}
</script>
</body>
</html>
'''
open(f'{HERE}/project/Situazioni.dc.html', 'w').write(html)
p = html.replace('<script src="./support.js"></script>', '').replace('<x-dc>', '').replace('</x-dc>', '').replace('<helmet>', '').replace('</helmet>', '')
p = re.sub(r'<script type="text/x-dc".*?</script>', '', p, flags=re.S); p = re.sub(r'<link href="https://fonts[^>]*>', '', p)
open(f'{HERE}/situazioni-plain.html', 'w').write(p)
c = json.loads('{"v":3,"createdOnFiles":{"v":1,"at":"2026-12-16T09:20:00Z"},"title":"Cappello magico: il personaggio","launch":{"view":"canvas"},"pages":[],"boards":{"Main.dc.html":{"x":0,"y":0,"w":1440,"h":1900,"title":"Il personaggio: faccine e mosse"},"App.dc.html":{"x":1520,"y":0,"w":1180,"h":760,"title":"Come appare nell\'app"},"Stili.dc.html":{"x":1520,"y":880,"w":1440,"h":1700,"title":"Sei stili per la faccia"},"BC.dc.html":{"x":1520,"y":2700,"w":1440,"h":1500,"title":"Varianti degli stili B e C"}},"order":["Main.dc.html","App.dc.html","Stili.dc.html","BC.dc.html"],"notes":{},"designSystems":[]}')
c['boards']['Situazioni.dc.html'] = {"x": 3040, "y": 0, "w": 1440, "h": H, "title": "Occhiali: venti situazioni"}
c['order'].append('Situazioni.dc.html')
json.dump(c, open(f'{HERE}/project/canvas.json', 'w'), ensure_ascii=False, separators=(',', ':'))
