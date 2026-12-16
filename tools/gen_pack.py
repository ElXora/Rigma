import json, math, re, sys

def n(v):
    s = f"{v:.2f}".rstrip('0').rstrip('.')
    return s if s not in ('', '-0') else '0'

def col(s, alpha=None):
    """'#RRGGBB' or '#RRGGBB@0.4' -> int ARGB"""
    a = 1.0
    if '@' in s:
        s, aa = s.split('@'); a = float(aa)
    if alpha is not None: a = alpha
    r, g, b = int(s[1:3], 16), int(s[3:5], 16), int(s[5:7], 16)
    return (round(a * 255) << 24) | (r << 16) | (g << 8) | b

def rr(x, y, w, h, r):
    r = min(r, w / 2, h / 2)
    return (f"M{n(x+r)} {n(y)}H{n(x+w-r)}A{n(r)} {n(r)} 0 0 1 {n(x+w)} {n(y+r)}V{n(y+h-r)}"
            f"A{n(r)} {n(r)} 0 0 1 {n(x+w-r)} {n(y+h)}H{n(x+r)}A{n(r)} {n(r)} 0 0 1 {n(x)} {n(y+h-r)}"
            f"V{n(y+r)}A{n(r)} {n(r)} 0 0 1 {n(x+r)} {n(y)}Z")

def circ(cx, cy, r):
    return f"M{n(cx-r)} {n(cy)}A{n(r)} {n(r)} 0 1 0 {n(cx+r)} {n(cy)}A{n(r)} {n(r)} 0 1 0 {n(cx-r)} {n(cy)}Z"

def ell(cx, cy, rx, ry):
    return f"M{n(cx-rx)} {n(cy)}A{n(rx)} {n(ry)} 0 1 0 {n(cx+rx)} {n(cy)}A{n(rx)} {n(ry)} 0 1 0 {n(cx-rx)} {n(cy)}Z"

def poly(pts):
    return "M" + "L".join(f"{n(x)} {n(y)}" for x, y in pts) + "Z"

def star(cx, cy, R, r, k, rot=-90):
    pts = []
    for i in range(k * 2):
        a = math.radians(rot + i * 180 / k)
        rad = R if i % 2 == 0 else r
        pts.append((cx + rad * math.cos(a), cy + rad * math.sin(a)))
    return poly(pts)

def reg(cx, cy, R, k, rot=-90):
    return poly([(cx + R * math.cos(math.radians(rot + i * 360 / k)), cy + R * math.sin(math.radians(rot + i * 360 / k))) for i in range(k)])

def gear(cx, cy, R, r, k):
    pts = []
    w = 2 * math.pi / k
    for i in range(k):
        b = i * w - math.pi / 2
        for rad, f in ((r, .05), (R, .2), (R, .45), (r, .6)):
            a = b + f * w
            pts.append((cx + rad * math.cos(a), cy + rad * math.sin(a)))
    return poly(pts)

def P(d, fill=None, fill2=None, angle=90, stroke=None, sw=0, op=1.0):
    s = {"d": d}
    if fill: s["fill"] = col(fill)
    if fill2: s["fill2"] = col(fill2); s["angle"] = angle
    if stroke: s["stroke"] = col(stroke); s["sw"] = sw
    if op != 1.0: s["op"] = op
    return s

def T(text, x, y, w, h, size, color='#FFFFFF', font='pixel', align=1):
    return {"t": "text", "text": text, "x": x, "y": y, "w": w, "h": h, "size": size,
            "color": col(color), "font": font, "align": align}

ASSETS = []
def asset(id, name, cat, tags, shapes, w=100, h=100):
    ASSETS.append({"id": id, "name": name, "category": cat, "tags": tags.split(), "w": w, "h": h, "shapes": shapes})

GOLD1, GOLD2, GOLDD = '#FFE27A', '#F2A600', '#B86E00'
HI = '#FFFFFF@0.4'

# ------------------------------------------------------------------ Currencies
asset('gold-coin', 'Gold Coin', 'Currencies', 'coin money gold cash currency', [
    P(circ(50, 50, 44), '#FFD84D', '#F2A100', 90, '#B86E00', 3),
    P(circ(50, 50, 33), '#F2A100', '#FFE27A', 90, '#D98A00', 2.5),
    P(star(50, 50, 19, 8, 5), '#FFF1A8', '#FFD84D', 90, '#C77D00', 1.5),
    P(ell(36, 24, 18, 6), '#FFFFFF@0.45')])
asset('small-coin', 'Small Coin', 'Currencies', 'coin money gold', [
    P(circ(50, 50, 34), '#FFD84D', '#F2A100', 90, '#B86E00', 3),
    P(circ(50, 50, 23), None, None, 90, '#D98A00', 3),
    P(ell(40, 34, 12, 5), '#FFFFFF@0.45')])
def coin_stack():
    sh = []
    for y in (66, 50, 34):
        sh += [P(rr(16, y, 68, 22, 11), GOLD1, GOLD2, 90, GOLDD, 3), P(rr(24, y + 4, 52, 5, 2.5), '#FFFFFF@0.4')]
    return sh
asset('coin-stack', 'Coin Stack', 'Currencies', 'coins stack money pile gold', coin_stack())

