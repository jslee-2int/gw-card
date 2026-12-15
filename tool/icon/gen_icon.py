# 앱 아이콘: 회사 B 마크가 들어간 법인카드 (배경: 로고 남색 → gw 파랑)
import pathlib
here = pathlib.Path(__file__).parent
inner = (here / 'mark_inner.txt').read_text(encoding='utf-8')

def mark(x, y, h):
    return (f'<svg x="{x}" y="{y}" width="{h*69/88.05:.1f}" height="{h}" viewBox="0 0 69 88.05">'
            f'<g transform="matrix(1.3333333,0,0,-1.3333333,0,88.050133)">{inner}</g></svg>')

DEFS = '''<defs><linearGradient id="bg" x1="0" y1="0" x2="1" y2="1">
<stop offset="0" stop-color="#2F318B"/><stop offset="1" stop-color="#1E4DB7"/></linearGradient>
<linearGradient id="chip" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#FFD27A"/><stop offset="1" stop-color="#F39A12"/></linearGradient>
<filter id="sh" x="-30%" y="-30%" width="160%" height="160%"><feDropShadow dx="0" dy="18" stdDeviation="22" flood-color="#0B0D33" flood-opacity="0.35"/></filter></defs>'''

def cards(scale):
    W, H, cx, cy = 560, 356, 512, 530
    l, t = cx - W / 2, cy - H / 2
    return f'''<g transform="translate(512 512) scale({scale}) translate(-512 -512)"><g transform="rotate(-9 {cx} {cy})">
  <rect x="{l+46}" y="{t-62}" width="{W}" height="{H}" rx="46" fill="#1A97F5"/>
  <g filter="url(#sh)"><rect x="{l}" y="{t}" width="{W}" height="{H}" rx="46" fill="#FFFFFF"/></g>
  {mark(l+44, t+36, 150)}
  <rect x="{l+W-150}" y="{t+52}" width="104" height="80" rx="18" fill="url(#chip)"/>
  <rect x="{l+W-116}" y="{t+52}" width="4" height="80" fill="#E08A0A" opacity="0.5"/>
  <rect x="{l+W-150}" y="{t+90}" width="104" height="4" fill="#E08A0A" opacity="0.5"/>
  <rect x="{l+44}" y="{t+H-96}" width="300" height="26" rx="13" fill="#DCE3F0"/>
  <rect x="{l+44}" y="{t+H-56}" width="180" height="20" rx="10" fill="#ECF0F6"/>
</g></g>'''

def doc(body, with_bg):
    bg = '<rect width="1024" height="1024" fill="url(#bg)"/>' if with_bg else ''
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">{DEFS}{bg}{body}</svg>'

out = {
    'icon_full': doc(cards(1.1), True),   # iOS·구형 안드로이드 (꽉 찬 사각)
    'icon_fg': doc(cards(0.98), False),   # 적응형 아이콘 전경 (보이는 영역 72/108 안)
    'icon_bg': doc('', True),             # 적응형 아이콘 배경
}
for name, svg in out.items():
    (here / f'{name}.svg').write_text(svg, encoding='utf-8')
    (here / f'{name}.html').write_text(f'<html><body style="margin:0;background:transparent">{svg}</body></html>', encoding='utf-8')
