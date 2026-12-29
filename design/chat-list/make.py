"""Draws mockups of the chat list as PNG with Microsoft Edge (Windows). The chats are made up. Usage: python make.py"""
import subprocess, tempfile
from pathlib import Path
out = Path(__file__).resolve().parent; work = Path(tempfile.mkdtemp())
EDGE = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe'
RED = '#ff2338'
# name, text, time, unread, muted, avatar color, pinned, online
CHATS = [('Избранное', 'Список на завтра', '22:58', 0, 0, '#3a3a40', 1, 0),
         ('Аня', 'Ты дома? Звони, как будешь', '22:51', 3, 0, '#c2183a', 1, 1),
         ('Школа 11Б', 'Марк: завтра ко второму уроку', '22:40', 24, 1, '#6b2a8c', 1, 0),
         ('Дима', 'Голосовое сообщение', '22:12', 1, 0, '#1f6f8b', 0, 1),
         ('Новости техники', 'Вышло обновление iOS 27.2.1', '21:47', 112, 1, '#33508f', 0, 0),
         ('Мама', 'Хорошо, купи хлеб', '20:30', 0, 0, '#a3541a', 0, 0),
         ('Катка вечером', 'Лёша: го через 10 минут', '19:55', 7, 0, '#2d7a46', 0, 0),
         ('Марк', 'Скинул фото', '18:20', 0, 0, '#7a6a1c', 0, 1),
         ('Музыка', 'Новый альбом уже в канале', '17:02', 5, 1, '#8b1f5e', 0, 0),
         ('Лёша', 'Ок', '16:44', 0, 0, '#46515c', 0, 0),
         ('Тренировки', 'В четверг в 18:00', '15:10', 0, 1, '#22676b', 0, 0),
         ('Олег', 'Спасибо!', '14:36', 0, 0, '#5b3fa0', 0, 0),
         ('Кино', 'Что смотрим в субботу?', '13:05', 0, 0, '#83402f', 0, 0)]
GHOST = '<svg viewBox="0 0 26 34" width="{0}" height="{0}"><path fill="{1}" fill-rule="evenodd" d="M0 33V13a13 13 0 0 1 26 0V33l-4.33-4.5-4.33 4.5L13 28.5 8.67 33 4.33 28.5Z M5.5 9.5l6 4.5q-3.6 2.6-6-.6Z M20.5 9.5l-6 4.5q3.6 2.6 6-.6Z"/></svg>'
ghost = lambda s=20, c='#fff': GHOST.format(s, c)
search = '<svg width="20" height="20" viewBox="0 0 20 20" fill="none" stroke="#fff" stroke-width="2" stroke-linecap="round"><circle cx="8.5" cy="8.5" r="6"/><path d="M13 13l5 5"/></svg>'
pen = '<svg width="20" height="20" viewBox="0 0 20 20" fill="none" stroke="#fff" stroke-width="2" stroke-linejoin="round"><path d="M3 17l1-4L14 3l3 3L7 16z"/></svg>'
ava = lambda c, s, r='50%': f'<div class="ava" style="width:{s}px;height:{s}px;border-radius:{r};background:{c[5]};font-size:{s*.42:.0f}px">{c[0][0]}{"<i></i>" if c[7] else ""}</div>'
badge = lambda c: f'<span class="b{" m" if c[4] else ""}">{c[3]}</span>' if c[3] else ''
status = '<div class="st"><b>23:03</b><img src="%s"><b>51%%</b></div>' % (out.parents[1] / 'submodules/TelegramUI/Images.xcassets/Components/AppBadge.imageset/AppBadge@3x.png').as_uri()
folders = lambda k: f'<div class="fo {k}">' + ''.join(f'<span class="{"on" if i == 0 else ""}">{t}</span>' for i, t in enumerate(['Все', 'Личные', 'Группы', 'Каналы'])) + '</div>'
tabs = lambda k='': f'<div class="tab {k}">' + ''.join(f'<span class="{"on" if i == 1 else ""}">{t}</span>' for i, t in enumerate(['Новости', 'Чаты', 'Настройки'])) + '</div>'
head = f'<div class="hd"><u>{ghost()}</u><h1>Чаты</h1><u>{search}</u><u>{pen}</u></div>'

def row(c, s=54, cls=''):
    return (f'<div class="r {cls}{" un" if c[3] and not c[4] else ""}">{ava(c, s)}<div class="t"><p><b>{c[0]}</b><em>{c[2]}</em></p><p><span>{c[1]}</span>{badge(c)}</p></div></div>')

def quiet(): return status + head + folders('line') + ''.join(row(c) for c in CHATS[:10]) + tabs()
def cards(): return status + head + folders('pill') + '<div class="cards">' + ''.join(row(c, 48, 'card') for c in CHATS[:9]) + '</div>' + tabs()
def dense():
    rows = ''.join(f'<div class="d{" un" if c[3] and not c[4] else ""}">{ava(c, 34, "10px")}<b>{c[0]}</b><span>{c[1]}</span>{badge(c) or "<em>"+c[2]+"</em>"}</div>' for c in CHATS)
    return status + head + folders('line') + rows + tabs()
def pinned():
    pins = [CHATS[1], CHATS[2], CHATS[0], CHATS[5]]
    grid = '<div class="pins">' + ''.join(f'<div>{ava(c, 68, "24px")}{badge(c)}<small>{c[0]}</small></div>' for c in pins) + '</div>'
    rest = [c for c in CHATS if c not in pins]
    return (status + f'<div class="hd big"><h1>Чаты</h1><u>{search}</u><u>{pen}</u></div>' + grid + folders('pill') + ''.join(row(c, 50) for c in rest[:7])
            + f'<div class="dock">{tabs("in")}<div class="gh">{ghost(26)}</div></div>')

