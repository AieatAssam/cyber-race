"""Generate mono loops for the race-side PA and emergency escort."""
import math, random, wave, struct
from pathlib import Path
rng=random.Random(62)
for name in ('crowd','siren'):
    with wave.open(str(Path(__file__).parent/'audio_assets'/(name+'.wav')),'wb') as out:
        out.setparams((1,2,22050,0,'NONE','NONE'))
        samples=[]
        tone=0
        for i in range(88200):
            t=i/22050
            tone=.82*tone+.18*rng.uniform(-1,1)
            v=tone*(.7+.2*math.sin(math.pi*t))
            if name=='siren':
                v=.18*math.sin(math.tau*620*t+128*math.sin(math.tau*t))
            samples.append(int(v*27000))
        out.writeframes(struct.pack('<88200h',*samples))
