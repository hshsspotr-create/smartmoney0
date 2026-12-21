"""يولّد ورقة ملصقات DTF لشخصيات «أموالي الذكية» كملف HTML/SVG.

الاستخدام:
    python3 build.py          # يكتب sheet.html
    node render.js            # يصدّر PNG للطباعة (شفاف) وPNG للكتالوج
"""
from pathlib import Path

INK = "#3A2E2A"      # لون الحدود الكرتونية
SKIN = "#F5C9A0"
GOLD, GOLD_D = "#FFC93C", "#E9A400"
TEAL, TEAL_D = "#4CC3B0", "#2E9C8B"
PURP, PURP_D = "#9B6BC9", "#7A4DAA"
GREEN, GREEN_D = "#7CC35B", "#4E9A3A"
RED, ORANGE = "#F2665A", "#F58A1F"
CREAM = "#FFF7E8"
SW = 5  # سماكة الحد


# ---------- عناصر مشتركة ----------
def face(cx, cy, s=1.0, mood="happy"):
    ex = 22 * s
    eye = lambda x: (
        f'<ellipse cx="{x}" cy="{cy}" rx="{7*s}" ry="{9.5*s}" fill="{INK}"/>'
        f'<circle cx="{x-2.2*s}" cy="{cy-3.5*s}" r="{2.8*s}" fill="#fff"/>'
    )
    if mood == "wink":
        right = (f'<path d="M{cx+ex-8*s},{cy} Q{cx+ex},{cy-8*s} {cx+ex+8*s},{cy}" '
                 f'stroke="{INK}" stroke-width="{4*s}" fill="none" stroke-linecap="round"/>')
    else:
        right = eye(cx + ex)
    cheeks = (f'<ellipse cx="{cx-36*s}" cy="{cy+14*s}" rx="{8*s}" ry="{5*s}" fill="#FF8A8A" opacity=".65"/>'
              f'<ellipse cx="{cx+36*s}" cy="{cy+14*s}" rx="{8*s}" ry="{5*s}" fill="#FF8A8A" opacity=".65"/>')
    mouth = (f'<path d="M{cx-13*s},{cy+13*s} Q{cx},{cy+31*s} {cx+13*s},{cy+13*s} Z" '
             f'fill="#8A2F2F" stroke="{INK}" stroke-width="{3*s}" stroke-linejoin="round"/>'
             f'<path d="M{cx-6*s},{cy+22*s} Q{cx},{cy+18*s} {cx+6*s},{cy+22*s} Q{cx},{cy+27*s} {cx-6*s},{cy+22*s}Z" fill="#FF7A7A"/>')
    return eye(cx - ex) + right + cheeks + mouth


def heart(cx, cy, s=1.0, fill=RED):
    return (f'<path transform="translate({cx},{cy}) scale({s})" '
            f'd="M0,-6 C-6,-18 -26,-14 -24,2 C-22,14 -8,22 0,30 C8,22 22,14 24,2 C26,-14 6,-18 0,-6Z" '
            f'fill="{fill}" stroke="{INK}" stroke-width="{SW/s}" stroke-linejoin="round"/>')


def coin(cx, cy, r, star=True):
    out = (f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="{GOLD}" stroke="{INK}" stroke-width="{SW*0.8}"/>'
           f'<circle cx="{cx}" cy="{cy}" r="{r*0.7}" fill="none" stroke="{GOLD_D}" stroke-width="{r*0.12}"/>')
    if star:
        out += star_path(cx, cy, r * 0.42, GOLD_D, stroke=False)
    return out


def star_path(cx, cy, r, fill, stroke=True):
    import math
    pts = []
    for i in range(10):
        a = math.pi / 2 + i * math.pi / 5
        rr = r if i % 2 == 0 else r * 0.45
        pts.append(f"{cx + rr*math.cos(a):.1f},{cy - rr*math.sin(a):.1f}")
    st = f'stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"' if stroke else ""
    return f'<polygon points="{" ".join(pts)}" fill="{fill}" {st}/>'


