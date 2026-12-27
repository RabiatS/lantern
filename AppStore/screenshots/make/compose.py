"""Compose App Store pictures from app captures, with headless Chrome.

    python3 compose.py <folder of captures> <folder for pictures>

Every screen is a real capture of the app (see capture.sh). This adds the line
above it, the device edge and the lantern's light, nothing else.
"""
import pathlib, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor
from PIL import Image

RAW, OUT = (pathlib.Path(p).resolve() for p in sys.argv[1:3])
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"

# name, capture, line, dark
PHONE = [
    ("1-home", "home-d", "AI that works<br>with no signal", True),
    ("2-answer", "packing", "Ask anything.<br>It stays with you", False),
    ("3-steps", "steps", "Stuck? Take it<br>one step at a time", False),
    ("4-helpers", "helpers", "A helper for<br>wherever you are", False),
    ("5-readings", "device-d", "See what your<br>iPhone is doing", True),
    ("6-chats", "chats", "Chats that<br>delete themselves", False),
]
PAD = [
    ("1-home", "home-d", "AI that works with no signal", True),
    ("2-answer", "packing", "Ask anything. It stays with you", False),
    ("3-guide", "tire", "Guides that work with no signal", False),
    ("4-readings", "device-d", "See what your iPad is doing", True),
    ("5-chats", "chats", "Chats that delete themselves", False),
]
MAC = [
    ("1-home", "home-d", "AI that works with no signal", True),
    ("2-readings", "tire-d", "Watch your Mac think", True),
    ("3-answer", "packing", "Ask anything. It stays on your Mac", False),
]

# canvas w, h, type size, space above the line, screen top, screen width, corner, edge
SETS = {
    "iphone-6.9": ("phone", PHONE, 1320, 2868, 132, 190, 620, 1060, 150, 22),
    "iphone-6.3": ("phone", PHONE, 1206, 2622, 121, 174, 567, 968, 137, 20),
    "ipad-13": ("pad", PAD, 2064, 2752, 124, 170, 440, 1640, 62, 30),
    "mac": ("mac", MAC, 2880, 1800, 104, 96, 290, 2440, 40, 0),
}

PAGE = """<!doctype html><meta charset=utf-8><style>
*{{margin:0;box-sizing:border-box}}
body{{width:{w}px;height:{h}px;overflow:hidden;position:relative;background:{ground};color:{ink};
 font-family:-apple-system,system-ui;-webkit-font-smoothing:antialiased}}
.light{{position:absolute;left:50%;top:{lt}px;width:{lw}px;height:{lh}px;transform:translateX(-50%);
 background:radial-gradient(closest-side,{glow},transparent)}}
h1{{position:absolute;top:{top}px;width:100%;text-align:center;font-size:{size}px;line-height:1.08;
 font-weight:600;letter-spacing:-.028em}}
.device{{position:absolute;left:50%;top:{st}px;width:{sw}px;transform:translateX(-50%);
 border-radius:{r}px;{edge}}}
img{{display:block;width:100%;border-radius:{ri}px}}
</style><div class=light></div><h1>{line}</h1><div class=device><img src="{src}"></div>"""


def picture(folder, prefix, shot, w, h, size, top, st, sw, r, e):
    name, capture, line, dark = shot
    shot_file = RAW / f"{prefix}-{capture}.png"
    if not shot_file.is_file():
        raise SystemExit(f"no capture {shot_file.name}")
    # A sleeping or locked Mac hands back a see-through window.
    middle = Image.open(shot_file).convert("RGBA")
    if middle.getpixel((middle.width // 2, middle.height // 2))[3] < 255:
        raise SystemExit(f"{shot_file.name} is empty: wake and unlock the Mac, then capture again")
    edge = (f"padding:{e}px;background:#101012;box-shadow:0 0 0 {max(2, e // 7)}px {'#4a4a4e' if dark else '#2b2b2e'},"
            f"0 {w // 26}px {w // 11}px rgba(0,0,0,{.6 if dark else .22})") if e else \
           f"box-shadow:0 0 0 2px {'#3a3a3d' if dark else '#d4d4d8'},0 50px 130px rgba(0,0,0,{.7 if dark else .24})"
    page = PAGE.format(w=w, h=h, ground="#000" if dark else "#f5f5f5", ink="#f5f5f7" if dark else "#1d1d1f",
                       glow="rgba(255,160,70,.50)" if dark else "rgba(255,176,92,.55)",
                       lt=int(st - h * .16), lw=int(w * 1.5), lh=int(h * .55), top=top, size=size, st=st, sw=sw,
                       r=r, ri=max(r - e, 0), edge=edge, line=line, src=shot_file.as_uri())
    out = OUT / folder / f"{name}.png"
    out.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        source = pathlib.Path(tmp, "page.html")
        source.write_text(page)
        subprocess.run([CHROME, "--headless=new", "--hide-scrollbars", f"--user-data-dir={tmp}/profile",
                        "--force-device-scale-factor=1", f"--window-size={w},{h}", "--allow-file-access-from-files",
                        "--virtual-time-budget=3000", f"--screenshot={out}", source.as_uri()],
                       check=True, capture_output=True, timeout=60)
    # Apple refuses transparency, and the exact size matters.
    image = Image.open(out).convert("RGB")
    assert image.size == (w, h), (out, image.size)
    image.save(out, optimize=True)
    return out


with ThreadPoolExecutor(3) as pool:
    jobs = [pool.submit(picture, folder, prefix, shot, *numbers)
            for folder, (prefix, shots, *numbers) in SETS.items() for shot in shots]
    for job in jobs:
        print(job.result().relative_to(OUT))
