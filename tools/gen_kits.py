"""Generates assets/templates/rigma-templates.json and rigma-components.json (node trees) plus preview sheets."""
import json, math, os, sys
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

def n2(v):
    s = f"{v:.2f}".rstrip('0').rstrip('.')
    return float(s) if s not in ('', '-0') else 0.0

def col(s):
    a = 1.0
    if '@' in s:
        s, aa = s.split('@'); a = float(aa)
    return (round(a * 255) << 24) | (int(s[1:3], 16) << 16) | (int(s[3:5], 16) << 8) | int(s[5:7], 16)

CORE = {a['id']: a for a in json.load(open(os.path.join(ROOT, 'assets/packs/rigma-core.json')))['assets']}

def nd(type, x, y, w, h, name='', fill=None, stroke=None, sw=0, r=0, text=None, size=24, font='pixel',
       align=1, tc='#FFFFFF', op=1, shadow=None, pad=0, children=None, rot=0, angle=90, **extra):
    d = {'type': type, 'name': name or type.capitalize(), 'x': n2(x), 'y': n2(y), 'w': n2(w), 'h': n2(h)}
    if rot: d['rotation'] = rot
    if op != 1: d['opacity'] = op
    if fill is None: d['hasFill'] = False
    elif isinstance(fill, (tuple, list)):
        d['fill'] = col(fill[0]); d['fill2'] = col(fill[1]); d['gradient'] = True; d['gradAngle'] = angle
    else: d['fill'] = col(fill)
    if stroke: d['strokeColor'] = col(stroke); d['strokeWidth'] = sw
    if r: d['radius'] = n2(r)
    if shadow: d['shadowBlur'], d['shadowX'], d['shadowY'], d['shadowColor'] = shadow[0], shadow[1], shadow[2], col(shadow[3])
    if text is not None:
        d.update(text=text, fontSize=size, fontFamily=font, textAlign=align, textColor=col(tc))
    if pad: d['padding'] = pad
    if children: d['children'] = children
    d.update(extra)
    return d

def asset(aid, x, y, w, h=None, name=None):
    a = CORE[aid]; h = h if h is not None else w
    s = min(w / a['w'], h / a['h']); aw, ah = a['w'] * s, a['h'] * s
    ox, oy = x + (w - aw) / 2, y + (h - ah) / 2
    kids = []
    for i, sh in enumerate(a['shapes']):
        if sh.get('t') == 'text':
            k = nd('text', ox + sh['x'] * s, oy + sh['y'] * s, sh['w'] * s, sh['h'] * s, 'Label', text=sh['text'],
                   size=sh['size'] * s, font=sh['font'], align=sh['align'])
            k['textColor'] = sh['color']
        else:
            k = {'type': 'vector', 'name': f'Shape {i+1}', 'x': n2(ox), 'y': n2(oy), 'w': n2(aw), 'h': n2(ah),
                 'pathData': sh['d'], 'viewW': a['w'], 'viewH': a['h']}
            if 'fill' in sh: k['fill'] = sh['fill']
            else: k['hasFill'] = False
            if 'fill2' in sh: k['fill2'] = sh['fill2']; k['gradient'] = True; k['gradAngle'] = sh.get('angle', 90)
            if 'stroke' in sh: k['strokeColor'] = sh['stroke']; k['strokeWidth'] = n2(sh['sw'] * s)
            if 'op' in sh: k['opacity'] = sh['op']
        kids.append(k)
    return {'type': 'group', 'name': name or a['name'], 'x': 0, 'y': 0, 'w': 0, 'h': 0, 'children': kids}

# ------------------------------------------------------------------ building blocks
PANEL = ('#18284A', '#0F1A2E'); EDGE = '#2F4A75'
BLUE = ('#5AA8FF', '#1747C9'); BLUE_D = '#0B2A80'
GREEN = ('#8CFFA8', '#18B84E'); GREEN_D = '#0B7A32'
RED = ('#FF8A96', '#D4142E'); RED_D = '#8A0A1E'
GOLDG = ('#FFE27A', '#F2A600'); GOLD_D = '#B86E00'
GRAY = ('#C5D2E6', '#6F7F99'); GRAY_D = '#3A465C'
PURPLE = ('#C77DFF', '#6A1FD0'); PURPLE_D = '#3E0F8A'
SH = (14, 0, 6, '#000000@0.45')

def label(text, x, y, w, h, size=28, color='#FFFFFF', align=1, font='pixel', name=None):
    return nd('text', x, y, w, h, name or 'Label', text=text, size=size, font=font, align=align, tc=color)

def button(text, x, y, w, h, c=GREEN, d=GREEN_D, size=28, name=None, r=None):
    return nd('button', x, y, w, h, name or f'{text.title()} Button', fill=c, stroke=d, sw=3,
              r=r if r is not None else min(18, h / 2), text=text, size=size, shadow=SH)

def panel(x, y, w, h, name='Panel', fill=PANEL, stroke=EDGE, sw=3, r=24, children=None, op=1):
    return nd('frame', x, y, w, h, name, fill=fill, stroke=stroke, sw=sw, r=r, children=children, op=op)

def container(x, y, w, h, name, children):
    return nd('frame', x, y, w, h, name, children=children)

def backdrop(w, h, c1='#1B2F63', c2='#060A14', name='Background'):
    return nd('rect', 0, 0, w, h, name, fill=(c1, c2), angle=90)

def dim(w, h, a=0.6):
    return nd('rect', 0, 0, w, h, 'Dim Overlay', fill=f'#000000@{a}')

def chip(aid, text, x, y, w=300, h=72, name='Currency', plus=True):
    kids = [nd('rect', x, y, w, h, 'Background', fill=('#1A2340', '#0E1426'), stroke=EDGE, sw=3, r=h / 2),
            asset(aid, x + 8, y + 8, h - 16, h - 16, 'Icon'),
            label(text, x + h, y, w - h - (h if plus else 24), h, int(h * .42), align=0, name='Amount')]
    if plus:
        kids.append(button('+', x + w - h + 8, y + 8, h - 16, h - 16, GREEN, GREEN_D, int(h * .5), 'Add Button', r=(h - 16) / 2))
    return container(x, y, w, h, name, kids)

def bar(x, y, w, h, pct, c1, c2, name='Bar'):
    fw = max(h, (w - 8) * pct)
    return container(x, y, w, h, name, [
        nd('rect', x, y, w, h, 'Track', fill=('#141B2D', '#0A0F1C'), stroke='#2B3A55', sw=2.5, r=h / 2),
        nd('rect', x + 4, y + 4, fw, h - 8, 'Fill', fill=(c1, c2), r=(h - 8) / 2),
        nd('rect', x + 10, y + 7, max(fw - 12, 4), max(3, (h - 8) * .25), 'Gloss', fill='#FFFFFF@0.3', r=2)])

def slot(x, y, s, aid=None, count=None, selected=False, name='Slot'):
    kids = [nd('rect', x, y, s, s, 'Slot Background', fill=('#1C2D4F', '#101B33'), stroke='#55A0FF' if selected else EDGE,
               sw=4 if selected else 3, r=s * .16)]
    if aid: kids.append(asset(aid, x + s * .14, y + s * .14, s * .72, s * .72, 'Item'))
    if count: kids.append(label(count, x, y + s * .66, s - 8, s * .3, int(s * .2), align=2, name='Count'))
    return container(x, y, s, s, name, kids)

def icon_btn(aid, text, x, y, s, name=None):
    kids = [nd('rect', x, y, s, s, 'Background', fill=('#2A4B96', '#162A5C'), stroke='#5AA8FF', sw=3, r=s * .24, shadow=SH),
            asset(aid, x + s * .16, y + s * .14, s * .68, s * .68, 'Icon')]
    if text: kids.append(label(text, x - 20, y + s + 4, s + 40, 30, 20, name='Caption'))
    return container(x, y - 0, s, s + (34 if text else 0), name or f'{text or "Icon"} Button', kids)

