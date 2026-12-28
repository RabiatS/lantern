"""Lantern's App Store cards, one long strip in Lantern's own look.

    python3 cards.py <phone|pad> [card numbers]

Screens are real captures of the app (shoot.sh). The lantern is the app's own
art, drawn larger. Anything in CROSS runs over the edge between two cards.
"""
import subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from PIL import Image

HERE = Path(__file__).resolve().parent
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
KIND = sys.argv[1]
PAD, MAC = KIND == "pad", KIND == "mac"
W, H = (2880, 1800) if MAC else (2064, 2752) if PAD else (1320, 2868)
CW, CH = (3024, 1772) if MAC else (W, H)  # what a capture measures
DEVICE = "iPad" if PAD else "iPhone"
GROUND = {"D": "#000", "L": "#f5f5f5"}
cap = lambda n: (HERE / "cap" / f"{KIND}-{n}.png").as_uri()
art = lambda n: (HERE / "art" / f"{n}.png").as_uri()

CSS = f"""*{{margin:0;padding:0;box-sizing:border-box}}html,body{{width:{W}px;height:{H}px;overflow:hidden}}
body{{font-family:-apple-system,system-ui;position:relative;-webkit-font-smoothing:antialiased}}body>*{{position:absolute}}
h1{{left:{120 if PAD else 92}px;font-weight:600;letter-spacing:-.045em;line-height:.98;white-space:pre}}
p{{left:{126 if PAD else 100}px;font-weight:500;letter-spacing:-.015em;line-height:1.25;white-space:pre}}
.L{{color:#1d1d1f}}.D{{color:#f5f5f7}}.L p{{color:#6e6e73}}.D p{{color:#a1a1a6}}
.dev img,.tile img{{position:absolute;display:block}}.isle{{position:absolute;background:#000;border-radius:999px}}"""

def text(big, small, size=None, y=None):
    size = size or (190 if PAD else 186); y = y or (130 if PAD else 150); px = 64 if PAD else 58
    foot = y + size * .98 * (big.count("\n") + 1) + 40
    return f'<h1 style="top:{y}px;font-size:{size}px">{big}</h1><p style="top:{foot:.0f}px;font-size:{px}px">{small}</p>'

def glow(x, y, r, c, a):
    return f'<div style="left:{x-r}px;top:{y-r}px;width:{2*r}px;height:{2*r}px;background:radial-gradient(circle,{c},transparent 70%);opacity:{a}"></div>'

AMBER = {"D": ("#ff9a3c", .42), "L": ("#ffb25c", .55)}

def device(shot, x, y, w, turn=0):
    "A plain slim frame around a real capture."
    dark = shot.endswith("dark")
    b = w * (.022 if PAD else .021); sw = w - 2 * b; h = sw * CH / CW + 2 * b; r = w * (.045 if PAD else .158)
    rim = "linear-gradient(120deg,#8e8e93,#2c2c2e 12%,#161618 50%,#2c2c2e 88%,#8e8e93)"
    shade = "rgba(0,0,0,.6)" if dark else "rgba(60,40,20,.24)"
    isle = "" if PAD else f'<div class="isle" style="left:{b+sw*.358}px;top:{b+sw*.032}px;width:{sw*.284}px;height:{sw*.084}px"></div>'
    return (f'<div class="dev" style="left:{x}px;top:{y}px;width:{w}px;height:{h:.1f}px;border-radius:{r}px;background:{rim};transform:rotate({turn}deg);box-shadow:0 {w*.05}px {w*.12}px {shade}">'
            f'<i style="position:absolute;inset:{w*.0045}px;border-radius:{r-w*.0045}px;background:#050506"></i>'
            f'<img src="{cap(shot)}" style="left:{b}px;top:{b}px;width:{sw}px;border-radius:{r-b}px">{isle}</div>')

def window(shot, x, y, w):
    "A Mac window as macOS draws it, corners and all."
    dark = shot.endswith("dark")
    return (f'<img src="{cap(shot)}" style="left:{x}px;top:{y}px;width:{w}px;filter:drop-shadow(0 0 1px {"#777" if dark else "#aaa"}) drop-shadow(0 50px 90px rgba({"0,0,0,.7" if dark else "60,40,20,.3"}))">')