def arm(x1, y1, x2, y2, color=INK, hand=SKIN):
    return (f'<path d="M{x1},{y1} L{x2},{y2}" stroke="{INK}" stroke-width="13" stroke-linecap="round"/>'
            f'<path d="M{x1},{y1} L{x2},{y2}" stroke="{color}" stroke-width="7" stroke-linecap="round"/>'
            f'<circle cx="{x2}" cy="{y2}" r="9" fill="{hand}" stroke="{INK}" stroke-width="4"/>')


def legs(cx, y, color=INK, gap=20, shoe="#5B4A42"):
    out = ""
    for dx in (-gap, gap):
        out += f'<rect x="{cx+dx-6}" y="{y}" width="12" height="20" rx="6" fill="{color}" stroke="{INK}" stroke-width="4"/>'
        out += f'<ellipse cx="{cx+dx+(-4 if dx<0 else 4)}" cy="{y+22}" rx="13" ry="8" fill="{shoe}" stroke="{INK}" stroke-width="4"/>'
    return out


def label(x, y, w, h, text, size=20, color=INK, fill=CREAM):
    return (f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{h/2.6}" fill="{fill}" stroke="{INK}" stroke-width="4"/>'
            f'<text x="{x+w/2}" y="{y+h/2+size*0.36}" font-size="{size}" fill="{color}" class="t">{text}</text>')


# ---------- الشخصيات ----------
def dinar():
    return (legs(120, 182, GOLD_D) +
            arm(52, 118, 22, 86, GOLD_D) + arm(188, 122, 214, 150, GOLD_D) +
            f'<circle cx="120" cy="112" r="78" fill="{GOLD}" stroke="{INK}" stroke-width="{SW}"/>'
            f'<circle cx="120" cy="112" r="62" fill="none" stroke="{GOLD_D}" stroke-width="6"/>'
            f'<path d="M72,78 A60,60 0 0 1 112,52" stroke="#fff" stroke-width="9" fill="none" stroke-linecap="round" opacity=".7"/>'
            + face(120, 108, 1.05) +
            star_path(205, 48, 16, "#fff") + star_path(36, 170, 10, GOLD))


def box_char(color, dark, text, extra="", mood="happy"):
    return (legs(120, 196, dark) +
            arm(48, 140, 24, 116, dark) + arm(192, 140, 216, 116, dark) +
            f'<rect x="48" y="84" width="144" height="120" rx="16" fill="{color}" stroke="{INK}" stroke-width="{SW}"/>'
            f'<rect x="40" y="66" width="160" height="28" rx="9" fill="{dark}" stroke="{INK}" stroke-width="{SW}"/>'
            f'<rect x="94" y="75" width="52" height="9" rx="4.5" fill="{INK}"/>'
            f'<rect x="58" y="96" width="10" height="60" rx="5" fill="#fff" opacity=".35"/>'
            + face(120, 122, 0.85, mood) + label(74, 162, 92, 32, text, 21) + extra)


def waffour():
    return box_char(GOLD, GOLD_D, "توفير", coin(120, 40, 20) +
                    f'<path d="M98,22 l-8,-8 M142,22 l8,-8 M120,12 v-8" stroke="{INK}" stroke-width="4" stroke-linecap="round"/>')


def hasoob():
    # يحمل قائمة مشتريات: «فكّر قبل الشراء»
    paper = (f'<g transform="rotate(-12 214 104)">'
             f'<rect x="196" y="72" width="40" height="52" rx="5" fill="#fff" stroke="{INK}" stroke-width="4"/>'
             f'<path d="M203,86 l4,4 l7,-8 M203,100 l4,4 l7,-8" stroke="{GREEN_D}" stroke-width="3.5" fill="none" stroke-linecap="round"/>'
             f'<path d="M218,88 h12 M218,102 h12 M204,114 h26" stroke="{INK}" stroke-width="3" stroke-linecap="round"/></g>')
    return box_char(TEAL, TEAL_D, "إنفاق", paper, mood="wink")


