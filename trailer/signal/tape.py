"""Model analogue playback after the effects and lettering have been recorded."""
from functools import lru_cache
import cv2 as cv
import numpy as np

# Tape sync events. A tear travels up the image, then the capstan catches up.
HITS=[0,30,48,62,81,111,137,146,169,188,200,241,251,307,317,346,357,371,388,406,429,441,451,477,502]
# Raster characters from a 5 by 7 playback display.
GLYPHS={
    'P':[30,17,17,30,16,16,16],'L':[16,16,16,16,16,16,31],
    'A':[14,17,17,31,17,17,17],'Y':[17,17,17,10,4,4,4],
    'S':[15,16,16,14,1,1,30],'>':[16,24,28,30,28,24,16],
    '0':[14,17,19,21,25,17,14],'1':[4,12,4,4,4,4,14],':':[0,4,4,0,4,4,0],
    ' ':[0]*7}
@lru_cache(None)
def raster(txt,unit):
    bitmap=np.array([[(v>>n)&1 for n in range(4,-1,-1)]+[0] for ch in txt for v in GLYPHS[ch]],np.uint8)
    mask=np.hstack(np.split(bitmap,len(txt)))*255
    return cv.resize(mask,(mask.shape[1]*unit,7*unit),interpolation=cv.INTER_NEAREST)
def osd(a,txt,x,y,unit,fade):
    m=raster(txt,unit)
    h,w=m.shape
    s=a[y:y+h,x:x+w]
    gray=cv.cvtColor(m,cv.COLOR_GRAY2BGR)
    shade=cv.GaussianBlur(gray,(0,0),unit*.48)
    s[:]=cv.addWeighted(s,1.,shade,-.37,0)
    s[:]=cv.addWeighted(s,1.,gray,fade*.87,0)

