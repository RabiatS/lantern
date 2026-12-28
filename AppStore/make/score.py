"""A quiet score, made from sines: warm chords, a glass note where something lands."""
import numpy as np, soundfile as sf
R = 48000; N = int(25*R); mix = np.zeros((N+R*4, 2)); rng = np.random.default_rng(3)
def hz(n): k = {"C": -9, "D": -7, "E": -5, "F": -4, "G": -2, "A": 0, "B": 2}[n[0]]+(1 if "#" in n else 0); return 440*2**((k+12*(int(n[-1])-4))/12)
def put(x, t, g, pan=0.):
    i = int(t*R); x = x[:max(0, len(mix)-i)]; mix[i:i+len(x), 0] += x*g*np.sqrt((1-pan)/2); mix[i:i+len(x), 1] += x*g*np.sqrt((1+pan)/2)
def chord(notes, a, b, g=.05):
    n = int((b-a+2.2)*R); t = np.arange(n)/R; env = np.clip(t/1.1, 0, 1)**1.5*np.clip((b-a+2.2-t)/2.2, 0, 1)**1.5
    for i, m in enumerate(notes):
        for d, p in ((-.9, -.5), (.9, .5)):
            f = hz(m)*2**(d*3/1200); x = sum(np.sin(2*np.pi*f*h*t+rng.random()*6.28)*.5**(h-1)/h for h in (1, 2, 3))*(1+.12*np.sin(2*np.pi*.17*t+i)); put(x*env, a, g, p)
def glass(m, t, g=.1, pan=0.):
    u = np.arange(int(2.6*R))/R; f = hz(m); put((np.sin(2*np.pi*f*u)+.35*np.sin(2*np.pi*f*2.76*u)*np.exp(-u*5)+.15*np.sin(2*np.pi*f*5.4*u)*np.exp(-u*11))*np.exp(-u*2.1)*np.clip(u/.004, 0, 1), t, g, pan)
def tick(t, g=.02):
    u = np.arange(int(.035*R))/R; put(rng.standard_normal(len(u))*np.exp(-u*190), t, g, rng.uniform(-.2, .2))
chord(["A2", "E3", "A3", "C#4"], .2, 4); chord(["F#2", "C#3", "A3", "E4"], 4, 7.6); chord(["D2", "A2", "F#3", "C#4"], 7.6, 11)
chord(["E2", "B2", "G#3", "B3"], 11, 14.3); chord(["F#2", "C#3", "A3", "C#4"], 14.3, 17.1); chord(["D2", "A2", "F#3", "E4"], 17.1, 19.9); chord(["E2", "B2", "A3", "B3"], 19.9, 22.2); chord(["A2", "E3", "A3", "C#4", "E4"], 22.2, 23.4, .055)
for i, m in enumerate(("E5", "A5", "C#6")): glass(m, .8+.28*i, .075, (-.4, .4, 0)[i])
for i in range(36): tick(4.05+.037*i+rng.uniform(0, .01))
glass("B5", 5.9, .07)
for t, m in ((11.85, "E5"), (13.4, "G#5"), (14.6, "C#6"), (17.4, "F#5"), (20.2, "B5"), (22.4, "A5"), (22.7, "E6")): glass(m, t, .07, rng.uniform(-.4, .4))
wet = mix.copy()
for d, g in ((.083, .35), (.131, .3), (.197, .25), (.311, .18), (.443, .12)):
    k = int(d*R); wet[k:] += mix[:-k, ::-1]*g
wet = wet[:N]; e = np.ones(N); e[-int(1.2*R):] = np.linspace(1, 0, int(1.2*R))**1.5; wet *= e[:, None]
wet *= .32/np.abs(wet).max()*1.6; print("peak", np.abs(wet).max()); sf.write("out/score.wav", wet, R, subtype="PCM_24")