def hanoon():
    return box_char(PURP, PURP_D, "صدقة", heart(120, 32, 0.95) + heart(172, 42, 0.45, "#FF9FB5") + heart(70, 44, 0.4, "#FF9FB5"))


def nabta():
    leaf = lambda d, f: f'<path d="{d}" fill="{f}" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
    return (f'<path d="M120,140 C118,110 122,90 120,64" stroke="{INK}" stroke-width="13" fill="none" stroke-linecap="round"/>'
            f'<path d="M120,140 C118,110 122,90 120,64" stroke="{GREEN_D}" stroke-width="7" fill="none" stroke-linecap="round"/>'
            + leaf("M119,104 C90,110 58,96 50,66 C82,58 112,72 119,104Z", GREEN)
            + leaf("M121,92 C146,96 178,84 190,52 C156,44 128,60 121,92Z", GREEN)
            + f'<path d="M60,70 C80,76 100,88 116,102 M180,56 C160,64 140,76 124,90" stroke="{GREEN_D}" stroke-width="3" fill="none"/>'
            + coin(120, 48, 20)
            + f'<path d="M58,136 H182 L168,214 H72 Z" fill="#E8845C" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
            f'<rect x="50" y="126" width="140" height="24" rx="8" fill="#F29C74" stroke="{INK}" stroke-width="{SW}"/>'
            + face(120, 172, 0.82))


def nakhla():
    fr = ""
    import math
    for ang, ln, col in [(-172, 112, GREEN_D), (-140, 112, GREEN), (-108, 92, GREEN_D), (-72, 92, GREEN),
                         (-40, 112, GREEN_D), (-8, 112, GREEN)]:
        a = math.radians(ang)
        ex, ey = 120 + ln * math.cos(a), 92 + ln * math.sin(a) * 0.72 + (34 if abs(ang + 90) > 50 else 0)
        mx, my = 120 + ln * 0.5 * math.cos(a), 92 + ln * 0.5 * math.sin(a) - 18
        nx, ny = -math.sin(a) * 12, math.cos(a) * 12
        fr += (f'<path d="M120,94 Q{mx+nx:.1f},{my+ny:.1f} {ex:.1f},{ey:.1f} Q{mx-nx:.1f},{my-ny:.1f} 120,94Z" '
               f'fill="{col}" stroke="{INK}" stroke-width="4.5" stroke-linejoin="round"/>')
    dates = ""
    for bx in (66, 174):
        for dx, dy in [(0, 0), (-9, 9), (9, 9), (0, 17), (-9, 25), (9, 25), (0, 33)]:
            dates += f'<ellipse cx="{bx+dx}" cy="{112+dy}" rx="6" ry="7.5" fill="#9C4A1C" stroke="{INK}" stroke-width="2.5"/>'
    trunk = (f'<rect x="84" y="104" width="72" height="116" rx="30" fill="#C4884F" stroke="{INK}" stroke-width="{SW}"/>'
             f'<path d="M90,124 Q120,132 150,124 M88,196 Q120,204 152,196 M86,212 Q120,218 154,212" stroke="#9A6436" stroke-width="4" fill="none" stroke-linecap="round"/>')
    stems = "".join(f'<path d="M120,96 Q{bx},{96} {bx},{110}" stroke="#C98A3A" stroke-width="5" fill="none"/>' for bx in (66, 174))
    return trunk + face(120, 156, 0.78) + stems + dates + fr + f'<circle cx="120" cy="94" r="10" fill="{GREEN_D}" stroke="{INK}" stroke-width="4"/>'