def gem_shapes(c1, c2, dark, s=1.0, ox=0.0, oy=0.0):
    def t(p): return (ox + p[0] * s, oy + p[1] * s)
    def pl(pts): return poly([t(p) for p in pts])
    return [
        P(pl([(50, 92), (8, 38), (26, 10), (74, 10), (92, 38)]), c1, c2, 90, dark, 3 * s),
        P(pl([(26, 10), (40, 38), (60, 38), (74, 10)]), '#FFFFFF@0.3'),
        P(pl([(8, 38), (40, 38), (50, 92)]), '#FFFFFF@0.12'),
        P(pl([(92, 38), (60, 38), (50, 92)]), '#000000@0.2'),
        P(f"M{n(ox+8*s)} {n(oy+38*s)}H{n(ox+92*s)}", None, None, 90, '#FFFFFF@0.55', 1.5 * s)]
asset('gem', 'Purple Gem', 'Currencies', 'gem gems crystal premium purple', gem_shapes('#C77DFF', '#6A1FD0', '#3E0F8A'))
asset('diamond', 'Diamond', 'Currencies', 'diamond gem blue premium', gem_shapes('#B8F0FF', '#2C9BFF', '#14509E'))
asset('ruby', 'Ruby', 'Currencies', 'ruby gem red', gem_shapes('#FF9AAA', '#D0102E', '#7A0A1E'))
asset('emerald', 'Emerald', 'Currencies', 'emerald gem green', gem_shapes('#8CFFB8', '#0BAF55', '#066A31'))
asset('crystal', 'Crystal', 'Currencies', 'crystal shard pink magic', [
    P(poly([(50, 6), (78, 28), (72, 78), (50, 94), (28, 78), (22, 28)]), '#FFB0F5', '#B01FD6', 90, '#6A0F86', 3),
    P(poly([(50, 6), (22, 28), (28, 78), (50, 94)]), '#FFFFFF@0.18'),
    P(poly([(50, 6), (62, 30), (58, 80), (50, 94)]), '#FFFFFF@0.22'),
    P(poly([(78, 28), (72, 78), (50, 94), (58, 80), (62, 30)]), '#000000@0.18')])
asset('cash-bundle', 'Cash Bundle', 'Currencies', 'cash money bundle dollars green', [
    P(rr(8, 34, 84, 46, 6), '#7BE36B', '#2E9E3E', 90, '#1D6B2A', 3),
    P(rr(16, 42, 68, 30, 4), None, None, 90, '#C6F5BE', 2),
    P(circ(50, 57, 10), '#B8F0B0', '#7BE36B', 90, '#1D6B2A', 2),
    P(circ(24, 57, 3.5), '#C6F5BE'), P(circ(76, 57, 3.5), '#C6F5BE'),
    P(rr(40, 30, 20, 54, 3), '#F5DFA3', '#D8B25A', 90, '#A8802C', 2)])
asset('money-bag', 'Money Bag', 'Currencies', 'money bag sack loot', [
    P('M36 24C24 40 10 54 12 72C14 92 86 92 88 72C90 54 76 40 64 24Z', '#D99A5B', '#8A5222', 90, '#5A3210', 3),
    P(rr(34, 14, 32, 14, 6), '#E0A862', '#B87A3A', 90, '#5A3210', 2.5),
    P(rr(32, 24, 36, 7, 3.5), GOLD1, GOLD2, 90, GOLDD, 2),
    P(circ(50, 62, 13), '#FFD84D', '#F2A100', 90, '#B86E00', 2.5),
    P(star(50, 62, 7, 3, 5), '#FFF1A8'),
    P(ell(30, 58, 6, 14), '#FFFFFF@0.22')])
asset('token', 'Token', 'Currencies', 'token chip purple currency', [
    P(circ(50, 50, 44), '#B58CFF', '#6A2FE0', 90, '#3A1A8C', 3),
    P(reg(50, 50, 26, 6), '#E8D8FF', '#B58CFF', 90, '#3A1A8C', 2),
    P(circ(50, 50, 8), '#6A2FE0'),
    P(ell(36, 24, 16, 5), '#FFFFFF@0.4')])

# ------------------------------------------------------------------ Shop
asset('shop-cart', 'Shopping Cart', 'Shop', 'cart shop store buy basket', [
    P('M6 16H20L32 64H80L90 30H26', None, None, 90, '#FFFFFF', 7),
    P(poly([(26, 30), (90, 30), (80, 64), (32, 64)]), '#FFFFFF'),
    P(circ(40, 80, 7), '#FFFFFF'), P(circ(74, 80, 7), '#FFFFFF')])
asset('shop-bag', 'Shopping Bag', 'Shop', 'bag shop store buy', [
    P('M36 40V28C36 10 64 10 64 28V40', None, None, 90, '#FFFFFF', 5),
    P(rr(14, 32, 72, 58, 8), '#FF8AD8', '#C41E9A', 90, '#7A0F5E', 3),
    P(rr(20, 38, 9, 46, 4.5), '#FFFFFF@0.22')])
asset('basket', 'Basket', 'Shop', 'basket shop wicker store', [
    P('M28 40C28 8 72 8 72 40', None, None, 90, '#7A4A18', 6),
    P(poly([(10, 40), (90, 40), (80, 88), (20, 88)]), '#E7A867', '#B8742E', 90, '#7A4A18', 3),
    P('M26 52H74M30 64H70M33 76H67', None, None, 90, '#7A4A18', 2.5, 0.6)])
