"""Editorial timings are indices of the supplied 30fps soundtrack reference."""
import sys
import math
import concurrent.futures
from functools import lru_cache
import cv2 as cv
import numpy as np
from PIL import Image,ImageDraw,ImageFilter
from intro import D,W,H,ROOT,font,caption
sys.path.insert(0,str(ROOT/"trailer"/"signal"))
from tape import playback,osd

cv.setNumThreads(1)
def chromaglow(im,color,rad,alpha):
    halo=Image.new('RGBA',im.size,color)
    mask=im.getchannel('A').filter(ImageFilter.GaussianBlur(rad))
    halo.putalpha(mask.point(lambda x:min(255,int(x*alpha))))
    return Image.alpha_composite(halo,im)
def shadow(im,radius=13,amount=1.25):
    return chromaglow(im,(0,0,0),radius,amount)
def layer_array(im,cy=960):
    box=im.getbbox()
    arr=np.asarray(im.crop(box))
    x=box[0];y=cy-im.height//2+box[1]
    return (x,y,cv.cvtColor(arr[:,:,:3],cv.COLOR_RGB2BGR),np.ascontiguousarray(arr[:,:,3]))

def signature():
    # One fixed, softly outlined wordmark throughout the Dead Decibel footage.
    f=font(ROOT/'game/assets/fonts/Oswald-Variable.ttf',42)
    f.set_variation_by_axes([540])
    im=Image.new('RGBA',(W,154))
    letters='DEAD DECIBEL'
    step=6
    runs=[f.getlength(c)+step for c in letters]
    left=(W-sum(runs)+step)/2
    dr=ImageDraw.Draw(im)
    for c,advance in zip(letters,runs):
        dr.text((left,77),c,font=f,anchor='lm',fill=(255,255,255,145),
                stroke_width=2,stroke_fill=(6,5,9,94))
        left+=advance
    return layer_array(shadow(im,5,1.8),cy=1760)

HEADLINE=layer_array(caption('Третья игра','R1laun Games:'),cy=1062)
SIGNATURE=signature()

def composite(a,layer):
    x,y,txt,m=layer
    q=a[y:y+m.shape[0],x:x+m.shape[1]]
    mask=cv.cvtColor(m,cv.COLOR_GRAY2BGR)
    q[:]=cv.add(cv.multiply(q,255-mask,scale=1/255.),cv.multiply(txt,mask,scale=1/255.))

# Reel timing. Preserve the reference audio grid, including the fading final drums.
HITS=(0,16,31,48,63,77,92,96,123,139,148,154,157,171,187,202,217,232,248,263,279,294,310,325,340,354,363,371,386,400)
OPENING=layer_array(caption('Первые две игры','R1laun Games'),cy=1175)

def plate(i):
    a=cv.imread(str(D/f'{"i" if i<156 else "d"}{i:03d}.png'))
    if a is None:raise RuntimeError(f'Missing source frame {i}')
    return a

def smooth(start,end,x):
    u=min(1.,max(0.,(x-start)/(end-start)))
    return u*u*(3.-2.*u)

def ramp(colours,knots=(0,14,40,79,126,180,226,255)):
    rgb=np.float32([list(bytes.fromhex(c))[::-1] for c in colours.split()])
    return np.uint8(np.stack([np.interp(np.arange(256),knots,ch) for ch in rgb.T],1)).reshape(256,1,3)
# Cold, almost monochrome fluorescent lights, intermittent emergency bulbs.
STEEL=ramp('010205 05090e 11212a 23444c 557477 92a8a1 c4d5c4 f5fff0')
SICK=ramp('010201 070b07 18231a 354638 606f4b a4aa79 dfdeb1 fffff0')
GATE=ramp('020206 090a0f 171c24 273746 4f6471 8da6a8 d8dace ffffff')
CCTV=ramp('000201 020b07 0c1f18 1e4739 427965 80aa88 c3deb3 f3ffe2')
FLESH=ramp('010002 0d0306 270709 711008 9e2918 ba4930 e29773 ffe9bd')
ASH=ramp('010105 060610 10131f 2c3742 647170 9a9e94 cfccb2 f4faec')
def tonemap(a,r,colour=.0):
    g=cv.cvtColor(cv.cvtColor(a,cv.COLOR_BGR2GRAY),cv.COLOR_GRAY2BGR)
    coded=cv.LUT(g,r)
    if not colour:return coded
    sat=cv.addWeighted(a,colour,g,-colour,128.)
    return cv.addWeighted(coded,1.,sat,1.,-128.)
