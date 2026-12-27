import json, re, os
HERE = os.path.dirname(os.path.abspath(__file__))
src = open(f'{HERE}/gen_situazioni.py').read().split("corpo = ")[0]
src = src.replace('''        o += rect(cx - 48, CY - 42, 96, 84, fill, 22, f' stroke="{Y}" stroke-width="10"')
    return o + st("M498 648 H526", 10, Y)''', '''        o += rect(cx - 48, CY - 42, 96, 84, fill, 22, f' stroke="{Y}" stroke-width="10"' if GL else '')
    return o + (st("M498 648 H526", 10, Y) if GL else '')''')
assert 'if GL' in src
def build(gl):
    ns = {'GL': gl, '__file__': f'{HERE}/gen_situazioni.py'}
    exec(src, ns)
    d = {n: f for n, _, f in ns['S']}
    d['_ns'] = ns
    return d
ON, OFF = build(True), build(False)
ns = ON['_ns']; st, rect, star, g = ns['st'], ns['rect'], ns['star'], ns['g']
Y = '#FFC94D'; W = '#fff'
corpo = '<path d="M322 510 H702 L674 798 a22 22 0 0 1 -22 22 H372 a22 22 0 0 1 -22 -22 Z" fill="#3A2A2A"/><path d="M322 510 H702 L696 560 H328 Z" fill="#FFC94D"/><rect x="232" y="485" width="560" height="50" rx="25" fill="#3A2A2A"/>'
def svg(face, label):
    return f'<svg viewBox="152 380 720 480" style="width: 100%; display: block" role="img" aria-label="{label}">{corpo}{face}</svg>'
pairs = ''
for n in ["Contento", "Ci sto pensando", "Ho capito!", "Fatto!", "Ops, scusa", "Grazie a te!"]:
    pairs += f'''<div style="background: #FFF1EC; border-radius: 24px; padding: 16px 16px 20px; display: flex; flex-direction: column; gap: 8px">
<div style="display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 8px">
<div>{svg(OFF[n], n + " senza occhiali")}<div style="text-align: center; font-size: 17px; font-weight: 700; color: #5A4A4A">Senza</div></div>
<div>{svg(ON[n], n + " con gli occhiali")}<div style="text-align: center; font-size: 17px; font-weight: 700; color: #5A4A4A">Con</div></div>
</div>
<div style="font-size: 24px; font-weight: 800">{n}</div>
</div>
'''
# occhiali vuoti (solo montatura), da appoggiare sulla tesa o da far scendere
def montatura(t):
    o = ''.join(rect(cx - 48, 608, 96, 84, 'none', 22, f' stroke="{Y}" stroke-width="10"') for cx in (450, 574)) + st("M498 648 H526", 10, Y)
    return g(o, t)
base = OFF["Contento"]
seq = [
 ("1. Senza occhiali", "Di solito sta così: occhi grandi e guanciotte.", base),
 ("2. Occhiali sulla testa", "Li tiene appoggiati sulla tesa, pronti.", base + montatura("translate(0 -138) rotate(-4 512 650)")),
 ("3. Se li cala", "Quando deve leggere o guardare lo schermo scendono sul naso.", OFF["Ci sto pensando"].split('<circle')[0] + montatura("translate(0 -60)") + st("M420 520 v34 M512 512 v34 M604 520 v34", 8, '#E0413A')),
 ("4. Con gli occhiali", "Legge la guida o guarda lo schermo, poi li rialza.", ON["Leggo la guida"]),
]
seqt = ''
for n, d, f in seq:
    seqt += f'''<div style="background: #FFF1EC; border-radius: 24px; padding: 16px 18px 20px; display: flex; flex-direction: column; gap: 6px">
{svg(f, n)}
<div style="font-size: 24px; font-weight: 800">{n}</div>
<div style="font-size: 18px; line-height: 1.35; color: #5A4A4A">{d}</div>
</div>
'''
H = 1320
html = f'''<!doctype html>
<html lang="it">
<head>
<meta charset="utf-8">
<title>Il cappello con e senza occhiali</title>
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
<div style="width: 1440px; min-height: {H}px; box-sizing: border-box; padding: 64px; background: #fff; display: flex; flex-direction: column; gap: 32px; color: #3A2A2A">
<div style="display: flex; flex-direction: column; gap: 12px">
<h1 style="margin: 0; font-size: 60px; font-weight: 900">Con gli occhiali, senza, o che se li mette?</h1>
<p style="margin: 0; font-size: 24px; line-height: 1.4; color: #5A4A4A; max-width: 1040px">Le stesse facce a confronto, e sotto una terza strada: gli occhiali come gesto, che mette solo quando legge o guarda lo schermo.</p>
</div>
<h2 style="margin: 0; font-size: 36px; font-weight: 900">La stessa faccia, senza e con</h2>
<div style="display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 20px">
{pairs}</div>
<h2 style="margin: 0; font-size: 36px; font-weight: 900">Mette e toglie gli occhiali</h2>
<div style="display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 20px">
{seqt}</div>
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
open(f'{HERE}/project/Occhiali.dc.html', 'w').write(html)
p = html.replace('<script src="./support.js"></script>', '').replace('<x-dc>', '').replace('</x-dc>', '').replace('<helmet>', '').replace('</helmet>', '')
p = re.sub(r'<script type="text/x-dc".*?</script>', '', p, flags=re.S); p = re.sub(r'<link href="https://fonts[^>]*>', '', p)
open(f'{HERE}/occhiali-plain.html', 'w').write(p)