def store_shapes():
    sh = [P(rr(14, 44, 72, 44, 3), '#FFE9C4', '#E2B77A', 90, '#8A5A24', 3),
          P(poly([(8, 16), (92, 16), (98, 44), (2, 44)]), '#FF5C6C', '#D4142E', 90, '#8A0A1E', 3)]
    for k in (1, 3, 5, 7):
        t0, t1 = 8 + 84 * k / 8, 8 + 84 * (k + 1) / 8
        b0, b1 = 2 + 96 * k / 8, 2 + 96 * (k + 1) / 8
        sh.append(P(poly([(t0, 16), (t1, 16), (b1, 44), (b0, 44)]), '#FFFFFF'))
    sh += [P(rr(40, 58, 20, 30, 3), '#5A8CFF', '#1747C9', 90, '#0B2A80', 2),
           P(rr(20, 56, 14, 14, 2), '#BFE0FF', None, 90, '#0B2A80', 2), P(rr(66, 56, 14, 14, 2), '#BFE0FF', None, 90, '#0B2A80', 2)]
    return sh
asset('store', 'Store', 'Shop', 'store shop market building', store_shapes())
asset('sale-badge', 'Sale Badge', 'Shop', 'sale badge discount offer', [
    P(star(50, 50, 47, 39, 14), '#FF6B6B', '#D4142E', 90, '#8A0A1E', 3),
    T('SALE', 8, 34, 84, 32, 26)])
def pill(id, name, cat, tags, c1, c2, dark, label, size=30):
    asset(id, name, cat, tags, [
        P(rr(4, 8, 192, 64, 32), c1, c2, 90, dark, 3),
        P(rr(16, 12, 168, 24, 12), '#FFFFFF@0.22'),
        T(label, 4, 8, 192, 64, size)], 200, 80)
pill('buy-button', 'Buy Button', 'Shop', 'buy purchase button shop green', '#8CFFA8', '#18B84E', '#0B7A32', 'BUY')

# ------------------------------------------------------------------ Rewards
asset('treasure-chest', 'Treasure Chest', 'Rewards', 'chest treasure loot reward box', [
    P(rr(10, 48, 80, 40, 6), '#B8742E', '#6E3A14', 90, '#4A2508', 3),
    P('M10 50C10 16 90 16 90 50Z', '#C98A4B', '#8A4B1E', 90, '#4A2508', 3),
    P('M10 50C10 16 90 16 90 50', None, None, 90, GOLD2, 4),
    P(rr(10, 48, 80, 9, 2), GOLD1, GOLD2, 90, GOLDD, 2),
    P(rr(41, 50, 18, 20, 4), GOLD1, GOLD2, 90, GOLDD, 2.5),
    P(circ(50, 58, 3), '#7A4300'), P(rr(48.5, 58, 3, 8, 1.5), '#7A4300')])
asset('gift-box', 'Gift Box', 'Rewards', 'gift box present reward', [
    P(rr(14, 46, 72, 42, 5), '#FF6B7A', '#D4203A', 90, '#8A0F22', 3),
    P(rr(10, 34, 80, 16, 4), '#FF8A96', '#E03048', 90, '#8A0F22', 3),
    P(rr(44, 34, 12, 54, 2), GOLD1, GOLD2, 90, GOLDD, 2),
    P(ell(36, 26, 13, 9), GOLD1, GOLD2, 90, GOLDD, 2), P(ell(64, 26, 13, 9), GOLD1, GOLD2, 90, GOLDD, 2),
    P(circ(50, 30, 6), GOLD1, GOLD2, 90, GOLDD, 2)])
asset('trophy', 'Trophy', 'Rewards', 'trophy cup win champion reward', [
    P('M30 20H16C16 40 24 48 34 50', None, None, 90, '#D98A00', 5),
    P('M70 20H84C84 40 76 48 66 50', None, None, 90, '#D98A00', 5),
    P('M28 10H72V34C72 52 62 60 50 60C38 60 28 52 28 34Z', GOLD1, GOLD2, 90, GOLDD, 3),
    P(rr(44, 60, 12, 14, 2), GOLD2, GOLDD, 90, GOLDD, 2),
    P(rr(30, 74, 40, 12, 4), '#D98A00', '#8A5200', 90, '#6A3C00', 2.5),
    P(rr(34, 16, 6, 26, 3), '#FFFFFF@0.35'),
    P(star(50, 34, 10, 4, 5), '#FFF1A8')])
asset('medal', 'Medal', 'Rewards', 'medal award rank reward', [
    P(poly([(28, 4), (50, 38), (38, 44), (16, 6)]), '#5AA8FF', '#1747C9', 90, '#0B2A80', 2),
    P(poly([(72, 4), (50, 38), (62, 44), (84, 6)]), '#FF6B7A', '#D4142E', 90, '#8A0A1E', 2),
    P(circ(50, 64, 28), GOLD1, GOLD2, 90, GOLDD, 3),
    P(circ(50, 64, 20), GOLD2, GOLD1, 90, '#D98A00', 2),
    P(star(50, 64, 13, 5, 5), '#FFF1A8', None, 90, '#C77D00', 1.5)])
asset('crown', 'Crown', 'Rewards', 'crown king royal vip reward', [
    P('M10 76L6 30L30 50L50 16L70 50L94 30L90 76Z', GOLD1, GOLD2, 90, GOLDD, 3),
    P(rr(10, 72, 80, 14, 4), GOLD2, '#C77D00', 90, GOLDD, 3),
    P(circ(6, 28, 5), GOLD1, GOLD2, 90, GOLDD, 2), P(circ(50, 14, 5), GOLD1, GOLD2, 90, GOLDD, 2), P(circ(94, 28, 5), GOLD1, GOLD2, 90, GOLDD, 2),
    P(circ(50, 58, 6), '#FF6B7A', '#D4142E', 90, '#8A0A1E', 1.5),
    P(circ(28, 62, 4), '#7AC0FF', '#1747C9', 90, '#0B2A80', 1.5), P(circ(72, 62, 4), '#7AC0FF', '#1747C9', 90, '#0B2A80', 1.5),
    P(rr(16, 76, 50, 4, 2), '#FFFFFF@0.4')])
