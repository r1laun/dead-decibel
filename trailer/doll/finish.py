"""Toy 07. 30 fps cue sheet. All pixels are from our two Godot shoots."""
import os, sys, math
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
from functools import lru_cache
import numpy as np
import cv2 as cv
from PIL import Image, ImageDraw, ImageFont

cv.setNumThreads(1)
ROOT = Path(os.environ.get('DD_FRAMES',f'/tmp/dd-doll-{os.getuid()}'))
TEST = bool(os.environ.get("PROOF"))
W = int(os.environ.get('PROOF', '1920'))
C = W * .5
S = W / 1920
U = np.arange(256,dtype=np.float32)
Y = np.arange(W,dtype=np.float32) / W
V = np.square(Y-.5)
VIGNETTE = np.uint8(np.clip(302-533*(V[:,None]+V[None,:]),39,255))
ROW = np.arange(W,dtype=np.float32)
BGR = cv.COLOR_GRAY2BGR

def byte(a):
    return np.clip(a,0,255).astype(np.uint8)
def remap(a,levels,vals):
    return cv.LUT(a,byte(np.interp(U,levels,vals)))
def blend(a,b,f):
    return cv.addWeighted(a,1-f,b,f,0.)
def add(a,b,f):
    return cv.addWeighted(a,1.,b,f,0.)
def grey(a):
    return cv.cvtColor(a,cv.COLOR_BGR2GRAY)
def res(a,w,h=None,how=cv.INTER_LINEAR):
    return cv.resize(a,(w,h or w),interpolation=how)