def tile(shot, box, x, y, w, turn=0, r=.06, ground=None, pad=0):
    "A piece of a real capture, lifted out. box is x, y, width, height in capture pixels."
    bx, by, bw, bh = box; k = (w - 2 * pad) / bw; dark = shot.endswith("dark")
    ground = ground or ("#1c1c1e" if dark else "#fff")
    edge = "rgba(255,255,255,.16)" if dark else "rgba(0,0,0,.06)"
    blend = "mix-blend-mode:lighten;" if dark else "mix-blend-mode:darken;"
    return (f'<div class="tile" style="left:{x}px;top:{y}px;width:{w}px;height:{bh*k+2*pad:.1f}px;border-radius:{r*w}px;background:{ground};transform:rotate({turn}deg);isolation:isolate;'
            f'box-shadow:0 0 0 2px {edge},0 {w*.05}px {w*.13}px rgba({"0,0,0,.75" if dark else "60,40,20,.28"})">'
            f'<div style="position:absolute;left:{pad}px;top:{pad}px;width:{bw*k}px;height:{bh*k}px;overflow:hidden;border-radius:{max(r*w-pad,0)}px;{blend if pad else ""}">'
            f'<img src="{cap(shot)}" style="left:{-bx*k}px;top:{-by*k}px;width:{CW*k}px"></div></div>')

def lantern(kind, cx, bottom, tall, turn=0, halo=True):
    "The glass at any size, standing at `bottom`. The cut glass hides what is behind it; its light only adds."
    k = tall / 1672; tone = "light" if kind == "light" else "dark"
    side = 2400 * k; left, top = cx - 1198.5 * k, bottom - 1985 * k
    origin = f"transform-origin:{1198.5*k}px {1149*k}px;transform:rotate({turn}deg);"
    blend = "multiply" if tone == "light" else "screen"
    edge = "-webkit-mask-image:radial-gradient(closest-side,#000 55%,transparent 100%);"
    out = f'<img src="{art(kind)}" style="left:{left}px;top:{top}px;width:{side}px;mix-blend-mode:{blend};{edge}{origin}">' if halo else ""
    return out + (f'<div style="left:{left}px;top:{top}px;width:{side}px;height:{side}px;{origin}">'
                  f'<img src="{art("cut_"+kind)}" style="position:absolute;left:{800*k}px;top:{290*k}px;width:{800*k}px"></div>')

def on(p, x, y):
    b = p[2] * (.022 if PAD else .021); k = (p[2] - 2 * b) / CW
    return p[0] + b + x * k, p[1] + b + y * k, k

def risen(shot_glass, p, grow, kind):
    "The lantern on the home screen, standing where it stands there, but larger than the phone."
    cx, foot, tall = shot_glass; x, y, k = on(p, cx, foot)
    return lantern(kind, x, y, tall * k * grow)

def amber(tone, x, y, r): c, a = AMBER[tone]; return glow(x, y, r, c, a)

if MAC:
    M = (240, 500, 2400); k = 2400 / 3024
    cards = {
        1: ("D", [amber("D", 1650, 1200, 1300), text("AI with no signal", "It runs on your Mac, not on a server", 180, 110), window("home-dark", *M), lambda: lantern("dark", 240 + 1778 * k, 500 + 1283 * k, 1088 * k * 1.42)]),
        2: ("L", [amber("L", 2300, 500, 1200), text("Ask anything, anywhere", "On a plane, on a train or off the grid", 180, 110), window("packing-light", *M)]),
        3: ("D", [amber("D", 2300, 900, 1200), text("Watch it think", "Speed, chip, memory and heat, live", 180, 110), window("tire-dark", 120, 500, 2300), lambda: tile("tire-dark", (2510, 110, 480, 1240), 1985, 150, 680, 0, .08, "#1c1c1e", 50)]),
        4: ("D", [amber("D", 2000, 900, 1300), text("Only you see it", "No account. No server.", 230, 520), lambda: lantern("bright", 2010, 1900, 1740, 14), lambda: tile("tire-dark", (2525, 1222, 420, 120), 1330, 1130, 1180, 0, .07, "#1c1c1e", 90)]),
    }
elif PAD:
    HOME = (1032, 1680, 1085)
    P = (252, 800, 1560)
    cards = {
        1: ("D", [amber("D", 1032, 1500, 1300), text("AI with no signal", "It runs on your iPad, not on a server"), device("home-dark", *P), lambda: risen(HOME, P, 1.72, "dark")]),
        2: ("L", [amber("L", 1500, 900, 1200), text("Ask anything, anywhere", "On a plane, on a trail or in a tunnel", 176), device("rainbow-light", *P), lambda: tile("rainbow-light", (405, 185, 1240, 690), 120, 930, 1824, 0, .035, "#f5f5f5", 76)]),
        3: ("D", [amber("D", 1032, 2500, 1400), text("One step at a time", "Roadside help that works offline"), device("steps-dark", *P), lambda: tile("steps-dark", (415, 205, 1230, 350), 120, 920, 1824, 0, .035, pad=84)]),
        4: ("L", [amber("L", 500, 1300, 1200), text("A helper for\nwherever you are", "Each one is a tap away"), device("home-light", 252, 1010, 1560), lambda: tile("helpers-light", (468, 830, 1130, 1120), 300, 1130, 1464, 0, .05, "#f5f5f5", 64)]),
        5: ("D", [amber("D", 1032, 900, 1200), text("Watch it think", "Speed, memory and heat, live"), device("device-dark", *P), lambda: tile("device-dark", (392, 175, 1290, 455), 120, 900, 1824, 0, .035, pad=50)]),
        6: ("D", [amber("D", 1032, 1500, 1300), text("Only you see it", "No account. No server."), lambda: lantern("bright", 1180, 2900, 2150, 14), lambda: tile("device-dark", (425, 810, 480, 135), 262, 1950, 1540, 0, .06, pad=110)]),
    }