asset('star', 'Star', 'Rewards', 'star favorite rating reward gold', [
    P(star(50, 54, 44, 19, 5), GOLD1, GOLD2, 90, GOLDD, 3),
    P(star(50, 54, 26, 11, 5), '#FFFFFF@0.28')])
asset('achievement', 'Achievement Badge', 'Rewards', 'achievement badge hexagon purple reward', [
    P(reg(50, 50, 44, 6), '#B58CFF', '#6A2FE0', 90, '#3A1A8C', 3),
    P(reg(50, 50, 31, 6), None, None, 90, '#E8D8FF', 2.5),
    P(star(50, 50, 18, 7, 5), GOLD1, GOLD2, 90, GOLDD, 1.5)])
asset('vip-badge', 'VIP Badge', 'Rewards', 'vip badge premium gold text', [
    P(rr(6, 14, 188, 52, 14), GOLD1, GOLD2, 90, GOLDD, 3),
    P(rr(14, 18, 172, 18, 9), '#FFFFFF@0.3'),
    T('VIP', 6, 14, 188, 52, 34, '#7A4300')], 200, 80)

# ------------------------------------------------------------------ Game Items
asset('sword', 'Sword', 'Game Items', 'sword weapon blade melee', [
    P('M50 4L60 18V64H40V18Z', '#F4F8FF', '#9FB3CC', 0, '#4C607A', 2.5),
    P('M50 14V60', None, None, 90, '#6F86A3', 2.5),
    P(rr(24, 64, 52, 10, 5), GOLD1, GOLD2, 90, GOLDD, 2.5),
    P(rr(44, 74, 12, 16, 3), '#B8742E', '#6E3A14', 90, '#4A2508', 2),
    P(circ(50, 94, 5), GOLD1, GOLD2, 90, GOLDD, 2)])
asset('shield', 'Shield', 'Game Items', 'shield defense armor blue', [
    P('M50 6L88 18V50C88 72 70 86 50 94C30 86 12 72 12 50V18Z', '#5AA8FF', '#1747C9', 90, '#0B2A80', 3),
    P('M50 16L78 25V50C78 66 64 77 50 84C36 77 22 66 22 50V25Z', None, None, 90, '#BFE0FF', 2.5),
    P(star(50, 48, 14, 6, 5), GOLD1, GOLD2, 90, GOLDD, 1.5)])
asset('pistol', 'Pistol', 'Game Items', 'gun pistol weapon blaster', [
    P(poly([(24, 50), (44, 50), (38, 84), (18, 84)]), '#6A56E8', '#3A2AA8', 90, '#241A7A', 3),
    P(rr(12, 28, 66, 22, 5), '#8F7BFF', '#4A36C9', 90, '#241A7A', 3),
    P(rr(70, 32, 22, 14, 3), '#8E8AB4', '#55527A', 90, '#241A7A', 2.5),
    P('M46 50V60C46 66 56 66 56 60V50', None, None, 90, '#241A7A', 3),
    P(rr(16, 32, 50, 5, 2.5), '#FFFFFF@0.3'), P(rr(74, 24, 8, 6, 1), '#55527A', None, 90, '#241A7A', 2)])
asset('potion', 'Potion', 'Game Items', 'potion health magic bottle', [
    P(rr(42, 16, 16, 20, 2), '#DDEBFF@0.7', None, 90, '#6F86A3', 2.5),
    P('M42 32C18 48 12 64 20 78C28 94 72 94 80 78C88 64 82 48 58 32Z', '#FF9CF2', '#C41E9A', 90, '#7A0F5E', 3),
    P(rr(40, 6, 20, 12, 3), '#D99A5B', '#8A5222', 90, '#5A3210', 2),
    P(ell(34, 66, 5, 12), '#FFFFFF@0.4'), P(circ(64, 74, 4), '#FFFFFF@0.4')])
asset('key', 'Key', 'Game Items', 'key unlock item gold', [
    P(circ(28, 50, 18), None, None, 90, GOLD2, 9),
    P(rr(40, 45, 50, 10, 4), GOLD1, GOLD2, 90, GOLDD, 2.5),
    P(rr(72, 55, 8, 14, 2), GOLD2, GOLDD, 90, GOLDD, 2), P(rr(84, 55, 8, 10, 2), GOLD2, GOLDD, 90, GOLDD, 2)])
asset('crate', 'Crate', 'Game Items', 'crate box wood loot', [
    P(rr(10, 10, 80, 80, 5), '#D99A5B', '#8F5A24', 90, '#5A3210', 3),
    P(rr(20, 20, 60, 60, 3), None, None, 90, '#5A3210', 2.5),
    P('M22 22L78 78M78 22L22 78', None, None, 90, '#5A3210', 3),
    P(rr(14, 14, 72, 6, 3), '#FFFFFF@0.2')])