def hakeem():
    brown, belly = "#A9805F", "#F4E2C8"
    return (f'<path d="M74,52 L84,86 L100,70Z M166,52 L156,86 L140,70Z" fill="{brown}" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
            f'<ellipse cx="120" cy="134" rx="72" ry="80" fill="{brown}" stroke="{INK}" stroke-width="{SW}"/>'
            f'<ellipse cx="120" cy="160" rx="44" ry="48" fill="{belly}"/>'
            f'<path d="M104,160 q8,8 16,0 q8,8 16,0 M104,178 q8,8 16,0 q8,8 16,0" stroke="#D9BF9A" stroke-width="3.5" fill="none"/>'
            + "".join(f'<circle cx="{x}" cy="112" r="25" fill="#fff" stroke="{INK}" stroke-width="{SW}"/>'
                      f'<circle cx="{x+2}" cy="114" r="11" fill="{INK}"/><circle cx="{x-2}" cy="109" r="4" fill="#fff"/>' for x in (94, 146))
            + f'<path d="M112,136 L128,136 L120,150Z" fill="{ORANGE}" stroke="{INK}" stroke-width="4" stroke-linejoin="round"/>'
            # قبعة التخرج
            f'<path d="M120,22 L176,44 L120,66 L64,44Z" fill="#2F3A56" stroke="{INK}" stroke-width="4.5" stroke-linejoin="round"/>'
            f'<path d="M92,56 V70 Q120,82 148,70 V56" fill="#2F3A56" stroke="{INK}" stroke-width="4.5"/>'
            f'<path d="M120,44 L172,50 L172,74" stroke="{GOLD}" stroke-width="4" fill="none"/><circle cx="172" cy="78" r="6" fill="{GOLD}" stroke="{INK}" stroke-width="3"/>'
            # كتاب
            f'<path d="M64,176 L120,186 L176,176 L176,212 L120,222 L64,212Z" fill="{TEAL}" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
            f'<path d="M70,180 L118,189 L118,214 L70,206Z M170,180 L122,189 L122,214 L170,206Z" fill="#fff"/>'
            f'<path d="M120,186 V222" stroke="{INK}" stroke-width="4"/>'
            f'<path d="M78,192 L108,197 M78,200 L108,205 M132,197 L162,192 M132,205 L162,200" stroke="#B9B2A8" stroke-width="3" stroke-linecap="round"/>'
            f'<ellipse cx="70" cy="176" rx="12" ry="9" fill="{brown}" stroke="{INK}" stroke-width="4"/>'
            f'<ellipse cx="170" cy="176" rx="12" ry="9" fill="{brown}" stroke="{INK}" stroke-width="4"/>')


def kid(shirt, hair_svg, held="", extra_front=""):
    return (legs(120, 196, "#4A5C8A", 16) +
            f'<rect x="82" y="142" width="76" height="62" rx="24" fill="{shirt}" stroke="{INK}" stroke-width="{SW}"/>'
            + held +
            f'<circle cx="64" cy="96" r="12" fill="{SKIN}" stroke="{INK}" stroke-width="4"/>'
            f'<circle cx="176" cy="96" r="12" fill="{SKIN}" stroke="{INK}" stroke-width="4"/>'
            f'<circle cx="120" cy="94" r="56" fill="{SKIN}" stroke="{INK}" stroke-width="{SW}"/>'
            + hair_svg + face(120, 104, 0.9) + extra_front)


def zain():
    hair = (f'<path d="M64,92 C60,50 90,32 122,34 C156,34 182,54 176,92 C168,72 150,62 132,64 C140,56 138,52 136,50 '
            f'C124,62 100,66 84,66 C74,72 68,80 64,92Z" fill="#4A3426" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
            f'<path d="M118,36 C116,24 126,16 134,20 C128,24 128,30 130,36" fill="#4A3426" stroke="{INK}" stroke-width="4" stroke-linejoin="round"/>')
    held = arm(88, 160, 50, 132, TEAL_D) + arm(152, 160, 196, 132, TEAL_D) + coin(200, 120, 18) + heart(44, 118, 0.55, "#FF7FA8")
    return kid(TEAL, hair, held)