def soften(a,r):
    if r*S<.48: return a
    factor=max(1,int(r*S/2.6))
    b=res(a,W//factor,how=cv.INTER_AREA) if factor>1 else a
    b=cv.GaussianBlur(b,(0,0),r*S/factor)
    return res(b,W) if factor>1 else b
def halation(a,s,thresh=165):
    b=res(a,W//6,how=cv.INTER_AREA)
    b=remap(b,[0,thresh,255],[0,0,255])
    b=blend(cv.GaussianBlur(b,(0,0),1.9*S),cv.GaussianBlur(b,(0,0),8.4*S),.42)
    return add(a,res(b,W),s)
def transform(a,zoom=1.,x=0.,y=0.,angle=0.,edge=False):
    m=cv.getRotationMatrix2D((C,C),angle,zoom)
    m[0,2]+=x*W
    m[1,2]+=y*W
    return cv.warpAffine(a,m,(W,W),flags=cv.INTER_LINEAR,borderMode=cv.BORDER_REPLICATE if edge else cv.BORDER_CONSTANT)
def crash(a,rate,twist=0.,x=0.,y=0.):
    out=a.copy()
    for j in range(1,8):
        t=j/7
        out=blend(out,transform(a,1.+t*rate,x*t,y*t,twist*t,True),.79/(j+1))
    return out

@lru_cache(8)
def read(i):
    p=ROOT/(('j' if i<171 else 'd')+f'{i:03}.png')
    a=cv.imread(str(p),cv.IMREAD_COLOR if i<171 else cv.IMREAD_GRAYSCALE)
    if a is None: raise RuntimeError(p)
    if W!=a.shape[0]:a=res(a,W,how=cv.INTER_AREA)
    return a

# Use a heavy white slab face with a narrow black keyline, including on the digits.
@lru_cache(8)
def word(s,w,h,small=False):
    path='/System/Library/Fonts/Supplemental/'
    f=ImageFont.truetype(path+('Times New Roman.ttf' if small else 'Rockwell.ttc'),230,index=0 if small else 2)
    l,t,r,b=f.getbbox(s)
    pad=28
    page=Image.new('L',(r-l+pad*2,b-t+pad*2))
    ImageDraw.Draw(page).text((pad-l,pad-t),s,font=f,fill=255,stroke_width=0 if small else 4,stroke_fill=255)
    a=np.asarray(page)
    return res(a,round(w*W*a.shape[1]/(r-l)),round(h*W*a.shape[0]/(b-t)),cv.INTER_AREA)
def text(a,label,w,h,cy,opacity=1.,small=False):
    mask=word(label,w,h,small)
    y=round(cy*W-.5*mask.shape[0]);x=(W-mask.shape[1])//2
    dst=a[y:y+mask.shape[0],x:x+mask.shape[1]]
    rad=max(1,round((1.6 if small else 6.4)*S))
    shadow=cv.dilate(mask,cv.getStructuringElement(cv.MORPH_ELLIPSE,(2*rad+1,)*2))
    shadow=cv.GaussianBlur(np.roll(shadow,rad,axis=0),(0,0),max(.5,rad*.61))
    shadow=cv.LUT(shadow,byte(255.-U*(.54 if small else .86)))
    if a.ndim==3:
        mask=cv.cvtColor(mask,BGR)
        shadow=cv.cvtColor(shadow,BGR)
    dst[:]=blend(dst,cv.add(cv.multiply(dst,shadow,scale=1./255),mask),opacity)

# The colour of the shell passes through a full cycle in 18 frames.
PAL={80:'ae593e',84:'ab3536',90:'b32650',95:'b02769',100:'a22642',
     104:'b15a39',106:'aa1f33',108:'b3247b',110:'863bc9',112:'4778d1',
     114:'39e2ec',116:'4eec9d',118:'91e645',120:'f6ed42',122:'c6843f',
     125:'d59149',130:'dfcc53',133:'d9e85a',137:'a8dc46',141:'88c65c',
     145:'7cb477',149:'8ba38c',150:'9fa9a3'}
anchors=list(PAL)
colors=np.float32([list(bytes.fromhex(k))[::-1] for k in PAL.values()])

def palette(g,i):
    if 73<=i<=77:
        stops=[[0,0,0],[32,5,37],[122,16,79],[172,36,113],[222,248,86],[221,255,116],[255,255,245]]
        if i>74:stops[4]=[115,255,84]
        levels=[0,32,78,126,158,192,252]
    else:
        col=np.array([np.interp(i,anchors,vals) for vals in colors.T])
        stops=[[0,0,0],[10,6,8],col*.43,col*.76,col,col*.78+49,col*.67+98,[255]*3]
        levels=[0,28,54,99,144,176,204,234]
    return cv.merge([remap(g,levels,v) for v in np.transpose(stops)])

def split(a,x,y=0):
    b,g,r=cv.split(a)
    return cv.merge([np.roll(b,(-round(W*y),-round(x*W)),(0,1)),g,np.roll(r,(round(W*y),round(x*W)),(0,1))])
def roll_rows(a,dx):
    coords=np.broadcast_to(ROW+dx[:,None]*W,(W,W)).copy()
    return cv.remap(a,coords,np.broadcast_to(ROW[:,None],(W,W)).copy(),cv.INTER_LINEAR,borderMode=cv.BORDER_REPLICATE)
def slices(a,rng,count,width,slip,history=None):
    for k in range(count):
        start=int(rng.uniform(.12,.82)*W)
        end=min(W,start+max(1,round(W*rng.uniform(.001,width))))
        src=history if history is not None and k%2==0 else a
        a[start:end]=np.roll(src[start:end],round(W*rng.uniform(-slip,slip)),1)
    return a

def jam(a,i,rng):
    # The delayed copy is a previous pose, separated from the current one by a torn dark seam.
    prev=read(max(i-(2 if i<132 else 3),65))
    if 73<=i<78 or 80<=i:
        a=palette(grey(a),i)
        prev=palette(grey(prev),i)
    plus=1. if (i//7)%2 else -1.
    power=1.29 if i<73 else 1.03 if 104<=i<=122 else .69 if i<133 else .95
    shift=.018*power*plus
    delayed=transform(prev,1.,shift,.003*math.sin(i*2.),.61*plus)
    seam=max(1,round(.0033*W))
    matte=cv.dilate(grey(a),np.ones((seam,seam),np.uint8))
    delayed[matte>4]=0
    result=add(a,delayed,.5 if i<73 else .37 if i<130 else .63)
    # Horizontal lag, most noticeable across the eyes, and repeated fields along the contour.
    eyes=round(((.369 if i<130 else .336)+.012*math.sin(i*.31))*W)
    lo,hi=eyes-int(.049*W),eyes+int(.05*W)
    band=a[lo:hi]
    eye_copy=np.roll(band,round((.024+math.sin(i*.59)*.014)*W)*int(plus),1)
    result[lo:hi]=cv.max(result[lo:hi],cv.convertScaleAbs(eye_copy,alpha=.55 if i<128 else .76))
    wave=.002*np.sin(Y*99.+i*2.9)+.0012*np.sin(Y*273.-i*.75)
    dx=wave+np.repeat(rng.normal(0,.0018,W//3+1),3)[:W]
    if 75<=i<=80:
        for k in range(9):
            start=round(W*(.197+.031*k))
            dx[start:start+round(W*.031)]+=rng.uniform(-.046,.046)
        result=slices(result,rng,17,.045,.066,prev)
    elif 103<=i<=124 or i in (69,83,87,92,128,131,139,142,146,149):
        result=slices(result,rng,8,.022,.043,prev)
        dx[eyes:eyes+int(.04*W)]+=.027*plus
    else:
        result=slices(result,rng,3,.014,.016,prev)
    result=roll_rows(result,dx.astype(np.float32)*power)
    if i<78: result=split(result,.0072*plus,.0021*plus)
    elif i in (80,104,111,117,121,137,145): result=split(result,.004*plus)
    if i in (78,79):
        result=cv.blur(result,(max(1,round(W*.033)),1))
    return result

def little(i,rng):
    if i in (0,1,2,3,151):
        return np.zeros((W,W,3),np.uint8)
    pose=i
    if 161<=i<=170:pose=161
    if i in (70,71,83,87,88,96,97,108,109,119,128,129,137,138,146,147):
        pose=i-1 if i%2 else i-2
    a=read(pose)
    if 61<=i<=64:
        flat=grey(read(i-3))
        result=remap(flat,[0,31,99,148,205,248],[255,241,223,245,255,110])
        a=cv.cvtColor(result,BGR)
        if i==64:
            a=cv.merge([remap(flat,[0,142,236],[255,248,211]),remap(flat,[0,94,163,235],[255,199,248,142]),remap(flat,[0,144,217],[255,155,5])])
        a=transform(a,.91+.027*(i-61),.014*math.sin(i*2),.021,edge=True)
        return soften(crash(a,.098,1.6),6.)
    if i<66:
        if i<61:
            a=blend(a,read(i-1),.081 if i not in (15,30,46,60) else .141)
        a=cv.LUT(a,byte(np.interp(U,[0,38,92,161,207,248,255],[0,24,61,117,159,228,255])))
        a=blend(a,cv.cvtColor(grey(a),BGR),.109)
        a=transform(a,.957,.0,-.022)
        if i<61:
            digit='4' if i<15 else '3' if i<30 else '2' if i<46 else '1'
            text(a,'EDIT IN',.247,.037,.831)
            text(a,digit,.064,.041,.904)
            a=halation(a,.24,189)
        if i in (59,60,65):
            a=soften(crash(a,.049 if i==59 else .115,1.1,.011,.012),2.9 if i==59 else 7.)
        if i<12:return cv.convertScaleAbs(a,alpha=((i-3)/8.)**1.48)
    elif i<151:
        a=jam(a,i,rng)
        a=transform(a,.956,.004*math.sin(i*4.39),.023)
        if i==150:
            a=soften(crash(a,.14,-1.41,.0,.018),9.5)
    else:
        base=grey(a)
        a=cv.cvtColor(remap(base,[0,10,27,48,81,132,171,255],[0,2,6,50,179,245,251,255]),BGR)
        a=transform(a,.995 if i<155 else .964,.0,.014)
        if i in (152,155,158,170):
            a=crash(a,.083 if i==170 else .052,.49,.0,-.047 if i==155 else .01)
            a=soften(a,3.7 if i==170 else 2.5)
        a=halation(a,.093)
    if 66<=i<=149:
        # Slight quantisation on the speed changes. Leave the background pure black.
        if i%3==0:a=cv.LUT(a,byte((U//6)*6))
        fuzz=rng.normal(0,4.71,(W,W)).astype(np.int16)
        fuzz[grey(a)<4]=0
        a=cv.add(a,cv.cvtColor((fuzz+128).astype('uint8'),BGR).astype(np.int16)-128,dtype=cv.CV_8U)
    return a

# Seek positions on the music grid. Each entry gives the start of a new take,
# the negative's black and white points, and a falloff in linear frame order.
CUT = {
171:(14,114,[109,94,79,76,68,56,53,45,42,38,31,27,23,19,12]),
186:(23,159,[34,44,45,42,40,34,31,28,23,19,16,10,7,4,2]),
201:(21,145,[81,94,86,84,79,78,76,69,67,64,63,58,56,51,44,27]),
217:(38,158,[53,51,46,45,39,35,32,26,22,17,13,10,7,3,1]),
232:(39,219,[38,40,39,36,34,30,25,21,16,13,10,8,5,3,1,0]),
248:(45,193,[65,73,77,76,74,73,66,61,58,54,50,39,29,16,0]),
263:(17,122,[45,46,44,43,42,39,34,28,26,24,19,17,13,10,6]),
278:(45,180,[122,112,109,101,87,76,66,51,36,23,18,12,8,4,2,1]),
294:(24,116,[107,97,96,91,90,88,87,80,77,71,69,65,60,58,41]),
309:(49,219,[43,41,42,36,34,32,29,24,23,20,16,14,12,9,5]),
324:(70,203,[84,162,148,141,127,117,102,93,86,75,66,59,53,48,43,41]),
340:(46,189,[153,87,74,62,53,48,39,33,27,22,18,14,10,6,3]),
355:(54,209,[60,75,64,58,53,49,45,41,36,32,26,23,17,14,9]),
370:(14,135,[8,8,8,8,8,9,10,10,10,10,11,11,11,11,11,11]),
386:(53,182,[23,27,31,35,37,40,39,36,32]),
395:(21,148,[54,56,51,44,39,34]),
401:(81,228,[82,75,68,62,57,54,49,35]),
409:(46,212,[43,41,36,31,27,23,21,19,18,16,11])
}
REPEAT={395:186,401:324,409:309}
HOLD=[
    [0,1,2,3,3,5,5,7,8,7,10,11,11,13,14,15],
    [0,1,1,3,4,4,6,7,7,9,9,11,12,12,14,15],
    [0,1,2,3,4,4,4,7,8,8,10,11,11,13,14,15]]
def burst(a,rng,level):
    # Density-dependent print grain instead of a grey haze over the blacks.
    n=max(96,int(W*.685))
    noise=rng.standard_normal((n,n),dtype=np.float32)
    noise=res(noise,W)
    noise+=rng.standard_normal((W,1),dtype=np.float32)*.24
    gain=cv.LUT(a,(level*(2.8+np.sqrt(U)*.96)).astype(np.float32))
    return cv.add(a,noise*gain,dtype=cv.CV_8U)

def horror(i,rng):
    k=max(j for j in CUT if j<=i)
    black,white,curve=CUT[k]
    j=i-k
    start=REPEAT.get(k,k)
    u=j/(len(curve)-1)
    f=HOLD[k%3][j]
    if k>=395:f=int(round(u*14))
    if k==386:f=j
    if k==370:f=[0,1,1,1,4,4,6,6,8,9,9,9,12,13,13,15][j]
    raw=read(start+f)
    hit=1.-min(1.,j/3.)
    rt=.87 if k==370 else 1.
    zoom=rt*(1.047+.123*hit**2+.084*u+.014*math.sin(j*.86))
    vel=.76 if k in (217,232,263,370) else 1.
    side=-1 if k%2 else 1
    dx=vel*(.013*math.sin(f*1.6+k)+.021*hit*side)
    dy=vel*(.009*math.cos(f*1.21+k)-.011*hit)
    tilt=vel*(side*hit*4.1+1.03*math.sin(f*1.31+k))
    if k==370:
        zoom=1.12+.072*u
        dx*=.35
        dy*=.54
        tilt*=.36
    if k in (171,324,340,401):dy+=.023+.106*(zoom-1.)
    if k==294:dy-=.042
    if k==386:zoom=1.071+.028*u
    if k==201:dx+=.036
    if k in (186,309,395,409):
        dx+=.024
        dy+=.028
    a=transform(raw,zoom,dx,dy,tilt,True)
    a=remap(a,[0,black,black+(white-black)*.19,black+(white-black)*.63,white,255],[0,1,22,174,247,255])
    a=cv.multiply(a,VIGNETTE,scale=1/255.)
    # Vary exposure on the kick and shutter down at the tail, while retaining glints.
    avg=cv.mean(a)[0]
    target=curve[j]
    fac=target/max(1,avg)
    gamma=np.clip(fac**(-.65) if fac else 3.9,.51,3.9)
    shaped=(U/255.)**gamma*255.
    a=cv.LUT(a,byte(shaped))
    fac=target/max(1,cv.mean(a)[0])
    a=cv.LUT(a,byte(U*min(2.15,fac)))
    if k!=370:
        flare=max(0.,target-cv.mean(a)[0])
        if flare>3.:
            a=cv.add(a,min(74.,flare*1.1))
    if j in (2,7,11) and k!=370:
        d=math.sin(1.7*k)*.016
        a=add(a,transform(a,1.021,d,.006,-d*60,True),.124)
    if i in (173,185,187,193,202,207,215,221,236,249,255,266,271,278,282,286,296,300,305,312,325,333,341,345,357,361,373,381,388,393,397,402,410,414):
        a=slices(a,rng,6 if k!=370 else 3,.037,.042 if j else .068)
    # Brief loss of horizontal lock. The camera otherwise keeps moving while the pose hangs.
    if i in (188,206,218,233,252,268,280,302,311,331,344,358,390,397,403,412):
        offset=side*(np.sin(ROW*.075/S)*.0013+np.where(np.abs(Y-.43)<.032,.033,.0))
        a=roll_rows(a,offset.astype(np.float32))
    if j<3 and k not in (370,386):
        v=hit*(.49 if k>=395 else 1.)
        a=crash(a,v*(.166 if j==0 else .09),side*3.65*v,.013*side*v,.013*v)
        a=soften(a,6.6*v*v)
    elif j==5 and k in (171,186,248,294,324):
        a=crash(a,.072,.44,-.005,.0)
    else:
        a=soften(a,1.04)
    a=halation(a,.178+.236*hit,152)
    if i in (171,278,325,340):
        a=blend(a,np.full_like(a,255),{171:.091,278:.14,325:.083,340:.24}[i])
    if target:
        a=burst(a,rng,1.18 if k!=370 else .71)
    if target>=4 or k==370:
        text(a,'Dead Decibel',.137,.015,.944,.281 if k!=370 else .176,True)
    return cv.cvtColor(a,BGR)

def cut(i):
    rng=np.random.default_rng(i+818)
    return little(i,rng) if i<171 else horror(i,rng)

if __name__=='__main__':
    end=int(os.environ.get("END_FRAME",420))
    with ThreadPoolExecutor(3) as pool:
        for n in range(0,end,9):
            if n%45==0:print('Composite',n,file=sys.stderr,flush=True)
            for no,frame in enumerate(pool.map(cut,range(n,min(end,n+9))),n):
                if TEST:cv.imwrite(str(ROOT/f'v{no:03}.png'),frame)
                else:sys.stdout.buffer.write(frame.tobytes())