asset('bomb', 'Bomb', 'Game Items', 'bomb explosive weapon', [
    P('M58 26C64 14 74 14 80 8', None, None, 90, '#D99A5B', 4),
    P(circ(46, 60, 32), '#5A6478', '#10151F', 90, '#05070C', 3),
    P(rr(36, 22, 20, 12, 3), '#B4C0D4', '#6F7F99', 90, '#3A465C', 2),
    P(star(82, 8, 8, 3, 4), '#FFD84D'), P(ell(34, 48, 9, 5), '#FFFFFF@0.35')])
asset('bow', 'Bow', 'Game Items', 'bow arrow weapon ranged', [
    P('M30 8C74 22 74 78 30 92', None, None, 90, '#B8742E', 7),
    P('M30 8V92', None, None, 90, '#F4F8FF', 2),
    P('M14 50H84', None, None, 90, '#9FB3CC', 3),
    P(poly([(90, 50), (78, 43), (78, 57)]), '#9FB3CC', None, 90, '#4C607A', 1.5),
    P(poly([(14, 50), (8, 43), (20, 43)]), '#FF6B7A'), P(poly([(14, 50), (8, 57), (20, 57)]), '#FF6B7A')])
asset('hammer', 'Hammer', 'Game Items', 'hammer tool build', [
    P(rr(44, 36, 12, 56, 4), '#D99A5B', '#8A4B1E', 90, '#4A2508', 2.5),
    P(rr(14, 12, 72, 30, 7), '#C8D3E6', '#6F7F99', 90, '#3A465C', 3),
    P(rr(40, 12, 20, 30, 2), GOLD2, GOLDD, 90, '#6A3C00', 2),
    P(rr(20, 16, 14, 5, 2.5), '#FFFFFF@0.4')])
asset('pet-cat', 'Pet Cat', 'Game Items', 'pet cat animal cute', [
    P(poly([(16, 40), (20, 6), (44, 26)]), '#FFA94D', '#F08A24', 90, '#8A4B0E', 3),
    P(poly([(84, 40), (80, 6), (56, 26)]), '#FFA94D', '#F08A24', 90, '#8A4B0E', 3),
    P(poly([(24, 32), (26, 16), (38, 26)]), '#FF9CB0'), P(poly([(76, 32), (74, 16), (62, 26)]), '#FF9CB0'),
    P(circ(50, 58, 34), '#FFC27A', '#F08A24', 90, '#8A4B0E', 3),
    P(circ(38, 54, 5), '#2A1A0A'), P(circ(62, 54, 5), '#2A1A0A'),
    P(circ(39.5, 52.5, 1.6), '#FFFFFF'), P(circ(63.5, 52.5, 1.6), '#FFFFFF'),
    P(poly([(45, 63), (55, 63), (50, 69)]), '#FF6B8A'),
    P('M50 69V73C46 78 42 76 41 73M50 73C54 78 58 76 59 73', None, None, 90, '#8A4B0E', 2)])
asset('collectible-card', 'Collectible Card', 'Game Items', 'card collectible rare trading', [
    P(rr(22, 8, 56, 84, 8), '#B58CFF', '#6A2FE0', 90, '#3A1A8C', 3),
    P(rr(28, 14, 44, 72, 5), None, None, 90, '#E8D8FF', 2),
    P(star(50, 50, 18, 8, 5), GOLD1, GOLD2, 90, GOLDD, 1.5),
    P(circ(35, 24, 3), '#E8D8FF'), P(circ(65, 76, 3), '#E8D8FF')])
asset('magnet', 'Magnet', 'Game Items', 'magnet pickup powerup', [
    P('M24 22V54C24 82 76 82 76 54V22', None, None, 90, '#E8334A', 18),
    P('M24 26V54C24 72 38 78 50 78', None, None, 90, '#FFFFFF@0.35', 4),
    P(rr(15, 10, 18, 16, 2), '#F4F8FF', '#9FB3CC', 90, '#4C607A', 2),
    P(rr(67, 10, 18, 16, 2), '#F4F8FF', '#9FB3CC', 90, '#4C607A', 2)])
asset('gold-ingot', 'Gold Ingot', 'Game Items', 'ingot gold bar material', [
    P('M24 34H76L92 72H8Z', GOLD1, GOLD2, 90, GOLDD, 3),
    P(poly([(24, 34), (76, 34), (70, 48), (30, 48)]), '#FFF1A8', None, 90, None, 0),
    P(rr(30, 58, 20, 5, 2.5), '#FFFFFF@0.35')])
asset('fire', 'Fire', 'Game Items', 'fire flame hot burn', [
    P('M50 6C54 24 74 34 74 58C74 78 62 92 50 92C36 92 26 80 26 62C26 50 34 44 38 34C42 42 46 42 46 34C46 24 44 14 50 6Z', '#FF9A2A', '#E8321A', 90, '#8A1A0A', 3),
    P('M50 40C54 52 64 58 64 70C64 82 58 88 50 88C42 88 36 82 36 72C36 62 46 56 50 40Z', '#FFF08A', '#FFB020', 90)])
asset('skull', 'Skull', 'Game Items', 'skull danger death pvp', [
    P(rr(32, 62, 36, 26, 6), '#F4F8FF', '#B8C4D6', 90, '#4C607A', 3),
    P(circ(50, 44, 34), '#F4F8FF', '#B8C4D6', 90, '#4C607A', 3),
    P(circ(38, 46, 9), '#1A2340'), P(circ(62, 46, 9), '#1A2340'),
    P(poly([(50, 54), (45, 64), (55, 64)]), '#1A2340'),
    P('M42 72V86M50 72V86M58 72V86', None, None, 90, '#4C607A', 2)])