def noor():
    hair = (f'<circle cx="54" cy="110" r="20" fill="#5A3A28" stroke="{INK}" stroke-width="{SW}"/>'
            f'<circle cx="186" cy="110" r="20" fill="#5A3A28" stroke="{INK}" stroke-width="{SW}"/>'
            f'<path d="M64,98 C58,52 92,34 120,34 C150,34 184,52 176,98 C170,80 160,70 146,66 C130,74 104,74 90,66 C78,72 68,84 64,98Z" '
            f'fill="#5A3A28" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
            f'<path d="M150,40 l20,-14 l2,22 Z M150,40 l-4,-22 l20,8 Z" fill="#FF7FA8" stroke="{INK}" stroke-width="4" stroke-linejoin="round"/>'
            f'<circle cx="152" cy="38" r="6" fill="#FF5C8F" stroke="{INK}" stroke-width="3.5"/>')
    held = arm(88, 160, 104, 178, PURP_D) + arm(152, 160, 136, 178, PURP_D) + coin(120, 172, 17) + heart(204, 150, 0.5, "#FF7FA8")
    return kid(PURP, hair, held)


def jar():
    coins = "".join(coin(x, y, 13, star=False) for x, y in
                    [(84, 196), (110, 198), (136, 198), (160, 194), (96, 176), (124, 178), (150, 174),
                     (84, 156), (110, 158), (138, 156), (160, 152), (100, 138), (128, 136)])
    return (f'<path d="M62,74 H178 V204 Q178,222 160,222 H80 Q62,222 62,204Z" fill="#E6F6FB" stroke="{INK}" stroke-width="{SW}"/>'
            f'<clipPath id="jarclip"><path d="M64,76 H176 V204 Q176,220 160,220 H80 Q64,220 64,204Z"/></clipPath>'
            f'<g clip-path="url(#jarclip)">{coins}</g>'
            f'<rect x="54" y="52" width="132" height="26" rx="9" fill="{RED}" stroke="{INK}" stroke-width="{SW}"/>'
            f'<rect x="72" y="80" width="10" height="70" rx="5" fill="#fff" opacity=".8"/>'
            + label(82, 92, 76, 34, "هدفي", 22, "#C0392B")
            + star_path(198, 40, 18, GOLD) + star_path(36, 60, 11, GOLD))


# ---------- ملصقات النصوص ----------
def badge_saver():
    import math
    pts = []
    for i in range(48):
        a = i * math.pi / 24
        r = 104 if i % 2 == 0 else 94
        pts.append(f"{120 + r*math.cos(a):.1f},{120 + r*math.sin(a):.1f}")
    return (f'<polygon points="{" ".join(pts)}" fill="{GREEN}" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
            f'<circle cx="120" cy="120" r="78" fill="{CREAM}" stroke="{INK}" stroke-width="4"/>'
            + star_path(120, 70, 20, GOLD) +
            f'<text x="120" y="134" font-size="34" class="t" fill="{GREEN_D}">أنا أدّخر</text>'
            f'<text x="120" y="172" font-size="34" class="t" fill="{ORANGE}">بذكاء!</text>')


def bubble_think():
    return (f'<path d="M30,60 Q30,30 60,30 H180 Q210,30 210,60 V140 Q210,170 180,170 H110 L70,210 L80,170 H60 Q30,170 30,140Z" '
            f'fill="#fff" stroke="{INK}" stroke-width="{SW}" stroke-linejoin="round"/>'
            f'<text x="120" y="92" font-size="32" class="t" fill="{TEAL_D}">نفكّر قبل</text>'
            f'<text x="120" y="138" font-size="32" class="t" fill="{PURP_D}">ما نشتري!</text>'
            + f'<circle cx="196" cy="34" r="20" fill="{GOLD}" stroke="{INK}" stroke-width="4"/>'
            f'<text x="196" y="45" font-size="28" class="t" fill="{INK}">؟</text>')