def circle_btn(aid, x, y, s, c=('#2A4B96', '#162A5C'), stroke='#5AA8FF', name='Round Button', text=None, size=30):
    kids = [nd('ellipse', x, y, s, s, 'Background', fill=c, stroke=stroke, sw=4, shadow=SH)]
    if aid: kids.append(asset(aid, x + s * .2, y + s * .2, s * .6, s * .6, 'Icon'))
    if text: kids.append(label(text, x, y, s, s, size, name='Label'))
    return container(x, y, s, s, name, kids)

def window(x, y, w, h, title, close=True):
    kids = [nd('rect', x + 4, y + 4, w - 8, 92, 'Header', fill=('#2B66D9', '#1747C9'), r=22),
            label(title, x + 40, y + 4, w - 160, 92, 46, align=0, name='Title')]
    if close: kids.append(button('X', x + w - 100, y + 18, 64, 64, RED, RED_D, 30, 'Close Button', r=16))
    return panel(x, y, w, h, 'Window', fill=('#16233D', '#0C1424'), stroke='#3E6BC4', sw=4, r=28, children=kids)

def tabs(x, y, names, sel=0, w=200, h=64, gap=12, name='Tabs'):
    kids = []
    for i, t in enumerate(names):
        c, d = (BLUE, BLUE_D) if i == sel else (('#2A3550', '#1B2438'), '#3A4B70')
        kids.append(nd('button', x + i * (w + gap), y, w, h, f'{t} Tab', fill=c, stroke=d, sw=3, r=16, text=t, size=24))
    return container(x, y, len(names) * (w + gap) - gap, h, name, kids)

def slider_row(x, y, w, text, pct, name=None):
    tx = x + 330; tw = w - 330 - 110
    return container(x, y, w, 64, name or f'{text} Slider', [
        label(text, x, y, 320, 64, 30, align=0, name='Label'),
        nd('rect', tx, y + 26, tw, 12, 'Track', fill='#2B3A55', r=6),
        nd('rect', tx, y + 26, tw * pct, 12, 'Fill', fill=BLUE, r=6),
        nd('ellipse', tx + tw * pct - 18, y + 14, 36, 36, 'Knob', fill='#FFFFFF', stroke='#2583FF', sw=5),
        label(f'{int(pct*100)}%', x + w - 100, y, 100, 64, 26, align=2, name='Value')])

def toggle_row(x, y, w, text, on, name=None):
    c = GREEN if on else ('#55607A', '#38405A')
    kx = x + w - 54 if on else x + w - 114 + 6
    return container(x, y, w, 64, name or f'{text} Toggle', [
        label(text, x, y, w - 160, 64, 30, align=0, name='Label'),
        nd('rect', x + w - 120, y + 8, 120, 48, 'Track', fill=c, stroke='#0B2A80' if on else '#2B3250', sw=3, r=24),
        nd('ellipse', kx - 6 if not on else kx, y + 12, 40, 40, 'Knob', fill='#FFFFFF')])

TEMPLATES = []
def T(id, name, cat, desc, w, h, nodes):
    TEMPLATES.append({'id': id, 'name': name, 'category': cat, 'description': desc, 'w': w, 'h': h, 'nodes': nodes})

W, H = 1920, 1080

# 1 Simulator
T('simulator-hud', 'Simulator HUD', 'Simulator UI', 'Collect-and-sell HUD: currencies, backpack, action buttons.', W, H, [
    container(40, 40, 300, 160, 'Currencies', [chip('gold-coin', '12.5K', 40, 40), chip('gem', '340', 40, 128)]),
    container(740, 30, 440, 76, 'Backpack', [
        nd('rect', 740, 30, 440, 76, 'Background', fill=('#1A2340', '#0E1426'), stroke=EDGE, sw=3, r=38),
        asset('crate', 752, 38, 60, 60, 'Icon'), label('Backpack 45/100', 820, 34, 340, 34, 26, align=0, name='Label'),
        bar(822, 72, 340, 22, .45, '#8CFFB8', '#0BAF55', 'Capacity Bar')]),
    container(1760, 280, 120, 600, 'Side Menu', [icon_btn('store', 'Shop', 1770, 280, 100), icon_btn('pet-cat', 'Pets', 1770, 430, 100),
        icon_btn('crown', 'Rebirth', 1770, 580, 100), icon_btn('settings', 'Settings', 1770, 730, 100)]),
    container(560, 940, 800, 100, 'Actions', [button('SELL', 560, 950, 240, 90, GREEN, GREEN_D, 36), button('UPGRADE', 840, 950, 240, 90, PURPLE, PURPLE_D, 30),
        button('AUTO', 1120, 950, 240, 90, BLUE, BLUE_D, 36)]),
    panel(40, 800, 420, 220, 'Quest Tracker', r=22, children=[
        label('QUEST', 64, 812, 372, 44, 28, align=0, name='Title'), label('Sell 200 items', 64, 860, 372, 40, 24, '#9AAFC8', 0, 'sans', 'Task'),
        bar(64, 912, 372, 30, .6, GOLDG[0], GOLDG[1], 'Progress'), label('120 / 200', 64, 950, 372, 40, 24, align=2, name='Count')])])

# 2 Tycoon
T('tycoon-hud', 'Tycoon HUD', 'Tycoon UI', 'Cash counter, build menu, factory stats and a collect button.', W, H, [
    panel(540, 24, 840, 130, 'Cash Display', r=30, children=[asset('cash-bundle', 570, 40, 100, 100, 'Icon'),
        label('$ 1,250,000', 690, 36, 670, 80, 64, align=0, name='Cash'), label('+ $850 / sec', 690, 108, 670, 36, 26, '#7DFF9E', 0, 'sans', 'Income')]),
    container(40, 240, 280, 500, 'Menu', [button('BUILD', 40, 240, 280, 96, BLUE, BLUE_D, 30), button('UPGRADE', 40, 356, 280, 96, PURPLE, PURPLE_D, 28),
        button('STAFF', 40, 472, 280, 96, GREEN, GREEN_D, 30), button('STATS', 40, 588, 280, 96, GRAY, GRAY_D, 30)]),
    panel(1500, 240, 380, 420, 'Factory Panel', r=24, children=[label('YOUR FACTORY', 1520, 252, 340, 50, 28, name='Title'),
        label('Workers', 1524, 320, 200, 40, 24, '#9AAFC8', 0, 'sans'), label('12', 1700, 320, 160, 40, 28, align=2),
        label('Level', 1524, 370, 200, 40, 24, '#9AAFC8', 0, 'sans'), label('8', 1700, 370, 160, 40, 28, align=2),
        label('Income', 1524, 420, 200, 40, 24, '#9AAFC8', 0, 'sans'), label('$850/s', 1700, 420, 160, 40, 28, align=2),
        label('Next level', 1524, 490, 300, 34, 22, '#9AAFC8', 0, 'sans'), bar(1524, 530, 332, 34, .7, '#8CFFB8', '#0BAF55', 'Level Progress')]),
    button('COLLECT $4,200', 700, 930, 520, 110, GOLDG, GOLD_D, 38, 'Collect Button')])

# 3 RPG
slots = []
for i, a in enumerate(['sword', 'bow', 'shield', 'potion', 'fire', 'lightning']):
    slots.append(slot(630 + i * 112, 940, 100, a, None, i == 0, f'Skill Slot {i+1}'))
    slots.append(label(str(i + 1), 630 + i * 112 + 4, 944, 30, 30, 20, '#9AAFC8', 0, 'sans', f'Key {i+1}'))
