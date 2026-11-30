#!/usr/bin/env python3
"""ANSI-вывод терминала → HTML-окно (для скриншотов README). Берётся последний экран после очистки."""
import re, sys, html
P16 = ['#1c2129','#ff6b6b','#7ee787','#f2cc60','#6cb6ff','#d2a8ff','#56d4dd','#d7dde8',
       '#6e7681','#ff8585','#8ff0a0','#ffe08a','#8cc8ff','#e2c5ff','#76e4f7','#ffffff']
def c256(n):
    if n < 16: return P16[n]
    if n >= 232: v = 8 + (n-232)*10; return '#%02x%02x%02x' % (v,v,v)
    n -= 16; r, g, b = n//36, (n//6)%6, n%6; f = lambda x: 0 if x == 0 else 55 + x*40
    return '#%02x%02x%02x' % (f(r), f(g), f(b))
def convert(raw):
    raw = raw.replace('\r', '')
    parts = re.split(r'\x1b\[(?:H\x1b\[)?[23]J|\x1bc', raw)
    raw = parts[-1] if parts[-1].strip() else (parts[-2] if len(parts) > 1 else raw)
    raw = re.sub(r'\x1b\[\d*[ABCDEFGHJKSTf]|\x1b\[\d+;\d+[Hf]|\x1b\[\?\d+[hl]|\x1b\][^\x07]*\x07|\x1b[()][AB0]', '', raw)
    out, st = [], {'fg': None, 'b': False, 'd': False, 'i': False}
    pos = 0
    def span(t):
        if not t: return
        s = []
        if st['fg']: s.append('color:' + st['fg'])
        if st['b']: s.append('font-weight:bold')
        if st['d']: s.append('opacity:.6')
        if st['i']: s.append('font-style:italic')
        out.append('<span style="%s">%s</span>' % (';'.join(s), html.escape(t)) if s else html.escape(t))
    for m in re.finditer(r'\x1b\[([0-9;]*)m', raw):
        span(raw[pos:m.start()]); pos = m.end()
        a = [int(x) if x else 0 for x in m.group(1).split(';')] if m.group(1) else [0]
        i = 0
        while i < len(a):
            x = a[i]
            if x == 0: st.update(fg=None, b=False, d=False, i=False)
            elif x == 1: st['b'] = True
            elif x == 2: st['d'] = True
            elif x == 3: st['i'] = True
            elif x == 22: st['b'] = st['d'] = False
            elif x == 23: st['i'] = False
            elif 30 <= x <= 37: st['fg'] = P16[x-30]
            elif 90 <= x <= 97: st['fg'] = P16[x-90+8]
            elif x == 39: st['fg'] = None
            elif x == 38 and i+2 < len(a) and a[i+1] == 5: st['fg'] = c256(a[i+2]); i += 2
            elif x == 38 and i+4 < len(a) and a[i+1] == 2: st['fg'] = '#%02x%02x%02x' % tuple(a[i+2:i+5]); i += 4
            i += 1
    span(raw[pos:])
    txt = ''.join(out)
    txt = re.sub(r'\x1b[^m]*?m|\x1b', '', txt)
    lines = txt.split('\n')
    while lines and not re.sub('<[^>]+>', '', lines[-1]).strip(): lines.pop()
    while lines and not re.sub('<[^>]+>', '', lines[0]).strip(): lines.pop(0)
    return '\n'.join(lines)
def window(body, title, width):
    return ('<div class="w" style="min-width:%dpx;width:max-content"><div class="bar"><i style="background:#ff5f56"></i><i style="background:#ffbd2e"></i>'
            '<i style="background:#27c93f"></i><span>%s</span></div><pre>%s</pre></div>') % (width, html.escape(title), body)
CSS = ('body{margin:0;background:#0d1117;padding:28px;display:flex;flex-wrap:wrap;gap:28px;align-items:flex-start}'
       '.w{background:#11161d;border:1px solid #262c36;border-radius:12px;box-shadow:0 10px 30px #0009;overflow:hidden}'
       '.bar{display:flex;align-items:center;gap:8px;padding:12px 14px;border-bottom:1px solid #1e242d}.bar i{width:12px;height:12px;border-radius:50%;display:block}'
       '.bar span{color:#8b949e;font:12px Inter,sans-serif;margin-left:10px}'
       'pre{margin:0;padding:14px 22px 22px;color:#d7dde8;font:14.5px/1.45 "DejaVu Sans Mono","Noto Color Emoji",monospace}')
if __name__ == '__main__':
    # аргументы: выход.html ширина_окна [файл заголовок]...
    outp, width, rest = sys.argv[1], int(sys.argv[2]), sys.argv[3:]
    wins = [window(convert(open(rest[i], encoding='utf-8', errors='replace').read()), rest[i+1], width) for i in range(0, len(rest), 2)]
    open(outp, 'w').write('<!doctype html><meta charset="utf-8"><style>%s</style>%s' % (CSS, ''.join(wins)))
