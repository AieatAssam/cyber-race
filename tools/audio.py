"""Render STRATA / Afterimage. python3 tools/audio.py (numpy only).
Circular note placement and periodic FFT noise prevent discontinuities."""
import wave
from pathlib import Path
import numpy as np

R = 32000
OUT = Path(__file__).with_name('audio_assets')
OUT.mkdir(exist_ok=True)
rng = np.random.default_rng(2062)
tau = 2*np.pi
def time(d): return np.arange(round(d*R))/R
def sine(phase): return np.sin(tau*phase)
def hz(m): return 440*2**((m-69)/12)
def env(t, a=.005, r=.03):
    return np.minimum(1,t/a)*np.minimum(1,(t[-1]-t)/r)
def noise(t,lo,hi):
    w = np.fft.rfft(rng.normal(size=len(t)))
    f = np.fft.rfftfreq(len(t),1/R)
    v = np.fft.irfft(w/np.sqrt((1+(lo/(f+.01))**6)*(1+(f/hi)**6)),n=len(t))
    return v/v.std()
def write(name, v, peak):
    pcm = np.round(v*32767*peak/np.max(np.abs(v))).astype('<i2')
    with wave.open(str(OUT/(name+'.wav')), 'wb') as w:
        w.setnchannels(1 if pcm.ndim==1 else 2)
        w.setsampwidth(2); w.setframerate(R); w.writeframes(pcm.tobytes())

# Motor bank. Integral cycles across 2 seconds at every partial.
t = time(2)
a = 90*t+.013*sine(5*t)
motor = .55*sine(a)+.36*sine(a*2)+.31*sine(181.5*t)+.22*sine(178*t)
motor += .16*sine(4*a+.06*sine(91*t))+.12*sine(7*a)+.08*sine(13*a+.25*sine(a))
write('drive',np.tanh(motor),.39)
write('air',np.stack([noise(t,120,850),noise(t,135,910)],axis=1),.47)
write('road',noise(t,37,134)+.23*noise(t,450,1750)+.29*sine(t*61),.5)
write('scrub',noise(t,760,3150)+.86*sine(670*t+1.6*sine(14*t))+.3*sine(860*t),.48)
write('plasma',noise(t,80,420)+1.65*sine(67*t)+.88*sine(202*t)+.5*sine(403*t),.45)
for name,f,d,peak in [('tick',740,.13,.35),('go',1480,.39,.46),('skill',554,.18,.35),('tier',988,.38,.46)]:
    t=time(d)
    partial = 1.5 if name in ('skill','tier') else 2.
    write(name,(sine(f*t)+.46*sine(f*partial*t))*env(t)*np.exp(-t*2/d),peak)
t=time(.61)
write('impact',env(t,.001)*np.exp(-t*9)*(sine(46*t-5*np.exp(-t*44))+.4*noise(t,60,440)+.4*noise(t,900,8500)*np.exp(-t*32)),.9)
t=time(.74)
write('surge',env(t,.014,.42)*(sine(51*t-4*np.exp(-27*t))+.28*sine(170*t+390*t*t)+.43*noise(t,120,1600)),.68)
t=time(.64)
pitch=288*t-160*t*t
rush=env(t,.19,.36)*np.exp(-32*(t-.22)**2)*(noise(t,70,1480)+.65*sine(pitch)+.25*sine(3*pitch))
write('pass',np.column_stack([rush*(1-t),rush*(t+.48)]),.69)
t=time(2.5)
v=np.zeros_like(t)
for j,m in enumerate([42,49,54,57,61,68,73]):
    u=np.maximum(t-.08*j,0)
    v+=(sine(hz(m)*u)+.5*sine(hz(m)*2.003*u))*np.exp(-2*u)
write('finish',v*env(t),.61)

# F# minor / Dmaj9 / Aadd9 / E6. 160 BPM, 16 bars with a half-time break.
beat=.375
step=beat/4
size=round(64*beat*R)
chords=[(30,54,57,61,68),(26,54,57,61,64),(33,52,57,61,71),(28,52,56,59,66)]
def blank(): return np.zeros((size,2))
def put(track,i,sound,pan=0):
    start=round(step*i*R)
    ids=(start+np.arange(len(sound)))%size
    track[ids]+=sound[:,None]*np.sqrt([1-pan,1+pan])
def delay(track):
    for d,g in [(3,.35),(6,.18),(9,.08)]:
        track+=g*np.roll(track[:,::-1],round(step*d*R),axis=0)
def voice(m,d,attack,decay,brite,release):
    t=time(d)
    f=hz(m)
    y=sum(sine(f*t*j+.01*sine(.95*t))*(brite**(j-1))/j for j in range(1,9))
    return (y+.3*sine(1.005*f*t))*np.exp(-decay*t)*env(t,attack,release)
pad,pulse,lead,dawn=[blank() for _ in range(4)]
for bar in range(16):
    root,*ch=chords[(bar//2)%4]
    start=bar*16
    if bar%2==0:
        for j,m in enumerate(ch):
            put(pad,start,voice(m,3.48,.45,.16,.64,.67),j*.4-.6)
    for j in range(8):
        idx=[0,1,2,3,1,2,0,3][j]
        put(lead,start+2*j,voice(ch[idx]+12,.29,.006,12,.86,.09),.48*sine(j*.375))
    for j in [0,6,10]:
        m=ch[([2,1,3] if bar%2 else [0,2,1])[j//5]]
        put(dawn,start+j,voice(m+12,.73,.01,4,.4,.25),.32*sine(j*.2))
    for j in [0,3,6,8,10,14]:
        note=root+(12 if j==3 else 0)
        put(pulse,start+j,voice(note,.186,.006,3,.95,.034)*.66)
delay(dawn); delay(lead)
duck=1-.54*np.exp(-14*np.remainder(time(24),beat))
write('pad',pad*duck[:,None],.32)
write('lead',lead*duck[:,None],.32)
write('dawn',dawn,.34)

t=time(.33)
kick=1.6*env(t,.001,.12)*sine(51*t-5*np.exp(-36*t))*np.exp(-8*t)
t=time(.25)
snare=env(t,.001,.06)*(.48*noise(t,490,6400)+.56*sine(184*t-1.6*np.exp(-t*86)))*np.exp(-16*t)
for bar in range(16):
    for j in range(16):
        i=bar*16+j
        if j%4==0 and (bar%8!=7 or j<12): put(pulse,i,kick)
        if j in (4,12) or (bar%4==3 and j>=14): put(pulse,i,snare)
        t=time(.13)
        put(pulse,i,noise(t,6900,11600)*env(t,.001)*np.exp(-t*(32 if j%4==2 else 82))*(.16 if j%4==2 else .067),.37*(-1)**j)
write('pulse',np.tanh(.75*pulse),.53)
