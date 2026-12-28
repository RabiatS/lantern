"""Lantern's App Store preview: the app itself, recorded (rec.sh), with a few words over it.

    python3 film.py <phone|pad> still 1,2,3   |   python3 film.py <phone|pad> render
"""
import subprocess, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
KIND, MODE = sys.argv[1:3]; PAD = KIND == "pad"
W, H = (1200, 1600) if PAD else (886, 1920); FPS = 30; END = 25.0
SF = "/System/Library/Fonts/SFNS.ttf"; SRC = (2064, 2752) if PAD else (1320, 2868)

class Clip:
    "A recording as steady frames. Zero is the moment the app's first screen appears."
    def __init__(s, name):
        need = [x for k in S if k[1] == name for _, x in k[2]]; s.lo, hi = max(0, min(need)-.1), max(need)+.2
        src = f"rec/{KIND}-{name}.mov"; w, h = 60, round(60*SRC[1]/SRC[0]/2)*2
        def read(args, vf, w, h):
            raw = subprocess.run(["ffmpeg", "-v", "error", *args, "-i", src, "-vf", vf, "-f", "rawvideo", "-pix_fmt", "rgb24", "-"], capture_output=True, check=True).stdout
            return np.frombuffer(raw, np.uint8).reshape(-1, h, w, 3)
        # The simulator's home screen is bright, then the app opens black, then its own screen comes. Small frames find it.
        lit = read([], f"fps=60,scale={w}:{h}", w, h)[:, h//10:-h//25].astype(np.float32).max(3).mean((1, 2))
        start = np.where(lit < 1.2)[0][0]; zero = next(i for i in range(start+5, len(lit)) if lit[i] > 1.6)/60
        s.f = read([], f"fps={FPS},trim={zero+s.lo:.3f}:{zero+hi:.3f},setpts=PTS-STARTPTS,scale={W}:-2:flags=lanczos,crop={W}:{H}:0:0", W, H)
        print(name, "opens at", round(zero, 2), "left", round(len(lit)/60-zero, 2), "needs", round(hi, 2), flush=True)
    def at(s, t): return s.f[min(len(s.f)-1, max(0, int(round((t-s.lo)*FPS))))].astype(np.float32)

smooth = lambda a, b, x: (lambda t: t*t*(3-2*t))(float(np.clip((x-a)/(b-a), 0, 1)))
# film second, recording, points (film second, second of the recording), words (line, small line, from, to)
S = [(0.0, "ask", [(0, .05), (4.0, 3.4)], [("AI with no signal", "", 1.5, 3.5)]),
     (4.0, "ask", [(4.0, 3.95), (11.2, 11.15)], [("Ask anything, anywhere", "", 7.9, 10.8)]),
     (11.0, "steps", [(11.0, 2.9), (14.4, 6.4)], [("One step at a time", "", 11.4, 14.0)]),
     (14.3, "helpers", [(14.3, 2.75), (17.2, 5.65)], [("A helper for wherever you are", "", 14.9, 16.8)]),
     (17.1, "device", [(17.1, 2.75), (20.0, 5.65)], [("Watch it think", "", 17.7, 19.6)]),
     (19.9, "share", [(19.9, 2.75), (22.3, 5.15)], [("Good answer? Share it.", "", 20.4, 21.9)]),
     (22.2, "ask", [(22.2, 1.3), (25.5, 3.6)], [("Only you see it", "No account. No server.", 22.6, 99)])]

def words(line, size, weight, colour):
    f = ImageFont.truetype(SF, size); f.set_variation_by_axes([100, min(28, max(17, size)), 400, weight] if len(f.get_variation_axes()) == 4 else [weight])
    track = -.028*size; w = sum(f.getlength(c)+track for c in line); im = Image.new("L", (W, int(size*1.7))); d = ImageDraw.Draw(im); x = (W-w)/2
    for i, c in enumerate(line):
        d.text((x, size*.2), c, font=f, fill=255); x += (f.getlength(line[i:i+2])-f.getlength(line[i+1:i+2]) if i+1 < len(line) else 0)+track
    return np.asarray(im, np.float32)/255, colour
TEXT = {}
def caption(img, line, small, a, b, t):
    q = smooth(a, a+.45, t)*(1-smooth(b-.35, b, t))
    if q <= 0: return img
    size = 62 if PAD else 66; tall = 330 if PAD else 420
    ramp = np.clip((np.arange(H)-(H-tall-140))/260, 0, 1); ramp = (ramp*ramp*(3-2*ramp)*q)[:, None, None]
    img = img*(1-ramp*.94)
    y = H-tall+(60 if PAD else 110)+int((1-smooth(a, a+.6, t))*16)
    for txt, sz, wt, col, dy in ((line, size, 600, 245., 0), (small, 40, 500, 170., int(size*1.45))):
        if not txt: continue
        m, c = TEXT.setdefault((txt, sz), words(txt, sz, wt, col)); m = (m*q)[:, :, None]; img[y+dy:y+dy+m.shape[0]] = img[y+dy:y+dy+m.shape[0]]*(1-m)+c*m
    return img

def soft(img, r):
    if r < .5: return img
    k = 4; im = Image.fromarray(img.astype(np.uint8)).resize((W//k, H//k), Image.BOX).filter(ImageFilter.GaussianBlur(r/k)); return np.asarray(im.resize((W, H), Image.BICUBIC), np.float32)

clips = {n: Clip(n) for n in {s[1] for s in S}}
FADE = .45
def when(points, t):
    (a, x), (b, y) = points; return x+(y-x)*(t-a)/(b-a)
def frame(t):
    out = None
    for k, (a, n, pts, wd) in enumerate(S):
        z = S[k+1][0]+FADE if k+1 < len(S) else 99
        if not a <= t < z: continue
        f = clips[n].at(when(pts, t))
        for w in wd: f = caption(f, *w, t)
        q = smooth(0, FADE, t-a) if k else 1.
        if out is None: out = f
        elif q < 1 and k != 1: r = 14; out = soft(out, r*q)*(1-q)+soft(f, r*(1-q))*q
        else: out = out*(1-q)+f*q
    return np.clip(out*(1-smooth(END-.5, END, t))*(smooth(0, .25, t)), 0, 255).astype(np.uint8)

if MODE == "still":
    ims = [Image.fromarray(frame(float(x))).resize((W*560//H, 560)) for x in sys.argv[3].split(",")]
    s = Image.new("RGB", (sum(i.width+6 for i in ims), 560), "#777"); x = 0
    for i in ims: s.paste(i, (x, 0)); x += i.width+6
    s.save(f"out/film-{KIND}.jpg", quality=92)
else:
    p = subprocess.Popen(["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", "30", "-i", "-", "-i", "out/score.wav",
        "-c:v", "libx264", "-preset", "slow", "-profile:v", "high", "-level", "4.0", "-pix_fmt", "yuv420p", "-b:v", "11M", "-maxrate", "12M", "-bufsize", "20M", "-x264-params", "nal-hrd=cbr:keyint=30:min-keyint=15:colorprim=bt709:transfer=bt709:colormatrix=bt709",
        "-vf", "scale=out_color_matrix=bt709:out_range=tv", "-color_range", "tv", "-c:a", "aac", "-b:a", "256k", "-ar", "48000", "-ac", "2", "-movflags", "+faststart", "-t", str(END), f"out/preview-{KIND}.mp4"], stdin=subprocess.PIPE)
    for i in range(int(END*FPS)): p.stdin.write(frame(i/FPS).tobytes())
    p.stdin.close(); p.wait(); print("done", p.returncode)