T('rpg-hud', 'RPG HUD', 'RPG UI', 'Portrait with HP/MP/XP bars, skill hotbar, minimap and quest tracker.', W, H, [
    container(30, 30, 620, 190, 'Player Frame', [asset('avatar', 30, 40, 130, 130, 'Portrait'),
        label('Hero', 176, 30, 300, 44, 32, align=0, name='Name'), nd('rect', 520, 36, 100, 40, 'Level Badge', fill=('#FFE27A', '#F2A600'), stroke=GOLD_D, sw=3, r=12, text='Lv.12', size=22, tc='#7A4300'),
        bar(176, 84, 440, 36, .78, '#FF7B8C', '#D4142E', 'Health Bar'), bar(176, 128, 440, 30, .55, '#7AC0FF', '#1747C9', 'Mana Bar'),
        bar(176, 168, 440, 20, .4, '#8CFFB8', '#0BAF55', 'XP Bar')]),
    container(1660, 30, 230, 250, 'Minimap', [nd('ellipse', 1670, 30, 220, 220, 'Map', fill=('#244A2F', '#12281A'), stroke='#55A0FF', sw=6, shadow=SH),
        nd('ellipse', 1770, 130, 22, 22, 'Player Dot', fill='#FFE27A', stroke='#FFFFFF', sw=3), nd('ellipse', 1710, 90, 14, 14, 'Enemy Dot', fill='#FF4D5E'),
        label('N', 1735, 34, 50, 34, 22, name='North')]),
    panel(1560, 330, 330, 260, 'Quest Tracker', r=20, children=[label('QUEST', 1580, 340, 290, 44, 26, name='Title'),
        label('Slay 10 goblins', 1580, 392, 290, 36, 22, '#9AAFC8', 0, 'sans'), bar(1580, 436, 290, 26, .7, GOLDG[0], GOLDG[1], 'Progress'),
        label('7 / 10', 1580, 470, 290, 34, 22, align=2, name='Count')]),
    container(630, 940, 680, 100, 'Hotbar', slots),
    panel(30, 780, 520, 260, 'Chat', fill='#0B1220@0.7', r=18, children=[label('[Guild] Kira: Boss in 5 min!', 50, 800, 480, 40, 22, '#7AC0FF', 0, 'sans'),
        label('[System] You found a Gold Key', 50, 846, 480, 40, 22, '#FFE27A', 0, 'sans')])])

# 4 FPS
T('fps-hud', 'FPS HUD', 'FPS UI', 'Crosshair, health and armor, ammo counter, scores and killfeed.', W, H, [
    container(930, 510, 60, 60, 'Crosshair', [nd('rect', 958, 490, 4, 22, 'Top', fill='#FFFFFF'), nd('rect', 958, 568, 4, 22, 'Bottom', fill='#FFFFFF'),
        nd('rect', 888, 538, 22, 4, 'Left', fill='#FFFFFF'), nd('rect', 1010, 538, 22, 4, 'Right', fill='#FFFFFF'), nd('ellipse', 956, 536, 8, 8, 'Dot', fill='#FF4D5E')]),
    container(40, 900, 520, 150, 'Vitals', [asset('heart', 40, 902, 60, 60, 'Health Icon'), bar(110, 914, 330, 36, .85, '#FF7B8C', '#D4142E', 'Health Bar'), label('85', 450, 906, 110, 52, 40, align=0, name='Health'),
        asset('shield', 40, 974, 60, 60, 'Armor Icon'), bar(110, 986, 330, 36, .5, '#7AC0FF', '#1747C9', 'Armor Bar'), label('50', 450, 978, 110, 52, 40, align=0, name='Armor')]),
    container(1440, 880, 440, 170, 'Ammo', [asset('pistol', 1450, 900, 130, 100, 'Weapon'), label('24', 1580, 890, 160, 110, 96, align=2, name='Magazine'),
        label('/ 120', 1750, 940, 130, 60, 36, '#9AAFC8', 0, 'pixel', 'Reserve')]),
    panel(710, 24, 500, 100, 'Scoreboard', r=18, children=[label('12', 720, 30, 100, 88, 56, '#7AC0FF', name='Team A'), label('04:32', 820, 30, 280, 88, 52, name='Timer'),
        label('8', 1100, 30, 100, 88, 56, '#FF8A96', name='Team B')]),
    container(1520, 40, 360, 160, 'Killfeed', [panel(1520, 40 + i * 52, 360, 44, 'Kill', fill='#0B1220@0.7', r=10, sw=0, children=[
        label(t, 1530, 42 + i * 52, 340, 40, 22, c, 1, 'sans')]) for i, (t, c) in enumerate([('Nova  >  Rex', '#FFFFFF'), ('You  >  Blaze', '#FFE27A'), ('Kai  >  Zed', '#FFFFFF')])]),
    panel(40, 40, 260, 260, 'Radar', fill='#0B1220@0.7', r=130, children=[nd('ellipse', 160, 160, 20, 20, 'You', fill='#7DFF9E')])])

# 5 Fighting
T('fighting-hud', 'Fighting Game HUD', 'Fighting Game UI', 'Two health bars, round timer, super meters and combo counter.', W, H, [
    container(60, 50, 800, 120, 'Player 1', [label('PLAYER 1', 60, 50, 400, 40, 28, align=0, name='Name'), bar(60, 92, 800, 52, .8, '#FFE27A', '#F2A600', 'Health Bar'),
        nd('ellipse', 66, 152, 24, 24, 'Round Win 1', fill='#FFD84D', stroke=GOLD_D, sw=3), nd('ellipse', 100, 152, 24, 24, 'Round Win 2', fill='#2B3A55', stroke='#3A4B70', sw=3)]),
    container(1060, 50, 800, 120, 'Player 2', [label('PLAYER 2', 1460, 50, 400, 40, 28, align=2, name='Name'), bar(1060, 92, 800, 52, .45, '#FFE27A', '#F2A600', 'Health Bar'),
        nd('ellipse', 1830, 152, 24, 24, 'Round Win 1', fill='#2B3A55', stroke='#3A4B70', sw=3)]),
    panel(850, 40, 220, 120, 'Round Timer', r=22, children=[label('99', 850, 40, 220, 120, 72, name='Time')]),
    label('ROUND 2', 810, 170, 300, 40, 28, '#9AAFC8', name='Round'),
    container(60, 970, 640, 70, 'Super Meter P1', [label('SUPER', 60, 970, 160, 56, 24, align=0), bar(200, 978, 500, 40, .7, '#FFB347', '#FF3B1F', 'Meter')]),
    container(1220, 970, 640, 70, 'Super Meter P2', [bar(1220, 978, 500, 40, .3, '#FFB347', '#FF3B1F', 'Meter'), label('SUPER', 1730, 970, 130, 56, 24, align=2)]),
    container(80, 400, 500, 160, 'Combo', [label('3 HIT COMBO!', 80, 400, 500, 80, 48, '#FFE27A', 0, name='Combo'), label('Damage 42', 80, 480, 500, 50, 28, '#FFFFFF', 0, 'sans', 'Damage')])])

# 6 Sword fighting
T('sword-fighting-hud', 'Sword Fighting HUD', 'Sword Fighting UI', 'Round timer, players alive, wins/kills, health, ability slots and killfeed.', W, H, [
    panel(700, 24, 520, 130, 'Round Panel', r=24, children=[label('ROUND 3', 700, 30, 520, 50, 34, name='Round'), label('01:24', 700, 76, 330, 70, 56, name='Timer'),
        asset('skull', 1040, 86, 50, 50, 'Alive Icon'), label('6/12', 1096, 82, 110, 58, 34, align=0, name='Alive')]),
    panel(40, 40, 330, 190, 'Stats Panel', r=20, children=[asset('trophy', 60, 62, 70, 70, 'Wins Icon'), label('WINS', 140, 56, 200, 36, 22, '#9AAFC8', 0, 'sans'), label('12', 140, 88, 200, 50, 40, align=0),
        asset('sword', 60, 142, 70, 70, 'Kills Icon'), label('KILLS', 140, 138, 200, 36, 22, '#9AAFC8', 0, 'sans'), label('87', 140, 168, 200, 50, 40, align=0)]),
    container(500, 930, 920, 120, 'Player Bars', [bar(560, 940, 800, 46, .75, '#FF7B8C', '#D4142E', 'Health Bar'), bar(620, 996, 680, 26, .6, '#FFE27A', '#F2A600', 'Stamina Bar'),
        label('100', 500, 936, 56, 54, 28, name='Health Icon')]),
    container(770, 810, 380, 110, 'Abilities', [slot(770, 810, 110, 'sword', None, True, 'Slash'), slot(905, 810, 110, 'shield', None, False, 'Block'), slot(1040, 810, 110, 'lightning', None, False, 'Dash'),
        label('Q', 778, 812, 30, 30, 20, '#9AAFC8', 0, 'sans'), label('E', 913, 812, 30, 30, 20, '#9AAFC8', 0, 'sans'), label('R', 1048, 812, 30, 30, 20, '#9AAFC8', 0, 'sans')]),
    container(1500, 40, 380, 150, 'Killfeed', [panel(1500, 40 + i * 52, 380, 44, 'Kill', fill='#0B1220@0.7', r=10, sw=0, children=[
        label(t, 1510, 42 + i * 52, 360, 40, 22, '#FFFFFF', 1, 'sans')]) for i, t in enumerate(['Zed  >  Kira', 'You  >  Nova', 'Rex  >  Jay'])])])