# ------------------------------------------------------------------ HUD
asset('heart', 'Heart', 'HUD', 'heart health life hp', [
    P('M50 90C8 58 4 30 24 16C38 8 50 20 50 28C50 20 62 8 76 16C96 30 92 58 50 90Z', '#FF7B8C', '#D4142E', 90, '#8A0A1E', 3),
    P(ell(30, 32, 9, 6), '#FFFFFF@0.5')])
def bar(id, name, cat, tags, c1, c2, pct=0.6):
    fw = 188 * pct
    asset(id, name, cat, tags, [
        P(rr(2, 6, 196, 28, 14), '#141B2D', '#0A0F1C', 90, '#2B3A55', 2.5),
        P(rr(6, 10, fw, 20, 10), c1, c2, 90),
        P(rr(10, 12, max(fw - 8, 4), 6, 3), '#FFFFFF@0.3')], 200, 40)
bar('health-bar', 'Health Bar', 'HUD', 'health bar hp red', '#FF7B8C', '#D4142E')
bar('energy-bar', 'Energy Bar', 'HUD', 'energy stamina bar yellow', GOLD1, GOLD2)
bar('shield-bar', 'Shield Bar', 'HUD', 'shield armor bar blue', '#7AC0FF', '#1747C9')
bar('xp-bar', 'XP Bar', 'HUD', 'xp experience bar green', '#8CFFB8', '#0BAF55')
bar('progress-bar', 'Progress Bar', 'UI', 'progress loading bar purple', '#C77DFF', '#6A1FD0', 0.45)
asset('level-indicator', 'Level Indicator', 'HUD', 'level lv indicator', [
    P(rr(2, 6, 116, 48, 12), '#1A2340', '#0E1426', 90, '#2B3A55', 2.5), T('Lv. 1', 2, 6, 116, 48, 26)], 120, 60)
asset('coin-counter', 'Coin Counter', 'HUD', 'currency counter coins money', [
    P(rr(2, 4, 156, 42, 21), '#1A2340', '#0E1426', 90, '#2B3A55', 2.5),
    P(circ(25, 25, 15), '#FFD84D', '#F2A100', 90, '#B86E00', 2.5), P(circ(25, 25, 9), None, None, 90, '#D98A00', 2),
    T('999', 46, 4, 104, 42, 24, '#FFFFFF', 'pixel', 0)], 160, 50)
asset('gem-counter', 'Gem Counter', 'HUD', 'currency counter gems premium', [
    P(rr(2, 4, 156, 42, 21), '#1A2340', '#0E1426', 90, '#2B3A55', 2.5)] +
    gem_shapes('#C77DFF', '#6A1FD0', '#3E0F8A', 0.34, 10, 8.5) +
    [T('999', 46, 4, 104, 42, 24, '#FFFFFF', 'pixel', 0)], 160, 50)
asset('armor', 'Armor', 'HUD', 'armor chest defense', [
    P('M28 12L42 22H58L72 12L94 30L82 48L72 42V88H28V42L18 48L6 30Z', '#C5D2E6', '#6F7F99', 90, '#3A465C', 3),
    P('M42 22C46 32 54 32 58 22', None, None, 90, '#3A465C', 2.5),
    P(star(50, 58, 12, 5, 5), '#FFD84D', None, 90, GOLDD, 1.5)])
asset('lightning', 'Lightning', 'HUD', 'energy lightning bolt power speed', [
    P('M58 4L20 54H44L36 96L80 40H54Z', '#FFF08A', '#F2A600', 90, GOLDD, 3)])
asset('xp-star', 'XP Star', 'HUD', 'xp star experience level', [
    P(star(50, 52, 46, 21, 5), GOLD1, GOLD2, 90, GOLDD, 3), T('XP', 20, 38, 60, 28, 26, '#7A4300')])

# ------------------------------------------------------------------ Actions
asset('check', 'Checkmark', 'Actions', 'check confirm success ok done', [
    P(circ(50, 50, 44), '#7DFF9E', '#18B84E', 90, '#0B7A32', 3),
    P('M28 52L44 68L74 34', None, None, 90, '#FFFFFF', 10)])
asset('cross', 'Cross', 'Actions', 'cross cancel close error no', [
    P(circ(50, 50, 44), '#FF8A96', '#D4142E', 90, '#8A0A1E', 3),
    P('M33 33L67 67M67 33L33 67', None, None, 90, '#FFFFFF', 10)])
asset('lock', 'Lock', 'Actions', 'lock locked secure', [
    P('M32 46V32C32 10 68 10 68 32V46', None, None, 90, '#C5D2E6', 9),
    P(rr(20, 44, 60, 44, 8), GOLD1, GOLD2, 90, GOLDD, 3),
    P(circ(50, 62, 6), '#7A4300'), P(rr(48, 64, 4, 12, 2), '#7A4300')])
asset('unlock', 'Unlock', 'Actions', 'unlock unlocked open', [
    P('M30 44V30C30 8 70 8 70 28', None, None, 90, '#C5D2E6', 9),
    P(rr(20, 44, 60, 44, 8), '#8CFFB8', '#18B84E', 90, '#0B7A32', 3),
    P(circ(50, 62, 6), '#06502A'), P(rr(48, 64, 4, 12, 2), '#06502A')])
def arrow_btn(id, name, d, tags):
    asset(id, name, 'Actions', tags + ' arrow button navigation', [
        P(rr(8, 8, 84, 84, 22), '#5AA8FF', '#1747C9', 90, '#0B2A80', 3),
        P(rr(14, 12, 72, 30, 16), '#FFFFFF@0.2'),
        P(d, None, None, 90, '#FFFFFF', 9)])