else:
    HOME = (660, 1792, 1372)
    P1, P2, P3, P5, P7 = (180, 1080, 960), (180, 1010, 960), (130, 820, 1060), (150, 980, 1020), (180, 1050, 960)
    cards = {
        1: ("D", [amber("D", 660, 1700, 1250), text("AI with\nno signal", "It runs on your iPhone,\nnot on a server", 220), device("home-dark", *P1), lambda: risen(HOME, P1, 1.42, "dark")]),
        2: ("L", [amber("L", 1100, 900, 1100), text("Ask anything,\nanywhere", "On a plane, on a trail or in a tunnel"), device("rainbow-light", *P2), lambda: tile("rainbow-light", (46, 380, 1240, 1190), 60, 1230, 1200, 0, .06, "#f5f5f5", 56)]),
        3: ("D", [amber("D", 660, 2700, 1300), text("One step\nat a time", "Roadside help that works offline", 212), device("steps-dark", *P3), lambda: tile("steps-dark", (50, 405, 1240, 500), 60, 1150, 1200, 0, .06, pad=64)]),
        4: ("L", [amber("L", 200, 1200, 1100), text("A helper for\nwherever you are", "Each one is a tap away", 158), device("home-light", 180, 900, 960), lambda: tile("helpers-light", (50, 405, 1220, 2200), 90, 1010, 1140, 0, .08, "#f5f5f5", 56)]),
        5: ("D", [amber("D", 900, 1200, 1100), text("Watch it\nthink", "Speed, memory and heat, live", 220), device("device-dark", *P5), lambda: tile("device-dark", (0, 325, 1320, 725), 50, 1150, 1220, 0, .06, "#0b0b0c")]),
        6: ("L", [amber("L", 900, 1700, 1200), text("Good answer?\nShare it.", "As a card or as plain text", 186), lambda: tile("share-dark", (80, 473, 1160, 800), 130, 1850, 1120, 6, .066, "#000"), lambda: tile("share-light", (80, 473, 1160, 800), 70, 960, 1160, -5, .066, "#f5f5f5")]),
        7: ("D", [amber("D", 660, 1600, 1200), text("Only you\nsee it", "No account. No server.", 220), lambda: lantern("bright", 800, 2860, 2000, 14), lambda: tile("device-dark", (50, 1335, 560, 170), 90, 2080, 1140, 0, .07, "#1c1c1e", 90)]),
        8: ("L", [amber("L", 300, 1000, 1100), text("Gone in\nseven days", "Chats delete themselves", 212), device("chats-light", 130, 850, 1060)]),
    }

def build(n):
    tone, parts = cards[n]
    body = "".join(p() if callable(p) else p for p in parts)
    return f'<!doctype html><meta charset=utf-8><style>{CSS}</style><body class="{tone}" style="background:{GROUND[tone]}">{body}'

def draw(n):
    out = HERE / "out" / KIND / f"{n}.png"; out.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=HERE) as t:
        page = Path(t, "c.html"); page.write_text(build(n))
        subprocess.run([CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--allow-file-access-from-files", "--no-first-run", f"--user-data-dir={t}/u",
                        "--virtual-time-budget=4000", f"--window-size={W},{H}", "--force-device-scale-factor=1", f"--screenshot={t}/c.png", page.as_uri()],
                       capture_output=True, timeout=90)
        im = Image.open(f"{t}/c.png").convert("RGB"); assert im.size == (W, H), im.size; im.save(out, optimize=True)
    return n

if __name__ == "__main__":
    want = [int(a) for a in sys.argv[2:]] or sorted(cards)
    with ThreadPoolExecutor(3) as pool: list(pool.map(draw, want))
    ims = [Image.open(HERE / "out" / KIND / f"{n}.png") for n in sorted(cards) if (HERE / "out" / KIND / f"{n}.png").exists()]
    h = 560 if MAC else 640 if PAD else 900; ims = [i.resize((round(i.width * h / i.height), h), Image.LANCZOS) for i in ims]
    s = Image.new("RGB", (sum(i.width + 10 for i in ims), h), "#777"); x = 0
    for i in ims: s.paste(i, (x, 0)); x += i.width + 10
    s.save(HERE / "out" / f"sheet-{KIND}.jpg", quality=92)