# 7 Survival
hot = []
for i, a in enumerate([('crate', '3'), ('hammer', None), ('bow', None), (None, None), ('potion', '5'), (None, None), (None, None), (None, None)]):
    hot.append(slot(610 + i * 104, 960, 94, a[0], a[1], i == 1, f'Hotbar Slot {i+1}'))
vit = []
for i, (a, c1, c2, nm, p) in enumerate([('heart', '#FF7B8C', '#D4142E', 'Health', .9), ('basket', '#FFE27A', '#F2A600', 'Food', .6), ('potion', '#7AC0FF', '#1747C9', 'Water', .45), ('lightning', '#8CFFB8', '#0BAF55', 'Stamina', .8)]):
    y = 800 + i * 62
    vit += [asset(a, 40, y, 50, 50, f'{nm} Icon'), bar(100, y + 8, 340, 34, p, c1, c2, f'{nm} Bar')]
T('survival-hud', 'Survival HUD', 'Survival UI', 'Vitals, hotbar, compass, day counter and crafting progress.', W, H, [
    container(40, 790, 420, 260, 'Vitals', vit), container(600, 950, 840, 110, 'Hotbar', hot),
    container(660, 24, 600, 70, 'Compass', [nd('rect', 660, 24, 600, 60, 'Strip', fill='#0B1220@0.7', stroke=EDGE, sw=2, r=30),
        label('W', 690, 24, 60, 60, 26, '#9AAFC8', name='W'), label('NW', 790, 24, 70, 60, 22, '#9AAFC8', name='NW'), label('N', 940, 24, 60, 60, 30, '#FF8A96', name='N'),
        label('NE', 1060, 24, 70, 60, 22, '#9AAFC8', name='NE'), label('E', 1170, 24, 60, 60, 26, '#9AAFC8', name='E')]),
    panel(1560, 30, 330, 120, 'Time Panel', r=20, children=[label('DAY 3', 1560, 36, 330, 56, 36, name='Day'), label('14:20', 1560, 90, 330, 50, 34, '#FFE27A', name='Clock')]),
    panel(1500, 880, 390, 150, 'Crafting', r=20, children=[label('Crafting: Wooden Axe', 1516, 892, 360, 40, 24, align=0, name='Task'), bar(1516, 944, 358, 34, .65, '#FFE27A', '#F2A600', 'Craft Progress'),
        label('Cancel', 1516, 986, 358, 36, 22, '#9AAFC8', 2, 'sans', 'Cancel Hint')])])

# 8 Obby
T('obby-hud', 'Obby HUD', 'Obby UI', 'Stage progress, run timer, deaths counter, checkpoint and skip stage.', W, H, [
    panel(640, 24, 640, 150, 'Stage Panel', r=26, children=[label('STAGE 12 / 50', 640, 30, 640, 64, 44, name='Stage'), bar(680, 108, 560, 40, .24, '#8CFFB8', '#0BAF55', 'Stage Progress')]),
    container(40, 40, 330, 190, 'Run Stats', [panel(40, 40, 330, 84, 'Timer', r=20, children=[label('02:41.35', 40, 40, 330, 84, 40, name='Time')]),
        panel(40, 140, 330, 84, 'Deaths', r=20, children=[asset('skull', 56, 154, 56, 56, 'Icon'), label('Deaths 7', 120, 140, 240, 84, 30, align=0, name='Deaths')])]),
    container(40, 900, 360, 150, 'Checkpoint', [button('CHECKPOINT', 40, 940, 360, 100, BLUE, BLUE_D, 28)]),
    container(1480, 900, 400, 150, 'Skip', [button('SKIP STAGE', 1480, 940, 400, 100, GOLDG, GOLD_D, 30), asset('gem', 1830, 906, 48, 48, 'Price Icon'), label('20', 1750, 900, 80, 50, 30, align=2, name='Price')]),
    button('SPECTATE', 800, 960, 320, 80, GRAY, GRAY_D, 26, 'Spectate Button')])

# 9 Pet sim
pets = []
for i in range(5):
    pets.append(slot(700 + i * 120, 930, 108, 'pet-cat', f'Lv{i+3}', i == 0, f'Pet Slot {i+1}'))
T('pet-simulator-hud', 'Pet Simulator HUD', 'Pet Simulator UI', 'Currencies, egg hatching, equipped pets and menu buttons.', W, H, [
    container(560, 30, 800, 80, 'Currencies', [chip('gold-coin', '8.2M', 560, 30, 250, 72), chip('gem', '12.4K', 835, 30, 250, 72), chip('diamond', '86', 1110, 30, 250, 72)]),
    container(30, 260, 120, 600, 'Side Menu', [icon_btn('pet-cat', 'Pets', 40, 260, 100), icon_btn('gift-box', 'Eggs', 40, 410, 100), icon_btn('collectible-card', 'Index', 40, 560, 100), icon_btn('share', 'Trade', 40, 710, 100)]),
    panel(1460, 240, 420, 560, 'Egg Panel', r=26, children=[label('MYTHIC EGG', 1470, 250, 400, 50, 32, name='Title'),
        nd('ellipse', 1560, 330, 220, 280, 'Egg', fill=('#FFF4D6', '#F2C879'), stroke='#B8742E', sw=5, shadow=SH), nd('ellipse', 1620, 420, 36, 36, 'Spot 1', fill='#8CFFB8'), nd('ellipse', 1690, 500, 44, 44, 'Spot 2', fill='#FF9CF2'),
        button('HATCH x1', 1490, 650, 360, 70, GREEN, GREEN_D, 28), asset('gem', 1500, 726, 40, 40, 'Cost Icon'), label('1,500', 1544, 720, 300, 52, 30, align=0, name='Cost')]),
    container(690, 920, 640, 130, 'Equipped Pets', pets), button('REBIRTH', 1620, 940, 260, 90, PURPLE, PURPLE_D, 30)])