arrow_btn('arrow-right', 'Arrow Right', 'M30 50H68M52 30L72 50L52 70', 'next right forward')
arrow_btn('arrow-left', 'Arrow Left', 'M70 50H32M48 30L28 50L48 70', 'back left previous')
arrow_btn('arrow-up', 'Arrow Up', 'M50 70V32M30 48L50 28L70 48', 'up')
arrow_btn('arrow-down', 'Arrow Down', 'M50 30V68M30 52L50 72L70 52', 'down')
pill('confirm-button', 'Confirm', 'Actions', 'confirm ok accept button green', '#8CFFA8', '#18B84E', '#0B7A32', 'OK')
pill('cancel-button', 'Cancel', 'Actions', 'cancel decline button red', '#FF8A96', '#D4142E', '#8A0A1E', 'CANCEL', 26)
pill('upgrade-button', 'Upgrade', 'Actions', 'upgrade level up button purple', '#C77DFF', '#6A1FD0', '#3E0F8A', 'UPGRADE', 26)
pill('claim-button', 'Claim', 'Actions', 'claim reward collect button gold', GOLD1, GOLD2, GOLDD, 'CLAIM')
pill('equip-button', 'Equip', 'Actions', 'equip use button blue', '#7AC0FF', '#1747C9', '#0B2A80', 'EQUIP')
pill('unequip-button', 'Unequip', 'Actions', 'unequip remove button gray', '#C5D2E6', '#6F7F99', '#3A465C', 'UNEQUIP', 24)

# ------------------------------------------------------------------ Social
W = '#FFFFFF'
asset('avatar', 'Player Avatar', 'Social', 'avatar player profile user', [
    P(circ(50, 50, 46), '#6FB6FF', '#2A5BD0', 90, '#143A8A', 3),
    P(circ(50, 38, 15), W), P('M20 86C20 62 80 62 80 86C70 97 30 97 20 86Z', W)])
asset('profile', 'Profile', 'Social', 'profile user person account', [
    P(circ(50, 32, 18), W), P('M16 90C16 60 84 60 84 90Z', W)])
asset('friends', 'Friends', 'Social', 'friends people two users', [
    P(circ(66, 34, 14), '#BFD4FF'), P('M42 80C42 58 90 58 90 80Z', '#BFD4FF'),
    P(circ(38, 38, 16), W), P('M8 90C8 64 68 64 68 90Z', W)])
asset('add-friend', 'Add Friend', 'Social', 'add friend invite plus user', [
    P(circ(38, 32, 17), W), P('M6 88C6 62 70 62 70 88Z', W),
    P('M82 30V58M68 44H96', None, None, 90, '#7DFF9E', 8)])
asset('group', 'Group', 'Social', 'group party team people', [
    P(circ(20, 40, 11), '#BFD4FF'), P('M2 82C2 62 38 62 38 82Z', '#BFD4FF'),
    P(circ(80, 40, 11), '#BFD4FF'), P('M62 82C62 62 98 62 98 82Z', '#BFD4FF'),
    P(circ(50, 32, 16), W), P('M20 90C20 62 80 62 80 90Z', W)])
asset('chat', 'Chat', 'Social', 'chat message bubble talk', [
    P(rr(8, 12, 84, 58, 16), W), P(poly([(24, 66), (24, 92), (48, 68)]), W),
    P(circ(32, 41, 6), '#2A5BD0'), P(circ(50, 41, 6), '#2A5BD0'), P(circ(68, 41, 6), '#2A5BD0')])
asset('mail', 'Message', 'Social', 'mail message envelope inbox', [
    P(rr(8, 22, 84, 58, 8), W), P('M10 28L50 58L90 28', None, None, 90, '#2A5BD0', 5)])
asset('bell', 'Notification', 'Social', 'notification bell alert', [
    P('M50 8C34 8 26 20 26 36V52L14 70H86L74 52V36C74 20 66 8 50 8Z', W), P(circ(50, 82, 9), W),
    P(circ(76, 22, 12), '#FF4D5E', None, 90, W, 3)])
asset('mention', 'Mention', 'Social', 'mention at email tag', [T('@', 0, 0, 100, 100, 78, '#FFFFFF', 'sans')])
asset('share', 'Share', 'Social', 'share connect invite', [
    P('M28 50L72 26M28 50L72 74', None, None, 90, W, 6),
    P(circ(26, 50, 14), W), P(circ(74, 24, 14), W), P(circ(74, 76, 14), W)])

# ------------------------------------------------------------------ UI
asset('spinner', 'Loading Spinner', 'UI', 'loading spinner wait progress', [
    P(circ(50, 50, 38), None, None, 90, '#2B3A55', 10), P('M50 12A38 38 0 0 1 88 50', None, None, 90, '#7A5CFF', 10)])
asset('settings', 'Settings Gear', 'UI', 'settings gear options cog', [
    P(gear(50, 50, 46, 36, 8), '#C5D2E6', '#6F7F99', 90, '#3A465C', 3),
    P(circ(50, 50, 15), '#1A2340', None, 90, '#3A465C', 2.5)])
asset('toggle', 'Toggle', 'UI', 'toggle switch on off', [
    P(rr(4, 8, 112, 44, 22), '#5AA8FF', '#1747C9', 90, '#0B2A80', 3),
    P(circ(92, 30, 17), W, '#C5D2E6', 90, '#6F7F99', 2)], 120, 60)