def heart_give():
    return (heart(120, 112, 3.6, "#FF7FA8") +
            f'<text x="120" y="108" font-size="30" class="t" fill="#fff" stroke="{INK}" stroke-width="7" paint-order="stroke">العطاء</text>'
            f'<text x="120" y="146" font-size="27" class="t" fill="#fff" stroke="{INK}" stroke-width="7" paint-order="stroke">يكبّر القلب</text>')


def star_bravo(word="إيدك!", col=RED):
    return (star_path(120, 124, 108, GOLD) +
            f'<text x="120" y="140" font-size="28" class="t" fill="{INK}">عاشت</text>'
            f'<text x="120" y="169" font-size="28" class="t" fill="{col}">{word}</text>'
            + face(120, 84, 0.5))


def star_bravo_f():
    return star_bravo("إيدچ!", PURP_D)


def done_check():
    return (f'<circle cx="120" cy="104" r="76" fill="{TEAL}" stroke="{INK}" stroke-width="{SW}"/>'
            f'<path d="M84,106 L110,132 L158,80" stroke="#fff" stroke-width="20" fill="none" stroke-linecap="round" stroke-linejoin="round"/>'
            f'<path d="M84,106 L110,132 L158,80" stroke="{INK}" stroke-width="5" fill="none" stroke-linecap="round" stroke-linejoin="round" opacity=".0"/>'
            + label(40, 178, 160, 46, "مهمّة منجزة", 27, TEAL_D, "#fff"))


def steps_goal():
    foot = lambda x, y, r, c: (f'<g transform="rotate({r} {x} {y})"><ellipse cx="{x}" cy="{y}" rx="13" ry="19" fill="{c}" stroke="{INK}" stroke-width="4"/>'
                               + "".join(f'<circle cx="{x+dx}" cy="{y-26+dy}" r="4.5" fill="{c}" stroke="{INK}" stroke-width="2.5"/>'
                                         for dx, dy in [(-9, 4), (-3, 0), (4, 0), (10, 4)]) + '</g>')
    return (f'<rect x="14" y="16" width="216" height="216" rx="40" fill="{CREAM}" stroke="{INK}" stroke-width="4"/>'
            + foot(48, 128, -20, TEAL) + foot(78, 100, 15, GOLD) + foot(110, 80, -18, PURP) + foot(142, 58, 14, RED)
            + f'<path d="M180,36 V112" stroke="{INK}" stroke-width="6" stroke-linecap="round"/>'
            f'<path d="M180,38 L214,52 L180,66Z" fill="{GREEN}" stroke="{INK}" stroke-width="4.5" stroke-linejoin="round"/>'
            + f'<text x="122" y="178" font-size="27" class="t" fill="{INK}">خطوة خطوة</text>'
            f'<text x="122" y="212" font-size="27" class="t" fill="{GREEN_D}">نوصل للهدف</text>')


# ملصقات عريضة (خانتان)
def wordmark():
    return (f'<defs><linearGradient id="wm" x1="1" x2="0"><stop offset="0" stop-color="{PURP_D}"/><stop offset=".3" stop-color="#E0463A"/>'
            f'<stop offset=".55" stop-color="{GOLD_D}"/><stop offset=".75" stop-color="{GREEN_D}"/><stop offset="1" stop-color="{TEAL_D}"/></linearGradient></defs>'
            f'<path d="M70,78 Q155,34 240,34" stroke="{TEAL}" stroke-width="12" fill="none" stroke-linecap="round"/>'
            f'<path d="M240,34 Q325,34 410,78" stroke="{GOLD}" stroke-width="12" fill="none" stroke-linecap="round"/>'
            + coin(240, 34, 24) +
            f'<text x="240" y="162" font-size="84" class="t" fill="url(#wm)" stroke="{INK}" stroke-width="5" stroke-linejoin="round" paint-order="stroke">أموالي الذكية</text>'
            f'<text x="240" y="218" font-size="36" class="t" fill="#3F3F3F" style="font-family:\'Baloo\';letter-spacing:1px">— my smart money —</text>')