CSS = f'''*{{box-sizing:border-box;margin:0}}body{{font-family:"Segoe UI";color:#fff;background:#17171a}}
.ph{{position:relative;width:390px;height:844px;background:#000;overflow:hidden;border-radius:46px;border:1px solid #333}}
.st{{display:flex;justify-content:space-between;align-items:center;padding:16px 30px 8px;font-size:16px}}.st img{{width:93px;height:22px}}
.hd{{display:flex;align-items:center;gap:10px;padding:6px 16px 10px}}.hd h1{{flex:1;font-size:20px;text-align:center;font-weight:600;padding-left:50px}}.hd.big h1{{font-size:32px;font-weight:700;text-align:left;padding:0}}
.hd u{{width:40px;height:40px;border-radius:50%;background:#1b1b1e;display:grid;place-items:center;text-decoration:none}}
.ava{{position:relative;flex:none;display:grid;place-items:center;font-weight:600}}.ava i{{position:absolute;right:-1px;bottom:-1px;width:14px;height:14px;border-radius:50%;background:{RED};border:3px solid #000}}
.r{{display:flex;gap:12px;align-items:center;padding:9px 16px}}.t{{flex:1;min-width:0}}.r p{{display:flex;justify-content:space-between;align-items:center;gap:8px;height:24px}}
.r b{{font-size:16.5px;font-weight:600}}.r em,.d em{{font-style:normal;font-size:13px;color:#8d8d94}}.r p span:first-child{{font-size:15px;color:#a0a0a8;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}}.un p span:first-child{{color:#e6e6ea!important}}
.b{{flex:none;min-width:22px;height:22px;line-height:22px;padding:0 7px;border-radius:11px;background:#d8142a;font-size:13px;font-weight:600;text-align:center}}.b.m{{background:#3a3a40;color:#d5d5da}}
.fo{{display:flex;padding:0 16px 8px;font-size:15px;font-weight:600;color:#9a9aa2}}.fo.line{{gap:26px;border-bottom:1px solid #202024;padding-bottom:0;margin-bottom:4px}}.fo.line span{{padding:6px 0 9px}}.fo.line .on{{color:#fff;box-shadow:inset 0 -3px {RED}}}
.fo.pill{{gap:8px;padding-bottom:10px}}.fo.pill span{{padding:7px 14px;border-radius:17px;background:#1b1b1e}}.fo.pill .on{{color:#fff;background:linear-gradient(100deg,#3a040b,#d8142a)}}
.v-quiet .un{{box-shadow:inset 3px 0 {RED}}}
.cards{{padding:0 12px;display:grid;gap:7px}}.card{{border-radius:20px;background:#141416;padding:8px 14px}}.card .ava i{{border-color:#141416}}.card.un{{background:linear-gradient(100deg,#141416 35%,#4a0710)}}
.d{{display:flex;align-items:center;gap:10px;height:48px;padding:0 16px;border-bottom:1px solid #161619}}.d b{{flex:none;font-size:15.5px;font-weight:600}}.d>span:nth-of-type(1){{flex:1;font-size:14.5px;color:#8d8d94;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}}.d.un b{{color:#ff6673}}.d .ava i{{width:12px;height:12px}}
.pins{{display:grid;grid-template-columns:repeat(4,1fr);padding:6px 14px 16px}}.pins>div{{position:relative;display:grid;justify-items:center;gap:7px}}.pins small{{font-size:13px;color:#d5d5da}}.pins .b{{position:absolute;top:-5px;right:4px;box-shadow:0 0 0 3px #000}}
.tab{{position:absolute;left:16px;right:16px;bottom:20px;height:60px;border-radius:30px;background:#1b1b1e;display:flex;padding:5px;font-size:14px;font-weight:600;color:#b4b4bb}}.tab span{{flex:1;display:grid;place-items:center;border-radius:25px}}.tab .on{{background:#38080f;color:#ff6673}}
.dock{{position:absolute;left:16px;right:16px;bottom:20px;display:flex;gap:10px}}.tab.in{{position:static;flex:1}}.gh{{width:60px;height:60px;border-radius:50%;background:linear-gradient(135deg,#2a0308,#d8142a);display:grid;place-items:center}}'''
VARIANTS = [('quiet', '1. Спокойный', quiet), ('cards', '2. Карточки', cards), ('dense', '3. Плотный', dense), ('pinned', '4. Закреплённые плиткой', pinned)]
def shot(html, name, w, h):
    f = work / f'{name}.html'; f.write_text(f'<meta charset="utf-8"><style>{CSS}</style>{html}', 'utf-8')
    subprocess.run([EDGE, '--headless=new', '--disable-gpu', '--hide-scrollbars', '--allow-file-access-from-files', '--force-device-scale-factor=2', f'--user-data-dir={work / "edge"}', f'--window-size={w},{h}', f'--screenshot={out / (name + ".png")}', f.as_uri()], check=True, capture_output=True, timeout=50)
phone = lambda k, d: f'<div class="ph v-{k}">{d()}</div>'
shot('<div style="display:flex;gap:36px;padding:30px 36px">' + ''.join(f'<div><h2 style="font-size:24px;margin:0 0 18px 10px">{t}</h2>{phone(k, d)}</div>' for k, t, d in VARIANTS) + '</div>', 'preview', 1740, 960)
