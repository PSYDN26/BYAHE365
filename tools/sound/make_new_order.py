import sys
import wave

import numpy as np
R=32000
w=wave.open(sys.argv[1]); v=np.frombuffer(w.readframes(w.getnframes()),np.int16).astype(float)/32768
idx=np.where(abs(v)>0.01)[0]; v=v[idx[0]:idx[-1]]
def tone(f,d):
    t=np.arange(int(R*d))/R; s=np.sin(2*np.pi*f*t)+.35*np.sin(4*np.pi*f*t)+.15*np.sin(6*np.pi*f*t)
    e=np.minimum(1,np.minimum(t/.008,(d-t)/.03)); return s*e/1.5
gap=lambda d:np.zeros(int(R*d))
beep=np.concatenate([tone(988,.14),gap(.05),tone(1319,.26)])
# compress + normalise the voice so it is clear on small speakers
v=np.tanh(v/np.max(abs(v))*2.2); v=v/np.max(abs(v))
o=np.concatenate([beep*.75,gap(.12),v*.95,gap(.12),beep*.75,gap(.05)])
w=wave.open(sys.argv[2],'wb'); w.setparams((1,2,R,0,'NONE','')); w.writeframes((o*32000).astype(np.int16).tobytes()); w.close()