def playback(frame,i,hits=HITS,deck=True):
    size,width=frame.shape[:2]
    rng=np.random.default_rng(53001+i)
    n=960
    cols=round(n*width/size)
    # Process the two fields as a continuous raster. The final raster still has
    # room to resolve the individual scan lines and the narrowest RF dropouts.
    a=cv.resize(frame,(cols,n),interpolation=cv.INTER_AREA if size>n else cv.INTER_LINEAR)
    if deck and i<39:
        v=1. if i<36 else (39-i)/3
        osd(a,'PLAY >',58,61,5,v)
        osd(a,'SP',58,864,4,v)
        osd(a,'0:00:0'+str(i//30),cols-221,864,4,v)
    y,cr,cb=cv.split(cv.cvtColor(a,cv.COLOR_BGR2YCrCb))
    # Luma pre-emphasis, echo, chroma loss and unequal delay of the two carriers.
    def soft(b,k):
        return cv.GaussianBlur(b,(0,0),k,sigmaY=.57,borderType=cv.BORDER_REPLICATE)
    y=cv.addWeighted(soft(y,1.34),1.32,soft(y,4.),-.32,0)
    y=cv.addWeighted(y,.89,np.roll(y,9,axis=1),.11,0)
    y=cv.addWeighted(y,1.043,y,0,4)
    row=np.arange(n,dtype='float32')[:,None]
    jump=i-max(t for t in hits if t<=i)
    surge=(1.,.64,.25,.11)[jump] if jump<=3 else 0.
    if deck and 83<=i<=110:surge*=.36
    cb=soft(np.roll(cb,-4,1),5.6)
    cr=soft(np.roll(cr,6,1),4.7)
    gain=.96+surge*.035
    # Wide sloping bands of weak colour and low-frequency head noise.
    cb=cv.addWeighted(cb,gain,cb,0,128*(1-gain)+2)
    cr=cv.addWeighted(cr,gain,cr,0,128*(1-gain))
    def noise(h,w,level):
        return cv.resize(rng.standard_normal((h,w),dtype=np.float32)*level,(cols,n))
    cb=cv.add(cb,noise(282,81,3.1)+np.float32(2.2*np.sin(row*.031+i*.134)),dtype=cv.CV_8U)
    cr=cv.add(cr,noise(251,95,2.6)+np.float32(1.97*np.cos(row*.028+i*.142)),dtype=cv.CV_8U)
    # Quasi-periodic time-base error plus a localized loss of horizontal lock.
    bar=(.978-(i*.0191)%1.18)*n
    band=np.exp(-((row-bar)/24.)**2)
    tear=(.2+.56*((i-jump)*.146%1)-.118*jump)*n
    loss=surge*np.exp(-((row-tear)/21.)**2)
    wear=np.clip((row-(n-22))/16.,0,1)
    warp=cv.resize(rng.standard_normal((35,1),dtype=np.float32),(1,n),interpolation=cv.INTER_CUBIC)
    drift=(rng.normal(0,.39)+.71*np.sin(i*.134)+.62*warp+.28*np.sin(row*.097+i*.76))
    drift+=rng.standard_normal((n,1),dtype=np.float32)*(.27+2.3*band+5.4*loss+9.6*wear)
    drift+=loss*(24.+13.*np.sin(row*.23))+band*4.2+wear*33.
    drift-=np.exp(-row/8.)*(9.+6.*np.sin(i*.43))
    # Variable black level and groups of dropout streaks. Most stay in the overscan.
    gauss=rng.standard_normal((n,cols),dtype=np.float32)
    grain=gauss*(5.3+4.7*band+12.*loss+31.*wear)+noise(590,339,5.5)
    grain+=rng.standard_normal((n,1),dtype=np.float32)*(1.95+2.4*band+5.*loss+14.*wear)
    grain+=band*6.+loss*9.+wear*10.+np.sin(row*.031-i*.15)*1.31
    for j in range(5+int(21*surge)):
        if j<2: pos=rng.integers(0,n)
        elif j<5:pos=round(bar+rng.normal(0,10))
        else: pos=round(tear+rng.normal(0,12))
        if pos<0 or pos>=n-1:continue
        length=rng.integers(28,269)
        start=rng.integers(-35,cols-39)
        lo=max(start,0);hi=min(cols,start+length)
        if hi<=lo:continue  # The entire streak lies outside the active picture.
        energy=(rng.uniform(52,168)*np.sin(np.pi*(np.arange(lo,hi)-start)/length)*rng.uniform(.24,1,hi-lo))
        grain[pos,lo:hi]+=energy
        grain[pos+1,lo:hi]-=energy*.21
    y=cv.add(y,grain,dtype=cv.CV_8U)
    frame=cv.cvtColor(cv.merge([y,cr,cb]),cv.COLOR_YCrCb2BGR)
    sx=np.arange(cols,dtype='float32')[None,:]+np.float32(drift)
    sy=np.broadcast_to(row+np.float32(.52*np.sin(.25*i)+rng.normal(0,.21)),(n,cols)).copy()
    frame=cv.remap(frame,sx,sy,cv.INTER_LINEAR,borderMode=cv.BORDER_REFLECT_101)
    b,g,r=cv.split(frame)
    b=np.roll(b,-2,axis=1)
    r=np.roll(r,2+round(surge*4),axis=1)
    frame=cv.merge([b,g,r])
    # Head switching at the bottom of the image. A faint displaced copy of the next field.
    end=int(rng.integers(8,16))
    frame[-end:]=cv.addWeighted(frame[-end:],.59,np.roll(frame[:end],int(rng.integers(-87,75)),1),.41,4)
    frame=cv.resize(frame,(width,size),interpolation=cv.INTER_CUBIC if size>=n else cv.INTER_AREA)
    rows=np.arange(size,dtype='float32')[:,None]
    scan=1.+.089*np.cos(rows*(2*np.pi*240/size)+i*.037)+.027*np.sin(rows*(2*np.pi*120/size)-i*.044)
    frame=cv.multiply(frame,cv.resize(cv.merge([scan,scan,scan]),(width,size)),dtype=cv.CV_8U)
    return frame