def gain(a,s):
    return cv.addWeighted(a,s,a,0,0)
def halation(a,amt=.5,k=6,ceil=148):
    small=cv.resize(a,(W//5,H//5),interpolation=cv.INTER_AREA)
    glow=cv.GaussianBlur(cv.subtract(small,(ceil,)*3),(0,0),k)
    return cv.addWeighted(a,1.,cv.resize(glow,(W,H)),amt,0)
def phosphor(a,strength):
    sm=cv.resize(a,(W//4,H//4),interpolation=cv.INTER_AREA)
    mask=cv.inRange(sm,(206,210,205),(255,255,255))
    mask[int(.5*len(mask)):]=0
    cloud=cv.GaussianBlur(mask,(0,0),13.)
    core=cv.GaussianBlur(mask,(0,0),3.)
    ag=cv.addWeighted(core,.68,cloud,1.72,0)
    return cv.addWeighted(a,1.,cv.resize(cv.merge([ag,ag,gain(ag,.66)]),(W,H)),strength,0)

@lru_cache(12)
def corners(level,shift=0.):
    y,x=np.mgrid[-1:1:384j,-1:1:288j].astype('float32')
    r2=(x*.95)**2+(y-shift)**2
    m=np.uint8(255*np.clip(1.-level*np.power(r2*.73,1.28),.055,1.))
    return cv.cvtColor(cv.resize(m,(W,H)),cv.COLOR_GRAY2BGR)
def falloff(a,level,shift=0.):
    return cv.multiply(a,corners(level,shift),scale=1/255.)
def exposure(a,i,pulses):
    check=1.
    for n,rate,depth in pulses:
        check*=1.-depth*math.exp(-((i-n)/rate)**2)
    return gain(a,check)
def boot(i):
    a=plate(i)
    if i<96:
        u=smooth(6,92,i)
        grey=cv.cvtColor(cv.cvtColor(a,cv.COLOR_BGR2GRAY),cv.COLOR_GRAY2BGR)
        old=cv.LUT(grey,ASH if i<48 else STEEL)
        a=cv.addWeighted(old,.23+.63*u,a,.77-.63*u,0.)
        a=gain(falloff(a,.39),.93-.066*u)
        if i in (31,32,77,78,92,93):
            # A few bands of an old recording survive under the first games.
            ghost=tonemap(plate(332),STEEL,.1)
            z={31:233,32:587,77:209,78:490,92:248,93:120}[i]
            box=np.s_[z:z+423]
            u=.31 if i<48 else .61
            a[box]=cv.addWeighted(a[box],1.-u,ghost[box],u,0.)
        a=exposure(a,i,[(47,1.,.48),(77,1.1,.31),(94,1.4,.54)])
        if i<38:
            k=1.-smooth(34,38,i)
            osd(a,'PLAY >',61,73,6,k)
            osd(a,'SP',70,1800,6,k)
            osd(a,'0:00:0'+str(i//30),W-354,1800,6,k)
    else:
        # Leave the review intact as the image behind it decays.
        a=tonemap(a,STEEL,.14)
        fade=smooth(103,148,i)
        if fade:
            width=round(.8*(928 if i<125 else 1000 if i==125 else 1152 if i<141 else 1270 if i==141 else 1406))
            h=round(width*561/1400)
            ys=round(926-h/2)
            xs=round((W-width)/2)
            roi=np.s_[ys:ys+h,xs:xs+width]
            text=a[roi].copy()
            face=tonemap(plate(322 if i<139 else 333),STEEL)
            face=phosphor(face,1.32)
            # Heretofore invisible socket comes up above the paper.
            face=cv.warpAffine(face,np.float32([[1.,0.,0.],[0.,1.,-122.]]),(W,H))
            a=cv.addWeighted(a,.86-.79*fade,face,fade*.89,0)
            a[roi]=gain(text,.96-.12*fade)
        a=falloff(a,.44)
        a=exposure(a,i,[(123,1.,.45),(140,1.3,.39),(154.6,1.04,.96)])
    return a

def horror(i):
    if i==156:
        a=np.full((H,W,3),(233,250,240),np.uint8)
        return falloff(a,.25)
    if i>=341 and i<355:
        # False finish. The persistence of the lit lens falls away into noise.
        return gain(tonemap(plate(340),STEEL),.24*math.exp(-(i-341)*.58))
    if i>=371:
        if i<=377:
            return gain(tonemap(plate(370),FLESH),.39*math.exp(-(i-371)*.55))
        if 386<=i<=389:
            a=tonemap(plate(367),ASH)
            a=cv.flip(a,1)
            return gain(a,[.078,.43,.23,.096][i-386])
        return np.zeros((H,W,3),np.uint8)
    a=plate(i)
    if i<188:
        a=tonemap(a,ASH,.69)
        a=exposure(a,i,[(162,1.4,.53),(171,1.12,.96),(184,.93,.44),(187,.88,.67)])
        a=falloff(a,.71,-.12)
        a=halation(a,.74,8,104)
    elif i<218:
        a=tonemap(a,STEEL,.125)
        a=phosphor(a,1.08)
        a=falloff(a,.74,-.226)
        a=exposure(a,i,[(200,1.75,.73),(217,.8,.87)])
    elif i<249:
        a=tonemap(a,SICK,.066)
        a=halation(a,.65,8,121)
        a=falloff(a,.81,-.235)
        a=exposure(a,i,[(226.7,1.44,.92),(232,.8,.78),(241,1.3,.53),(248,1.2,.89)])
    elif i<280:
        a=tonemap(a,GATE,.54)
        a=phosphor(a,1.31)
        a=falloff(a,.8 if i<264 else .63,-.18)
        a=exposure(a,i,[(263,1.02,.76),(278.8,.98,.48)])
    elif i<311:
        a=tonemap(a,CCTV)
        if i>=295:
            # Lift the very small reflection in the lens above the seat.
            patch=a[120:725,510:1150]
            m=cv.inRange(patch,(160,190,170),(255,255,255))
            cloud=cv.GaussianBlur(cv.dilate(m,np.ones((7,7),np.uint8)),(0,0),14)
            patch[:]=cv.addWeighted(patch,1.12,cv.merge([cloud,cloud,gain(cloud,.45)]),1.74,0)
        a=halation(a,.47,8,130)
        a=falloff(a,.68)
        a=exposure(a,i,[(294,1.05,.97),(305,.85,.42),(310,.91,.49)])
    elif i<341:
        a=tonemap(a,STEEL,.29)
        if i>=326:
            a=phosphor(a,.72+1.11*math.exp(-(i-326)/3.))
        a=falloff(a,.59,-.206)
        a=exposure(a,i,[(323.91,1.24,.92),(340,.87,.97)])
    else:
        # Tape clipping and shallow push toward the exposed rings of teeth.
        a=tonemap(a,FLESH,.28)
        a=falloff(a,.73,-.171)
        a=halation(a,.77,6,137)
        if i in [355,356,362,363]:
            a=cv.addWeighted(a,.6,tonemap(plate(i),ASH),.71,0)
    return a

def cut(i):
    if i>=406:return np.zeros((H,W,3),np.uint8)
    a=boot(i) if i<156 else horror(i)
    # False-locked vertical hold on a few hard edits; never move the burnt-in captions.
    if i in (48,123,154,187,294,340,354,355,363,386):
        off={48:.038,123:-.094,154:.242,187:-.104,294:.18,340:-.31,354:.46,355:-.08,363:.051,386:-.15}[i]
        a=np.roll(a,round(H*off),0)
    if 157<=i<184:
        k=1.-smooth(179,184,i)
        osd(a,'PLAY >',70,91,7,k)
    a=playback(a,i,hits=HITS,deck=False)
    if i<96:
        composite(a,OPENING)
    elif 157<=i<401:
        composite(a,HEADLINE)
        composite(a,SIGNATURE)
    if i>=372:a=gain(a,1.-smooth(372,401,i))
    return a

if __name__=='__main__':
    if len(sys.argv)>1:
        for n in map(int,sys.argv[1:]):
            cv.imwrite(str(D/f'v{n:03d}.png'),cut(n),[cv.IMWRITE_PNG_COMPRESSION,1])
    else:
        with concurrent.futures.ThreadPoolExecutor(3) as pool:
            for n in range(0,429,15):
                for a in pool.map(cut,range(n,min(429,n+15))):
                    sys.stdout.buffer.write(a.tobytes())
                if n%60==0:print('Frame',n,file=sys.stderr)