asset('slider', 'Slider', 'UI', 'slider volume range', [
    P(rr(4, 16, 192, 8, 4), '#2B3A55'), P(rr(4, 16, 110, 8, 4), '#5AA8FF', '#1747C9', 0),
    P(circ(114, 20, 14), W, '#C5D2E6', 90, '#2583FF', 4)], 200, 40)
asset('popup', 'Popup Panel', 'UI', 'popup dialog panel window modal', [
    P(rr(4, 4, 152, 112, 14), '#142238', '#0E1A2D', 90, '#2583FF', 3),
    P(rr(4, 4, 152, 32, 14), '#5AA8FF', '#2583FF', 90),
    P('M4 24H156V36H4Z', '#2583FF'),
    P(circ(140, 20, 9), '#FF5C6C', None, 90, '#8A0A1E', 2), P('M136 16L144 24M144 16L136 24', None, None, 90, W, 2.5),
    P(rr(18, 54, 124, 8, 4), '#2B3A55'), P(rr(18, 72, 90, 8, 4), '#2B3A55'), P(rr(18, 90, 60, 8, 4), '#2B3A55')], 160, 120)
asset('home', 'Home', 'UI', 'home house main menu', [
    P('M50 10L94 50H82V90H18V50H6Z', W), P(rr(42, 60, 16, 30, 2), '#1A2340')])
asset('leaderboard', 'Leaderboard', 'UI', 'leaderboard stats ranking bars', [
    P(rr(10, 52, 20, 38, 3), W), P(rr(40, 24, 20, 66, 3), GOLD1, GOLD2, 90), P(rr(70, 40, 20, 50, 3), W)])

pack = {"format": "rigma-pack", "version": 1, "id": "rigma-core", "name": "Rigma Core",
        "author": "Rigma", "description": "Built-in glossy game UI assets.", "assets": ASSETS}
json.dump(pack, open('assets/packs/rigma-core.json', 'w'), separators=(',', ':'))
print(len(ASSETS), 'assets')

# ------------------------------------------------------------- SVG preview
def rgba(c):
    return f"#{(c>>16)&255:02x}{(c>>8)&255:02x}{c&255:02x}", ((c >> 24) & 255) / 255
def svg_of(a, gid):
    defs, body = [], []
    for i, s in enumerate(a['shapes']):
        if s.get('t') == 'text':
            c, al = rgba(s['color'])
            ff = 'DejaVu Sans Mono' if s['font'] == 'pixel' else 'DejaVu Sans'
            anchor = {0: 'start', 1: 'middle', 2: 'end'}[s['align']]
            tx = s['x'] + (s['w'] / 2 if s['align'] == 1 else (0 if s['align'] == 0 else s['w']))
            body.append(f'<text x="{tx}" y="{s["y"]+s["h"]/2}" font-size="{s["size"]}" fill="{c}" text-anchor="{anchor}" dominant-baseline="central" font-family="{ff}" font-weight="bold">{s["text"]}</text>')
            continue
        fill = 'none'; extra = ''
        if 'fill' in s:
            c, al = rgba(s['fill'])
            if 'fill2' in s:
                c2, _ = rgba(s['fill2'])
                ang = math.radians(s.get('angle', 90))
                dx, dy = math.cos(ang), math.sin(ang)
                ln = (abs(dx) + abs(dy)) / 2
                gid_i = f"g{gid}_{i}"
                defs.append(f'<linearGradient id="{gid_i}" x1="{.5-dx*ln}" y1="{.5-dy*ln}" x2="{.5+dx*ln}" y2="{.5+dy*ln}"><stop offset="0" stop-color="{c}"/><stop offset="1" stop-color="{c2}"/></linearGradient>')
                fill = f"url(#{gid_i})"
            else:
                fill = c; extra += f' fill-opacity="{al:.2f}"'
        st = ''
        if 'stroke' in s and s.get('sw', 0) > 0:
            c, al = rgba(s['stroke'])
            st = f' stroke="{c}" stroke-opacity="{al:.2f}" stroke-width="{s["sw"]}" stroke-linecap="round" stroke-linejoin="round"'
        op = f' opacity="{s["op"]}"' if 'op' in s else ''
        body.append(f'<path d="{s["d"]}" fill="{fill}"{extra}{st}{op}/>')
    return ''.join(defs), ''.join(body)

cols, cell = 10, 150
rows = (len(ASSETS) + cols - 1) // cols
parts = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{cols*cell}" height="{rows*cell}"><rect width="100%" height="100%" fill="#080D18"/>']
for idx, a in enumerate(ASSETS):
    x, y = (idx % cols) * cell, (idx // cols) * cell
    d, b = svg_of(a, idx)
    s = min(110 / a['w'], 110 / a['h'])
    parts.append(f'<defs>{d}</defs><g transform="translate({x+(cell-a["w"]*s)/2},{y+8+(110-a["h"]*s)/2}) scale({s})">{b}</g>')
    parts.append(f'<text x="{x+cell/2}" y="{y+139}" font-size="11" fill="#9AAFC8" text-anchor="middle" font-family="DejaVu Sans">{a["name"]}</text>')
parts.append('</svg>')
open('docs/rigma-core-preview.svg', 'w').write(''.join(parts))
try:
    import cairosvg
except ImportError:
    cairosvg = None
if cairosvg: cairosvg.svg2png(url='docs/rigma-core-preview.svg', write_to='docs/rigma-core-preview.png')
print('preview ok', cols*cell, rows*cell)
