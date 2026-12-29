"""Draws the badge shown at the top of the screen, as PNG with Microsoft Edge (Windows). Usage: python make.py"""
import subprocess, tempfile
from pathlib import Path
root = Path(__file__).resolve().parents[2]
EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe'
SVG = '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 279 66" width="279" height="66"><defs>
<linearGradient id="g" x1="0" y1="0" x2="1" y2=".25"><stop offset="0" stop-color="#0a0002"/><stop offset=".45" stop-color="#5c0610"/><stop offset="1" stop-color="#e01226"/></linearGradient>
<linearGradient id="e" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#e01226"/><stop offset="1" stop-color="#ff5a66"/></linearGradient></defs>
<rect x="1.5" y="1.5" width="276" height="63" rx="31.5" fill="url(#g)" stroke="url(#e)" stroke-width="3"/>
<path fill="#fff" d="M34 49 V29 a13 13 0 0 1 26 0 V49 l-4.33 -4.5 l-4.33 4.5 l-4.34 -4.5 l-4.33 4.5 l-4.34 -4.5 Z M39.5 25.5 l6 4.5 q-3.6 2.6 -6 -.6 Z M54.5 25.5 l-6 4.5 q3.6 2.6 6 -.6 Z" fill-rule="evenodd"/>
<text x="72" y="44" font-family="Segoe UI" font-weight="700" font-size="32" fill="#fff" textLength="174" lengthAdjust="spacingAndGlyphs">ZXCGRAM</text></svg>'''
work = Path(tempfile.mkdtemp())
page = work / 'badge.html'
page.write_text(f'<body style="margin:0;background:transparent">{SVG}', 'utf-8')
png = root / 'submodules/TelegramUI/Images.xcassets/Components/AppBadge.imageset/AppBadge@3x.png'
subprocess.run([EDGE, '--headless=new', '--disable-gpu', '--hide-scrollbars', '--default-background-color=00000000', f'--user-data-dir={work / "edge"}', '--window-size=279,66', f'--screenshot={png}', page.as_uri()], check=True, capture_output=True, timeout=50)