def banner():
    return (f'<path d="M20,70 L60,60 L48,100 L60,140 L20,130 L34,100Z" fill="{GREEN_D}" stroke="{INK}" stroke-width="4.5" stroke-linejoin="round"/>'
            f'<path d="M460,70 L420,60 L432,100 L420,140 L460,130 L446,100Z" fill="{ORANGE}" stroke="{INK}" stroke-width="4.5" stroke-linejoin="round"/>'
            f'<rect x="50" y="34" width="380" height="140" rx="30" fill="#fff" stroke="{INK}" stroke-width="{SW}"/>'
            f'<text x="240" y="98" font-size="54" class="t" fill="#2E8B3A">ادّخر اليوم</text>'
            f'<text x="240" y="156" font-size="46" class="t" fill="{ORANGE}">لمستقبل أفضل!</text>'
            + coin(62, 186, 20) + coin(418, 30, 18) + star_path(440, 186, 14, GOLD))


STICKERS = [
    # (code, name, role, func, wide)
    ("S01", "دينار", "العملة المرحة — يعرّف الطفل بالنقود", dinar, False),
    ("S02", "وفّور", "صندوق التوفير", waffour, False),
    ("S03", "حسّوب", "صندوق الإنفاق — يخطّط قبل الشراء", hasoob, False),
    ("S04", "حنّون", "صندوق الصدقة", hanoon, False),
    ("S05", "زين", "يدّخر ويعطي", zain, False),
    ("S06", "نور", "تدّخر وتعطي", noor, False),
    ("S07", "حكيم", "البومة المعلّمة", hakeem, False),
    ("S08", "نبتة", "التوفير يكبر شوية شوية", nabta, False),
    ("S09", "نخلة الخير", "لمسة عراقية: النخلة والتمر", nakhla, False),
    ("S10", "جرّة الهدف", "هدف الادخار", jar, False),
    ("S11", "أنا أدّخر بذكاء", "شارة تشجيع", badge_saver, False),
    ("S12", "نفكّر قبل ما نشتري", "رسالة تعليمية", bubble_think, False),
    ("S13", "العطاء يكبّر القلب", "رسالة تعليمية", heart_give, False),
    ("S14", "عاشت إيدك", "تشجيع (للولد)", star_bravo, False),
    ("S14b", "عاشت إيدچ", "تشجيع (للبنت)", star_bravo_f, False),
    ("S15", "مهمّة منجزة", "تشجيع على المساعدة في البيت", done_check, False),
    ("S15", "مهمّة منجزة", "نسخة إضافية لجدول المهام", done_check, False),
    ("S14", "عاشت إيدك", "نسخة إضافية", star_bravo, False),
    ("S14b", "عاشت إيدچ", "نسخة إضافية", star_bravo_f, False),
    ("S16", "خطوة خطوة", "تخطيط الأهداف", steps_goal, False),
    ("S17", "شعار أموالي الذكية", "الشعار النصّي", wordmark, True),
    ("S18", "ادّخر اليوم", "الشعار الدعائي", banner, True),
]