# 10 Inventory
items = ['sword', 'shield', 'potion', 'key', 'crate', 'bomb', 'bow', 'hammer', 'gold-ingot', 'magnet', 'pistol', 'crown']
grid = []
for i in range(24):
    gx, gy = 300 + (i % 6) * 134, 270 + (i // 6) * 134
    grid.append(slot(gx, gy, 120, items[i] if i < len(items) else None, str(i % 5 + 1) if i in (2, 4, 8) else None, i == 0, f'Slot {i+1}'))
win = window(260, 100, 1400, 880, 'INVENTORY')
win['children'] += [tabs(300, 124 + 100, ['All', 'Weapons', 'Armor', 'Items'], 0, 170, 56, 10)] 
T('inventory', 'Inventory', 'Inventory UI', 'Window with tabs, a 6x4 slot grid and an item detail panel.', W, H, [
    dim(W, H), win, container(300, 270, 800, 540, 'Slot Grid', grid),
    panel(1130, 250, 490, 640, 'Item Details', r=22, fill=('#1C2D4F', '#101B33'), children=[asset('sword', 1230, 270, 290, 230, 'Item Art'), label('Iron Sword', 1150, 510, 450, 56, 40, name='Item Name'),
        nd('rect', 1300, 572, 150, 38, 'Rarity', fill=BLUE, r=19, text='RARE', size=20), label('Damage', 1160, 630, 250, 36, 24, '#9AAFC8', 0, 'sans'), label('24', 1440, 630, 150, 36, 28, align=2),
        label('Speed', 1160, 676, 250, 36, 24, '#9AAFC8', 0, 'sans'), label('1.2', 1440, 676, 150, 36, 28, align=2), button('EQUIP', 1160, 770, 210, 76, GREEN, GREEN_D, 28), button('DROP', 1390, 770, 210, 76, RED, RED_D, 28)]),
    label('18 / 24', 300, 910, 300, 50, 28, '#9AAFC8', 0, name='Capacity')])

# 11 Shop
cards = []
prod = [('sword', 'Flame Blade', '1,200', 'gold-coin'), ('shield', 'Guardian Shield', '900', 'gold-coin'), ('potion', 'Mega Potion', '150', 'gem'),
        ('crown', 'Royal Crown', '75', 'gem'), ('treasure-chest', 'Loot Chest', '300', 'gem'), ('key', 'Golden Key', '500', 'gold-coin')]
for i, (a, nm, pr, cur) in enumerate(prod):
    cx, cy = 280 + (i % 3) * 460, 290 + (i // 3) * 340
    cards.append(panel(cx, cy, 430, 320, f'Product {i+1}', r=22, fill=('#1C2D4F', '#101B33'), children=[asset(a, cx + 115, cy + 14, 200, 140, 'Art'), label(nm, cx, cy + 158, 430, 44, 30, name='Name'),
        nd('rect', cx + 50, cy + 220, 330, 72, 'Buy Button', fill=GREEN, stroke=GREEN_D, sw=3, r=18), asset(cur, cx + 70, cy + 230, 52, 52, 'Price Icon'), label(pr, cx + 130, cy + 220, 230, 72, 32, align=0, name='Price')]))
win = window(240, 80, 1440, 940, 'SHOP')
win['children'] += [tabs(280, 196, ['Weapons', 'Skins', 'Boosts', 'Gems'], 0, 200, 60, 12), chip('gold-coin', '8.2M', 1200, 118, 220, 58, 'Coins', False), chip('gem', '340', 1440, 118, 200, 58, 'Gems', False)]
win['children'] = win['children'][:-2]  # keep header clean; chips below
T('shop', 'Shop', 'Shop UI', 'Tabbed shop window with product cards and buy buttons.', W, H, [dim(W, H), win,
    container(1140, 196, 520, 60, 'Currencies', [chip('gold-coin', '8.2M', 1140, 196, 250, 60, 'Coins', False), chip('gem', '340', 1410, 196, 250, 60, 'Gems', False)]), container(280, 290, 1360, 680, 'Products', cards)])

# 12 Main menu
T('main-menu', 'Main Menu', 'Main Menu', 'Title screen with play, shop, settings and quit buttons.', W, H, [
    backdrop(W, H), nd('ellipse', 1160, 180, 640, 640, 'Glow', fill='#2583FF@0.18'), asset('treasure-chest', 1220, 240, 520, 520, 'Hero Art'),
    label('GAME TITLE', 160, 120, 900, 180, 120, '#FFFFFF', 0, name='Game Title'), label('The ultimate adventure', 168, 290, 700, 50, 32, '#9AAFC8', 0, 'sans', 'Tagline'),
    container(160, 400, 540, 520, 'Menu Buttons', [button('PLAY', 160, 400, 540, 124, GREEN, GREEN_D, 56), button('SHOP', 160, 548, 540, 96, BLUE, BLUE_D, 38),
        button('SETTINGS', 160, 668, 540, 96, GRAY, GRAY_D, 38), button('QUIT', 160, 788, 540, 96, RED, RED_D, 38)]),
    container(1380, 40, 500, 80, 'Top Bar', [chip('gold-coin', '8.2M', 1380, 40, 250, 64, 'Coins', False), chip('gem', '340', 1650, 40, 230, 64, 'Gems', False)]),
    label('v1.0.0', 160, 1000, 200, 40, 22, '#9AAFC8', 0, 'sans', 'Version'), circle_btn('share', 1760, 960, 90, name='Share Button')])

# 13 Settings
win = window(460, 100, 1000, 880, 'SETTINGS')
T('settings-menu', 'Settings Menu', 'Settings Menu', 'Tabs, sliders, toggles and quality selector.', W, H, [dim(W, H), win,
    tabs(500, 220, ['Audio', 'Graphics', 'Controls'], 0, 200, 60, 14),
    slider_row(520, 340, 880, 'Music', .7), slider_row(520, 430, 880, 'Sound FX', .85), toggle_row(520, 540, 880, 'Vibration', True), toggle_row(520, 630, 880, 'Notifications', False),
    container(520, 730, 880, 80, 'Quality', [label('Quality', 520, 730, 320, 70, 30, align=0, name='Label'), button('LOW', 860, 736, 160, 60, GRAY, GRAY_D, 24, r=14),
        button('MED', 1040, 736, 160, 60, BLUE, BLUE_D, 24, r=14), button('HIGH', 1220, 736, 160, 60, GRAY, GRAY_D, 24, r=14)]),
    button('RESET', 540, 870, 320, 80, GRAY, GRAY_D, 30), button('SAVE', 1060, 870, 320, 80, GREEN, GREEN_D, 30)])

# 14 Loading
T('loading-screen', 'Loading Screen', 'Loading Screen', 'Title, progress bar with percentage and a gameplay tip.', W, H, [
    backdrop(W, H, '#10224A', '#050810'), asset('star', 810, 170, 300, 300, 'Logo'), label('GAME TITLE', 360, 480, 1200, 140, 100, name='Game Title'),
    label('Loading... 65%', 460, 790, 1000, 50, 32, '#9AAFC8', name='Status'), bar(460, 850, 1000, 44, .65, '#7AC0FF', '#2583FF', 'Loading Bar'),
    panel(560, 940, 800, 90, 'Tip', fill='#0B1220@0.7', r=20, children=[label('TIP: Collect coins to upgrade your gear!', 580, 940, 760, 90, 26, '#FFE27A', 1, 'sans', 'Tip Text')]),
    asset('spinner', 1520, 826, 90, 90, 'Spinner')])

# 15 Profile
badges = [asset(a, 640 + i * 150, 800, 120, 120, f'Badge {i+1}') for i, a in enumerate(['achievement', 'medal', 'trophy', 'crown', 'star', 'fire'])]
win = window(360, 90, 1200, 900, 'PROFILE')
stats = []
for i, (ic, k, v) in enumerate([('trophy', 'Wins', '128'), ('skull', 'Kills', '1,042'), ('lightning', 'Playtime', '86h'), ('gold-coin', 'Coins', '1.2M'), ('crown', 'Rank', '#34'), ('fire', 'Streak', '7')]):
    sx, sy = 640 + (i % 3) * 300, 300 + (i // 3) * 140
    stats.append(panel(sx, sy, 280, 120, f'{k} Stat', fill=('#1C2D4F', '#101B33'), r=18, children=[asset(ic, sx + 14, sy + 24, 70, 70, 'Icon'), label(k, sx + 94, sy + 14, 180, 36, 22, '#9AAFC8', 0, 'sans'), label(v, sx + 94, sy + 50, 180, 56, 38, align=0)]))
T('player-profile', 'Player Profile', 'Player Profile', 'Avatar, level, stats grid and badges.', W, H, [dim(W, H), win,
    container(400, 220, 220, 500, 'Identity', [asset('avatar', 400, 220, 220, 220, 'Avatar'), label('PlayerName', 380, 450, 260, 50, 30, name='Name'),
        nd('rect', 430, 510, 160, 44, 'Level Badge', fill=GOLDG, stroke=GOLD_D, sw=3, r=14, text='LEVEL 24', size=22, tc='#7A4300'), bar(400, 570, 220, 26, .62, '#8CFFB8', '#0BAF55', 'XP Bar')]),
    container(640, 300, 880, 270, 'Stats', stats), label('BADGES', 640, 720, 300, 50, 30, align=0, name='Badges Title'), container(640, 800, 880, 120, 'Badges', badges),
    button('ADD FRIEND', 390, 640, 240, 70, GREEN, GREEN_D, 22), button('MESSAGE', 390, 726, 240, 70, BLUE, BLUE_D, 22)])

# 16 Leaderboard
rows = []
data = [('Ninja_King', '98,420'), ('SwordMaster', '91,310'), ('Kira', '87,775'), ('Zed', '74,120'), ('Nova', '70,654'), ('Rex', '65,008'), ('BlazeFox', '60,221'), ('Jay', '55,900')]
for i, (nm, sc) in enumerate(data):
    ry = 330 + i * 78
    tint = [('#5A4A10', '#3A2E08'), ('#454B57', '#2A2F3A'), ('#5A3A1E', '#3A2410')][i] if i < 3 else ('#1C2D4F', '#101B33')
    kids = [nd('rect', 520, ry, 880, 70, 'Row Background', fill=tint, stroke=EDGE, sw=2, r=16)]
    if i < 3: kids.append(asset(['crown', 'medal', 'trophy'][i], 530, ry + 6, 58, 58, 'Rank Icon'))
    else: kids.append(label(f'#{i+1}', 524, ry, 70, 70, 28, '#9AAFC8', name='Rank'))
    kids += [asset('avatar', 610, ry + 8, 54, 54, 'Avatar'), label(nm, 680, ry, 420, 70, 30, align=0, name='Player'), label(sc, 1100, ry, 280, 70, 30, '#FFE27A', 2, name='Score')]
    rows.append(container(520, ry, 880, 70, f'Row {i+1}', kids))
win = window(460, 70, 1000, 940, 'LEADERBOARD')
T('leaderboard', 'Leaderboard', 'Leaderboard', 'Ranked list with top-3 highlights and your own row.', W, H, [dim(W, H), win, tabs(520, 190, ['Daily', 'Weekly', 'All Time'], 2, 200, 60, 14),
    label('RANK', 520, 266, 120, 50, 22, '#9AAFC8', 0, 'sans', 'Rank Header'), label('PLAYER', 680, 266, 200, 50, 22, '#9AAFC8', 0, 'sans', 'Player Header'), label('SCORE', 1220, 266, 160, 50, 22, '#9AAFC8', 2, 'sans', 'Score Header'),
    container(520, 330, 880, 620, 'Rows', rows),
    container(520, 950, 880, 70, 'Your Row', [nd('rect', 520, 950, 880, 56, 'Row Background', fill=BLUE, stroke='#9BD0FF', sw=3, r=16), label('#34', 530, 950, 80, 56, 26, name='Rank'), label('You', 680, 950, 400, 56, 28, align=0, name='Player'), label('12,450', 1100, 950, 280, 56, 28, align=2, name='Score')])])

# 17 Quests
qs = []
for i, (ic, t, d, p, g, c1, c2) in enumerate([('sword', 'Monster Hunter', 'Defeat 20 enemies', 1.0, True, '#8CFFB8', '#0BAF55'), ('gold-coin', 'Treasure Seeker', 'Collect 1,000 coins', .6, False, '#FFE27A', '#F2A600'),
        ('treasure-chest', 'Chest Opener', 'Open 5 chests', .4, False, '#7AC0FF', '#1747C9'), ('fire', 'On Fire', 'Win 3 rounds in a row', .33, False, '#FF9A2A', '#E8321A')]):
    qy = 340 + i * 156
    qs.append(panel(400, qy, 1120, 144, f'Quest {i+1}', fill=('#1C2D4F', '#101B33'), r=20, children=[asset(ic, 420, qy + 22, 100, 100, 'Icon'), label(t, 540, qy + 12, 480, 46, 32, align=0, name='Title'),
        label(d, 540, qy + 56, 480, 36, 22, '#9AAFC8', 0, 'sans', 'Description'), bar(540, qy + 98, 420, 30, p, c1, c2, 'Progress'), label(f'{int(p*100)}%', 970, qy + 94, 80, 38, 22, align=0, name='Percent'),
        asset('gold-coin', 1060, qy + 20, 44, 44, 'Reward 1'), label('500', 1108, qy + 14, 100, 56, 28, align=0), asset('gem', 1060, qy + 74, 44, 44, 'Reward 2'), label('5', 1108, qy + 68, 100, 56, 28, align=0),
        button('CLAIM' if g else 'GO', 1290, qy + 34, 200, 76, GOLDG if g else GRAY, GOLD_D if g else GRAY_D, 28, 'Claim Button' if g else 'Go Button')]))
win = window(360, 90, 1200, 900, 'QUESTS')
T('quest-system', 'Quest System', 'Quest System', 'Daily quests with progress, rewards and claim buttons.', W, H, [dim(W, H), win, tabs(400, 214, ['Daily', 'Weekly', 'Story'], 0, 200, 60, 14), container(400, 340, 1120, 624, 'Quest List', qs)])

# 18 Trading
def offer(x, title, filled):
    sl = []
    for i in range(12):
        sl.append(slot(x + 30 + (i % 4) * 130, 330 + (i // 4) * 130, 118, ['sword', 'potion', 'gem', 'crown', 'key'][i % 5] if i < filled else None, None, False, f'Slot {i+1}'))
    return panel(x, 230, 590, 600, title, fill=('#1C2D4F', '#101B33'), r=22, children=[label(title.upper(), x, 240, 590, 56, 32, name='Title')] + sl + [chip('gold-coin', '2,500', x + 130, 735, 330, 64, 'Coins Offered', False)])
win = window(210, 80, 1500, 920, 'TRADE WITH PLAYER2')
T('trading', 'Trading Interface', 'Trading Interface', 'Two offer panels with item slots, accept/decline and status.', W, H, [dim(W, H), win, offer(250, 'Your Offer', 5), offer(1080, 'Their Offer', 3),
    container(860, 330, 200, 400, 'Actions', [button('ACCEPT', 850, 340, 220, 90, GREEN, GREEN_D, 28), button('DECLINE', 850, 450, 220, 90, RED, RED_D, 28), asset('share', 905, 580, 110, 110, 'Swap Icon')]),
    panel(560, 880, 800, 80, 'Status', fill='#0B1220@0.7', r=40, children=[label('Waiting for Player2 to accept...', 560, 880, 800, 80, 26, '#FFE27A', 1, 'sans', 'Status Text')])])

# 19 Battle pass
rew = [('gold-coin', '500'), ('potion', 'x3'), ('gem', '25'), ('crate', 'x1'), ('key', 'x2'), ('sword', 'Rare'), ('crown', 'Epic')]
bp = []
for row, (ttl, y0, prem) in enumerate([('FREE', 340, False), ('PREMIUM', 640, True)]):
    for i, (a, tx) in enumerate(rew):
        cx = 265 + i * 230; done = i < 3
        k = [nd('rect', cx, y0, 210, 260, 'Card Background', fill=('#2A1C52', '#160F30') if prem else ('#1C2D4F', '#101B33'), stroke='#FFC83D' if prem else EDGE, sw=3, r=18),
             label(f'{i+1}', cx, y0 + 6, 210, 40, 26, '#9AAFC8', name='Tier'), asset(a, cx + 40, y0 + 50, 130, 120, 'Reward'), label(tx, cx, y0 + 180, 210, 44, 30, name='Amount')]
        if done: k.append(asset('check', cx + 150, y0 + 200, 50, 50, 'Claimed'))
        if prem and not done: k.append(asset('lock', cx + 150, y0 + 200, 50, 50, 'Locked'))
        bp.append(container(cx, y0, 210, 260, f'{ttl.title()} Tier {i+1}', k))
T('battle-pass', 'Battle Pass', 'Battle Pass', 'Seasonal reward track with free and premium rows.', W, H, [backdrop(W, H, '#241352', '#07050F'),
    panel(160, 50, 1600, 200, 'Header', fill=('#3A1F7A', '#1D0F45'), stroke='#B58CFF', sw=4, r=30, children=[label('SEASON 4 PASS', 190, 56, 800, 90, 64, '#FFFFFF', 0, name='Title'),
        nd('rect', 190, 150, 110, 56, 'Level Badge', fill=GOLDG, stroke=GOLD_D, sw=3, r=14, text='Lv.18', size=28, tc='#7A4300'), bar(320, 156, 760, 44, .55, '#C77DFF', '#6A1FD0', 'Season XP'),
        button('GET PREMIUM', 1340, 80, 380, 110, GOLDG, GOLD_D, 34, 'Buy Premium Button')]),
    label('FREE', 90, 280, 160, 50, 26, '#9AAFC8', 0, name='Free Label'), label('PREMIUM', 70, 590, 200, 50, 26, '#FFC83D', 0, name='Premium Label'), container(265, 340, 1590, 560, 'Reward Tracks', bp),
    button('CLAIM ALL', 780, 950, 360, 90, GREEN, GREEN_D, 32)])

# 20 Mobile HUD portrait
PW, PH = 1080, 1920
T('mobile-hud', 'Mobile HUD (Portrait)', 'Mobile HUD', 'Portrait touch HUD: joystick, action buttons, currencies and pause.', PW, PH, [
    container(30, 40, 1020, 80, 'Top Bar', [circle_btn(None, 30, 40, 80, name='Pause Button', text='II', size=34), chip('gold-coin', '8.2K', 140, 44, 300, 72, 'Coins', False), chip('gem', '120', 460, 44, 280, 72, 'Gems', False),
        asset('avatar', 960, 40, 90, 90, 'Avatar')]),
    panel(240, 160, 600, 90, 'Objective', fill='#0B1220@0.7', r=22, children=[label('Reach the castle  0/1', 240, 160, 600, 90, 28, '#FFE27A', 1, 'sans', 'Objective Text')]),
    container(60, 1180, 480, 640, 'Joystick', [nd('ellipse', 70, 1500, 340, 340, 'Joystick Base', fill='#FFFFFF@0.1', stroke='#FFFFFF@0.35', sw=5), nd('ellipse', 160, 1590, 160, 160, 'Joystick Knob', fill=('#9BD0FF', '#2583FF'), stroke='#FFFFFF', sw=4)]),
    bar(60, 1400, 460, 44, .8, '#FF7B8C', '#D4142E', 'Health Bar'),
    container(640, 1480, 400, 400, 'Action Buttons', [circle_btn('sword', 760, 1590, 230, ('#FF8A96', '#D4142E'), '#FFFFFF', 'Attack Button'), circle_btn('arrow-up', 640, 1520, 150, name='Jump Button'),
        circle_btn('lightning', 700, 1400, 130, ('#C77DFF', '#6A1FD0'), '#FFFFFF', 'Skill Button')]),
    container(860, 280, 190, 190, 'Minimap', [nd('ellipse', 860, 280, 190, 190, 'Map', fill=('#244A2F', '#12281A'), stroke='#55A0FF', sw=5)])])

# ------------------------------------------------------------------ components (origin 0,0)
COMPONENTS = []
def C(id, name, cat, w, h, root):
    COMPONENTS.append({'id': id, 'name': name, 'category': cat, 'w': w, 'h': h, 'root': root})
def shifted(kids): return kids

C('primary-button', 'Primary Button', 'Buttons', 320, 96, button('PLAY', 0, 0, 320, 96, GREEN, GREEN_D, 34, 'Primary Button'))
C('secondary-button', 'Secondary Button', 'Buttons', 320, 96, button('BACK', 0, 0, 320, 96, GRAY, GRAY_D, 34, 'Secondary Button'))
C('danger-button', 'Danger Button', 'Buttons', 320, 96, button('DELETE', 0, 0, 320, 96, RED, RED_D, 32, 'Danger Button'))
C('gold-button', 'Gold Button', 'Buttons', 320, 96, button('CLAIM', 0, 0, 320, 96, GOLDG, GOLD_D, 34, 'Gold Button'))
C('icon-button', 'Icon Button', 'Buttons', 120, 140, icon_btn('settings', 'Settings', 0, 0, 120, 'Icon Button'))
C('coin-display', 'Coin Display', 'Currency', 300, 72, chip('gold-coin', '12.5K', 0, 0, 300, 72, 'Coin Display'))
C('gem-display', 'Gem Display', 'Currency', 300, 72, chip('gem', '340', 0, 0, 300, 72, 'Gem Display'))
C('health-bar', 'Health Bar', 'HUD', 520, 60, container(0, 0, 520, 60, 'Health Bar', [asset('heart', 0, 0, 60, 60, 'Icon'), bar(70, 10, 360, 40, .8, '#FF7B8C', '#D4142E', 'Bar'), label('80', 440, 0, 80, 60, 32, align=0, name='Value')]))
C('xp-bar', 'XP Bar', 'HUD', 620, 56, container(0, 0, 620, 56, 'XP Bar', [nd('rect', 0, 0, 110, 56, 'Level Badge', fill=GOLDG, stroke=GOLD_D, sw=3, r=14, text='Lv.5', size=26, tc='#7A4300'), bar(124, 8, 496, 40, .55, '#8CFFB8', '#0BAF55', 'Bar')]))
C('inventory-slot', 'Inventory Slot', 'Inventory', 140, 140, slot(0, 0, 140, 'sword', '3', False, 'Inventory Slot'))
C('item-card', 'Item Card', 'Inventory', 300, 400, panel(0, 0, 300, 400, 'Item Card', fill=('#1C2D4F', '#101B33'), r=22, children=[asset('shield', 50, 30, 200, 170, 'Art'), label('Guardian Shield', 0, 212, 300, 50, 28, name='Name'),
    nd('rect', 75, 270, 150, 38, 'Rarity', fill=PURPLE, r=19, text='EPIC', size=20), button('EQUIP', 40, 322, 220, 56, GREEN, GREEN_D, 24, 'Equip Button')]))
C('shop-product', 'Shop Product', 'Shop', 360, 460, panel(0, 0, 360, 460, 'Shop Product', fill=('#1C2D4F', '#101B33'), r=22, children=[asset('treasure-chest', 50, 24, 260, 200, 'Art'), label('Loot Chest', 0, 236, 360, 50, 34, name='Name'),
    label('Contains 3 rewards', 0, 288, 360, 36, 22, '#9AAFC8', 1, 'sans', 'Description'), nd('rect', 40, 350, 280, 80, 'Buy Button', fill=GREEN, stroke=GREEN_D, sw=3, r=20), asset('gem', 58, 362, 56, 56, 'Price Icon'), label('300', 120, 350, 190, 80, 36, align=0, name='Price')]))
C('popup', 'Popup', 'Popups', 800, 520, panel(0, 0, 800, 520, 'Popup', fill=('#16233D', '#0C1424'), stroke='#3E6BC4', sw=4, r=28, children=[nd('rect', 4, 4, 792, 92, 'Header', fill=BLUE, r=22), label('NOTICE', 40, 4, 600, 92, 42, align=0, name='Title'),
    button('X', 710, 18, 64, 64, RED, RED_D, 30, 'Close Button', r=16), label('Are you sure you want to continue?', 40, 130, 720, 200, 32, '#FFFFFF', 1, 'sans', 'Message'), button('CANCEL', 70, 380, 300, 90, GRAY, GRAY_D, 30), button('CONFIRM', 430, 380, 300, 90, GREEN, GREEN_D, 30)]))
nav = []
for i, (a, t) in enumerate([('home', 'Home'), ('store', 'Shop'), ('treasure-chest', 'Loot'), ('friends', 'Social'), ('settings', 'More')]):
    nx = 20 + i * 190
    nav.append(container(nx, 10, 170, 100, f'{t} Tab', [nd('rect', nx, 8, 170, 104, 'Highlight', fill='#2583FF@0.35', r=18) if i == 0 else nd('rect', nx, 8, 170, 104, 'Highlight', fill=None), asset(a, nx + 55, 14, 60, 60, 'Icon'), label(t, nx, 78, 170, 30, 20, name='Label')]))
C('nav-bar', 'Navigation Bar', 'Navigation', 980, 120, panel(0, 0, 980, 120, 'Navigation Bar', r=30, children=nav))
C('profile-card', 'Profile Card', 'Social', 640, 220, panel(0, 0, 640, 220, 'Profile Card', r=24, children=[asset('avatar', 20, 20, 180, 180, 'Avatar'), label('PlayerName', 220, 24, 400, 56, 36, align=0, name='Name'),
    nd('rect', 220, 90, 150, 40, 'Level Badge', fill=GOLDG, stroke=GOLD_D, sw=3, r=12, text='LEVEL 24', size=20, tc='#7A4300'), bar(220, 150, 390, 34, .62, '#8CFFB8', '#0BAF55', 'XP Bar')]))
tb = [nd('button', i * 218, 0, 206, 72, f'{t} Tab', fill=BLUE if i == 0 else ('#2A3550', '#1B2438'), stroke=BLUE_D if i == 0 else '#3A4B70', sw=3, r=18, text=t, size=26) for i, t in enumerate(['Weapons', 'Armor', 'Items', 'Pets'])]
C('tab-bar', 'Tab Bar', 'Navigation', 868, 72, container(0, 0, 868, 72, 'Tab Bar', tb))
C('notification', 'Notification Toast', 'Popups', 640, 120, panel(0, 0, 640, 120, 'Notification', fill=('#16233D', '#0C1424'), stroke='#3E6BC4', r=22, children=[asset('check', 20, 24, 72, 72, 'Icon'),
    label('Success!', 110, 14, 440, 50, 32, align=0, name='Title'), label('Item added to inventory.', 110, 62, 440, 40, 22, '#9AAFC8', 0, 'sans', 'Message'), button('X', 570, 40, 44, 44, GRAY, GRAY_D, 22, 'Close Button', r=12)]))
C('toggle-row', 'Toggle Row', 'Settings', 700, 64, toggle_row(0, 0, 700, 'Vibration', True))
C('slider-row', 'Slider Row', 'Settings', 700, 64, slider_row(0, 0, 700, 'Music', .7))
C('quest-row', 'Quest Row', 'Rows', 900, 130, panel(0, 0, 900, 130, 'Quest Row', fill=('#1C2D4F', '#101B33'), r=20, children=[asset('sword', 20, 15, 100, 100, 'Icon'), label('Monster Hunter', 140, 10, 420, 44, 30, align=0, name='Title'),
    bar(140, 78, 380, 30, .6, '#FFE27A', '#F2A600', 'Progress'), button('CLAIM', 660, 26, 220, 78, GOLDG, GOLD_D, 26, 'Claim Button')]))
C('leaderboard-row', 'Leaderboard Row', 'Rows', 880, 70, container(0, 0, 880, 70, 'Leaderboard Row', [nd('rect', 0, 0, 880, 70, 'Background', fill=('#1C2D4F', '#101B33'), stroke=EDGE, sw=2, r=16),
    label('#4', 4, 0, 70, 70, 28, '#9AAFC8', name='Rank'), asset('avatar', 90, 8, 54, 54, 'Avatar'), label('PlayerName', 160, 0, 420, 70, 30, align=0, name='Player'), label('74,120', 580, 0, 280, 70, 30, '#FFE27A', 2, name='Score')]))

# ------------------------------------------------------------------ write
os.makedirs(os.path.join(ROOT, 'assets/templates'), exist_ok=True)
json.dump({'format': 'rigma-kit', 'version': 1, 'templates': TEMPLATES}, open(os.path.join(ROOT, 'assets/templates/rigma-templates.json'), 'w'), separators=(',', ':'))
json.dump({'format': 'rigma-kit', 'version': 1, 'components': COMPONENTS}, open(os.path.join(ROOT, 'assets/templates/rigma-components.json'), 'w'), separators=(',', ':'))
print(len(TEMPLATES), 'templates,', len(COMPONENTS), 'components')

# ------------------------------------------------------------------ SVG preview
def rgba(c): return f"#{(c>>16)&255:02x}{(c>>8)&255:02x}{c&255:02x}", ((c >> 24) & 255) / 255
_GID = [0]
class R:
    def __init__(self): self.defs = []; self.i = 0
    def fillattr(self, n):
        if not n.get('hasFill', True): return ' fill="none"'
        c, a = rgba(n.get('fill', col('#2583FF')))
        if n.get('gradient'):
            c2, _ = rgba(n['fill2']); ang = math.radians(n.get('gradAngle', 90)); dx, dy = math.cos(ang), math.sin(ang); ln = (abs(dx) + abs(dy)) / 2
            _GID[0] += 1; gid = f"g{_GID[0]}"
            self.defs.append(f'<linearGradient id="{gid}" x1="{.5-dx*ln:.3f}" y1="{.5-dy*ln:.3f}" x2="{.5+dx*ln:.3f}" y2="{.5+dy*ln:.3f}"><stop offset="0" stop-color="{c}"/><stop offset="1" stop-color="{c2}"/></linearGradient>')
            return f' fill="url(#{gid})"'
        return f' fill="{c}" fill-opacity="{a:.2f}"'
    def strokeattr(self, n):
        if n.get('strokeWidth', 0) > 0:
            c, a = rgba(n['strokeColor']); return f' stroke="{c}" stroke-opacity="{a:.2f}" stroke-width="{n["strokeWidth"]}" stroke-linejoin="round" stroke-linecap="round"'
        return ''
    def text(self, n):
        if not n.get('text'): return ''
        c, a = rgba(n.get('textColor', 0xFFFFFFFF)); al = n.get('textAlign', 1); pad = n.get('padding', 0)
        x = n['x'] + (pad if al == 0 else (n['w'] / 2 if al == 1 else n['w'] - pad)); anchor = {0: 'start', 1: 'middle', 2: 'end'}[al]
        ff = 'DejaVu Sans' if n.get('fontFamily', 'sans') != 'mono' else 'DejaVu Sans Mono'
        txt = n['text'].replace('&', '&amp;').replace('<', '&lt;')
        fs = n.get('fontSize', 28)
        return f'<text x="{x}" y="{n["y"]+n["h"]/2}" font-size="{fs*0.92}" fill="{c}" text-anchor="{anchor}" dominant-baseline="central" font-family="{ff}" font-weight="bold">{txt}</text>'
    def node(self, n):
        t = n['type']; o = ''
        if n.get('hidden'): return ''
        x, y, w, h = n['x'], n['y'], n['w'], n['h']
        if t in ('rect', 'frame', 'button'):
            rx = min(n.get('radius', 0), w / 2, h / 2)
            o += f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{rx}"{self.fillattr(n)}{self.strokeattr(n)}/>'
        elif t == 'ellipse':
            o += f'<ellipse cx="{x+w/2}" cy="{y+h/2}" rx="{w/2}" ry="{h/2}"{self.fillattr(n)}{self.strokeattr(n)}/>'
        elif t == 'vector':
            sx, sy = w / n['viewW'], h / n['viewH']; sw = n.get('strokeWidth', 0)
            st = ''
            if sw > 0:
                c, a = rgba(n['strokeColor']); st = f' stroke="{c}" stroke-opacity="{a:.2f}" stroke-width="{sw/sx}" stroke-linejoin="round" stroke-linecap="round"'
            o += f'<g transform="translate({x},{y}) scale({sx},{sy})"><path d="{n["pathData"]}"{self.fillattr(n)}{st}/></g>'
        if t in ('text', 'button'): o += self.text(n)
        for c in n.get('children', []): o += self.node(c)
        op = n.get('opacity', 1)
        return f'<g opacity="{op}">{o}</g>' if op != 1 else o

def sheet(items, fname, cols, cw, ch, scale_to):
    parts = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{cols*cw}" height="{((len(items)+cols-1)//cols)*ch}"><rect width="100%" height="100%" fill="#080D18"/>']
    for idx, it in enumerate(items):
        r = R(); body = ''.join(r.node(nn) for nn in it['nodes'])
        x0, y0 = (idx % cols) * cw, (idx // cols) * ch
        s = min((cw - 20) / it['w'], (ch - 44) / it['h'])
        parts.append(f'<defs>{"".join(r.defs)}</defs><g transform="translate({x0+10},{y0+8}) scale({s})"><rect width="{it["w"]}" height="{it["h"]}" fill="#0B1226"/>{body}</g>')
        parts.append(f'<text x="{x0+cw/2}" y="{y0+ch-12}" font-size="14" fill="#9AAFC8" text-anchor="middle" font-family="DejaVu Sans">{it["name"]}</text>')
    parts.append('</svg>')
    open(fname + '.svg', 'w').write(''.join(parts))
    try:
        import cairosvg; cairosvg.svg2png(url=fname + '.svg', write_to=fname + '.png')
    except ImportError: pass
    os.remove(fname + '.svg')

if '--preview' in sys.argv:
    out = os.path.join(ROOT, 'docs')
    sheet([dict(t) for t in TEMPLATES], os.path.join(out, 'rigma-templates-preview'), 4, 480, 330, 1)
    sheet([{'name': c['name'], 'w': c['w'], 'h': c['h'], 'nodes': [c['root']]} for c in COMPONENTS], os.path.join(out, 'rigma-components-preview'), 5, 380, 230, 1)
    print('previews done')
