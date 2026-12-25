import numpy as np,ctypes as c,espeakng_loader as es
from scipy import signal
from scipy.io import wavfile
from pathlib import Path
D=Path('/tmp/ddmovie')
R=48000
mix=np.zeros((R*55,2))
rng=np.random.default_rng(7)
def tm(n):return np.arange(round(R*n))/R
def filt(x,cut,kind="lowpass"):return signal.sosfilt(signal.butter(3,cut,kind,fs=R,output="sos"),x)
def put(t,x,v=1,p=0):
 i=round(t*R);n=min(len(x),len(mix)-i)
 if n<1:return
 y=x[:n]*v/np.max(abs(x)+1e-6)
 mix[i:i+n]+=y[:,None]*np.sqrt([1-p,1+p])
def fx(t,name,v=.5,p=0,rate=1,dur=9):
 sr,x=wavfile.read('game/assets/audio/'+name+'.wav')
 if x.ndim>1:x=x.mean(1)
 x=signal.resample(x.astype(float),round(len(x)*R/sr/rate))[:round(dur*R)]
 k=min(4200,len(x)//4);x[-k:]*=np.linspace(1,0,k)
 put(t,x,v,p)
def woosh(t,d,v,p=0):
 a=tm(d);put(t,filt(rng.normal(size=len(a)),1800)*np.sin(np.pi*a/d)**2,v,p)
def impact(t,v):
 a=tm(1.6);put(t,np.sin(6.28*(37*a+3*(1-np.exp(-30*a))))*np.exp(-3*a),v)
 woosh(t,.34,v*.8)
def beat(start,num,unit,amp):
 for j in range(num*2):
  t=start+j*unit/2
  f=[43.65,43.65,51.91,41.20,43.65,43.65,46.25,32.70][(j//4)%8]
  a=tm(unit*.49)
  if j%8 not in [3,6]:
   bass=np.tanh(2.7*(np.sin(6.28*f*a)+.52*signal.sawtooth(6.28*f*2.01*a)+.23*signal.sawtooth(6.28*f*3*a)))
   put(t,filt(bass,350+150*(j%5))*np.sin(np.pi*a/a[-1])**.52,amp*(.31 if j%2 else .42))
  if j%2==0 or j%16==13:
   a=tm(.28);put(t,np.sin(6.28*(47*a+2.6*(1-np.exp(-39*a))))*np.exp(-13*a),amp*.9)
  if j%4==2:
   a=tm(.22);put(t,(filt(rng.normal(size=len(a)),7000)+.58*np.sin(6.28*185*a))*np.exp(-18*a),amp*.63,.09)
  a=tm(.11);put(t,filt(rng.normal(size=len(a)),6500,'highpass')*np.exp(-a*(30 if j%2 else 74)),amp*.24,(-1)**j*.4)
  if j%8 in (0,5,7) and start>=25:
   a=tm(.23);y=signal.sawtooth(6.28*a*f*8)+signal.sawtooth(6.28*a*f*8.1)
   put(t,filt(y,1700)*np.exp(-14*a),.13,(-1)**j*.42)
for t in range(0,55,5):fx(t,'ambient_drone',.085,0,1,5.1)
for t in [0,1.4,12,13.4,17.4,37,38.4,40,41.4,51.4]:fx(t,'fan_loop',.095,.28,1,1.55)
for t in [2.93,4.25,11.82,16.81,18.52,24.36,26,31.2,33.25,35.81,43.94,47.18,49.95,50.46,54.36]:impact(t,.74)
for t in [3.92,7.4,9.22,11.5,16.44,18.15,25.58,28.1,31.63,35.53,36.72,43.55,46.83,48.12,49.57,50.2]:woosh(t,.4,.31,-.25)
beat(4.25,20,.375,.79);beat(26,29,.375,.92);beat(44,16,.375,1.)
for s,e in [(4.25,11.6),(26,28.5),(31.9,33.3),(44,47.1),(48.45,49.9)]:
 for j,t in enumerate(np.arange(s,e,.184)):
  fx(t,'step_tile_'+str(1+j%4),.25,(-1)**j*.45,.94+.04*(j%5))
for t in [3.64,5.25,10,10.66,13,14.32,15.55,19.43,21,22.51,23.8,32.08,34.9,41.13,42.15,43.05,48.55,49.06]:
 fx(t,'monster_step',.48,np.sin(t)*.45)
for e in [
(.11,'flashlight_click'),(2.94,'glass_crunch',.9), (3.35,'monster_snarl',.66), (5.81,'monster_roar',.58), (7.74,'step_crouch'),(8.5,'item_clatter',.3), (9.52,'door_creak'),(11.67,'door_close',.9),(12,'locker_clang',.34),(13.4,'monster_breath_rasp',.35,-.38),(15.7,'echolocate_click',.48,.42),(16.82,'monster_roar',.84),(18.42,'door_smash',.81),(19,'breath_hold_in',.19),(20,'monster_chatter',.29),(22,'monster_breath_rasp',.37,.32),(24.32,'pressure_release',.98),(25.1,'monster_snarl',.45),(26.12,'item_clatter',.43),(27.18,'bottle_shatter',1,.58),(29.05,'plank_rip',1),(30.12,'wire_snip',1),(31.1,'generator_on',.82),(32.25,'monster_roar',.74),(33.23,'catch_slam',.88),(34.91,'item_pickup',.75),(35.79,'flare_stun',.85),(37,'keypad_error',.54),(39.89,'step_crouch',.23),(41.22,'item_clatter',.34),(42.65,'monster_chatter',.36,-.46),(43.9,'monster_roar',.94),(47.15,'padlock_open',.92),(47.45,'victory_airlock',.44),(48.43,'monster_snarl',.64),(49.22,'jumpscare_screech',.76,0,1,.79),(50.44,'locker_clang',.5,0,.69),(54.31,'monster_roar',.75)]:
 fx(*e)
for t in [19.6,20.65,21.55,22.28,22.94,23.49,23.86,24.14]:fx(t,'keypad_beep',.16,0,.85+(t-19)*.1,.16)
for t in (19.4,20.83,22.14,23.13,23.94,39.28,40.62,42.27):fx(t,'heartbeat',.32)
for s,d in [(0,2.88),(12,4.7),(19,5.29),(37,6.8),(50.44,2.5)]:
 a=tm(d);put(s,np.sin(6.28*a*(44+1.9*a))*np.sin(3.14*a/d)**.5,.16)
lib=es.load_library()
sr=lib.espeak_Initialize(2,0,es.get_data_path().encode(),0)
samples=[]
@c.CFUNCTYPE(c.c_int,c.POINTER(c.c_short),c.c_int,c.c_void_p)
def cb(p,n,e):
 if p and n:samples.extend(p[:n])
 return 0
lib.espeak_SetSynthCallback(cb)
def voice(t,words,pitch,rate,pan):
 samples.clear()
 lib.espeak_SetVoiceByName(b'en-us')
 lib.espeak_SetParameter(1,rate,0)
 lib.espeak_SetParameter(3,pitch,0)
 lib.espeak_SetParameter(4,76,0)
 lib.espeak_Synth(words.encode(),len(words)+1,0,1,0,1,None,None)
 x=np.array(samples,float);x=x[:np.where(abs(x)>100)[0][-1]+50]
 x=signal.resample(x,round(len(x)*R/sr));x=filt(x,[220,4700],'bandpass')
 x=np.tanh(x/(.17*max(abs(x))))*(.78+.22*np.sin(6.28*69*np.arange(len(x))/R))
 print(t,words,len(x)/R)
 put(t,x,.45,pan);put(t+.047,x,.094,-pan);put(t+.138,x,.05,-pan)
 fx(t-.052,'ui_click',.14,pan,1.6)
for e in [(.47,'Guys.',34,162,0),(1.34,'Be quiet!',34,149,0),(5.58,'Go! Go! Go!',74,212,.3),(9.83,'Wait for me!',35,206,-.3),(14.49,'Is it gone?',67,153,.26),(16.29,'Yeah!',26,160,-.28),(25.49,'Run!',62,186,0),(33.77,'Help!',60,174,.23),(37.94,'Who has the key?',34,154,0),(41.1,'Uh...',75,125,.2),(43.31,'Oh, shit!',64,203,-.2),(53.22,'Guys?',36,124,0)]:voice(*e)
mix[round(43.84*R):44*R]*=.01
mix[50*R:round(50.41*R)]*=.01
mix[-2500:]*=np.linspace(1,0,2500)[:,None]
wavfile.write(str(D/'mix.wav'),R,(np.tanh(mix*1.29)*30500).astype('int16'))