def build(out: Path):
    cells = []
    for code, name, role, fn, wide in STICKERS:
        vb = "0 0 480 240" if wide else "0 0 240 240"
        cells.append(
            f'<figure class="cell{" wide" if wide else ""}">'
            f'<svg viewBox="{vb}" xmlns="http://www.w3.org/2000/svg"><g filter="url(#cut)">{fn()}</g></svg>'
            f'<figcaption><b>{code}</b> · {name}<small>{role}</small></figcaption></figure>')
    html = f"""<!DOCTYPE html>
<html lang="ar" dir="rtl"><head><meta charset="utf-8"><title>أموالي الذكية — ورقة ملصقات DTF</title>
<style>
@font-face {{ font-family: 'Baloo'; src: url('BalooBhaijaan2.ttf'); font-weight: 400 800; }}
* {{ box-sizing: border-box; margin: 0; }}
html, body {{ width: 1123px; height: 1587px; }}
body {{ font-family: 'Baloo', sans-serif; color: {INK}; padding: 34px 40px 24px;
  background: radial-gradient(circle at 20% 10%, #FFF4D6 0, transparent 40%),
              radial-gradient(circle at 90% 90%, #E2F6F1 0, transparent 45%), #FFFBF3; }}
header {{ display: flex; align-items: center; justify-content: space-between; height: 118px;
  border-bottom: 3px dashed #E5D9C3; margin-bottom: 14px; }}
header h1 {{ font-size: 46px; line-height: 1; font-weight: 800; }}
header h1 span {{ color: {GREEN_D}; }}
header p {{ font-size: 18px; color: #7A6E66; margin-top: 6px; }}
.spec {{ text-align: left; font-size: 15px; line-height: 1.5; color: #7A6E66; background: #fff;
  border: 2px solid #EFE4D0; border-radius: 16px; padding: 10px 16px; }}
.spec b {{ color: {INK}; }}
main {{ display: grid; grid-template-columns: repeat(4, 1fr); grid-auto-rows: 222px; gap: 6px 14px; }}
.cell {{ display: flex; flex-direction: column; align-items: center; justify-content: center; }}
.cell.wide {{ grid-column: span 2; }}
.cell svg {{ width: 192px; height: 192px; overflow: visible; filter: drop-shadow(0 4px 5px rgba(58,46,42,.18)); }}
.cell.wide svg {{ width: 384px; }}
figcaption {{ font-size: 16px; text-align: center; line-height: 1.15; margin-top: 2px; }}
figcaption b {{ color: {ORANGE}; font-family: monospace; font-size: 14px; }}
figcaption small {{ display: block; font-size: 13px; color: #9A8E85; }}
footer {{ position: absolute; bottom: 18px; left: 40px; right: 40px; font-size: 13px; color: #A79C92;
  display: flex; justify-content: space-between; }}
.t {{ font-family: 'Baloo'; font-weight: 800; text-anchor: middle; direction: rtl; }}
/* وضع الطباعة: خلفية شفافة، بلا عناوين */
body.print {{ background: none; }}
body.print header, body.print figcaption, body.print footer {{ visibility: hidden; }}
body.print .cell svg {{ filter: none; }}
</style></head>
<body>
<svg width="0" height="0" style="position:absolute"><defs>
  <filter id="cut" x="-10%" y="-10%" width="120%" height="120%">
    <feMorphology in="SourceAlpha" operator="dilate" radius="7" result="d"/>
    <feGaussianBlur in="d" stdDeviation="1.2" result="db"/>
    <feComponentTransfer in="db" result="dm"><feFuncA type="linear" slope="6" intercept="-2"/></feComponentTransfer>
    <feFlood flood-color="#ffffff"/><feComposite in2="dm" operator="in" result="w"/>
    <feMerge><feMergeNode in="w"/><feMergeNode in="SourceGraphic"/></feMerge>
  </filter></defs></svg>
<header>
  <div><h1>أموالي الذكية <span>· ورقة ملصقات</span></h1>
  <p>شخصيات أصلية للمشروع — كتالوج DTF، الإصدار 2 (بعد المراجعة)</p></div>
  <div class="spec"><b>المقاس:</b> A3 ‏(297×420 ملم) · 300 DPI<br><b>الملف:</b> PNG بخلفية شفافة<br><b>الحافة:</b> إطار أبيض 2 ملم حول كل ملصق</div>
</header>
<main>{''.join(cells)}</main>
<footer><span>تعليم اليوم .. لمستقبل ذكي</span><span>محتوى تعليمي — لا أموال حقيقية</span></footer>
</body></html>"""
    out.write_text(html, encoding="utf-8")


if __name__ == "__main__":
    build(Path(__file__).with_name("sheet.html"))
    print("sheet.html written")
