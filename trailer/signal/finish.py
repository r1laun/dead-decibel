"""Composite the tracked CRT, prop markings, dialogue and optical effects.
No picture frames from the reference are used.
"""
import os, sys, math, concurrent.futures
from functools import lru_cache
from pathlib import Path
import cv2 as cv
import numpy as np
from PIL import Image,ImageDraw,ImageFont
from tape import playback

D=Path(os.environ.get('DD_FRAMES',f'/tmp/dd-signal-{os.getuid()}'))
PROOF=os.environ.get('PROOF')=='1'
P='p' if PROOF else 'd'
W=540 if PROOF else 1920
F=Path(__file__).resolve().parents[2]/'game/assets/fonts'
cv.setNumThreads(1)
def get_tracks():
    lines=(D/(P+'.csv')).read_text().splitlines()
    return {int(fields[0]):np.float32(fields[1:]).reshape(-1,2)*W for fields in (line.split(',') for line in lines)}
tracks=get_tracks()
def mono(pt):
    return ImageFont.truetype(str(F/'IBMPlexMono-SemiBold.ttf'),pt)
def oswald(pt):
    face=ImageFont.truetype(str(F/'Oswald-Variable.ttf'),pt)
    face.set_variation_by_axes([680])
    return face

def placard():
    size=(900,712)
    im=Image.new('RGB',size,(176,145,102))
    dr=ImageDraw.Draw(im)
    dr.rectangle((11,10,889,702),outline=(23,17,13),width=16)
    dr.rectangle((21,22,877,246),fill=(30,20,15))
    dr.rounded_rectangle((43,28,857,239),radius=109,fill=(142,13,3),outline=(186,147,99),width=7)
    dr.text((450,142),'ОПАСНО',font=oswald(188),fill=(227,190,141),anchor='mm')
    for y,title,pt in [(324,'СЛУХАЧ-07',129),(462,'СОБЛЮДАТЬ',135),(601,'ТИШИНУ',140)]:
        dr.text((450,y),title,font=oswald(pt),fill=(24,15,10),anchor='mm')
    for x in [48,852]:
        for y in [49,662]:
            dr.ellipse((x-10,y-10,x+10,y+10),fill=(52,36,21))
            dr.line((x-6,y+5,x+6,y-5),fill=(156,107,71),width=3)
    rng=np.random.default_rng(120)
    for _ in range(1600):
        x,y=rng.integers([900,712])
        dr.line((x,y,x+rng.integers(1,14),y+2),fill=(104,79,52),width=int(rng.choice([1,2,3])))
    pat=np.asarray(im).astype('float32')
    grime=cv.resize(rng.normal(0,.071,(18,23)).astype('float32'),size,interpolation=cv.INTER_CUBIC)
    grime+=cv.resize(rng.normal(0,.051,(108,137)).astype('float32'),size)
    grime+=rng.normal(0,.052,grime.shape).astype('float32')
    shade=np.linspace(.67,.9,712)[:,None]
    return cv.cvtColor(np.uint8(np.clip(pat*(grime+shade)[:,:,None],0,255)),cv.COLOR_RGB2BGR)
SIGN=placard()

def tube(i):
    # Individual frames of phosphor snow with a rolling dark band.
    rng=np.random.default_rng(701+i)
    word='' if i<88 or i>=105 else 'Я' if i<92 else 'СЛЫШУ' if i<96 else 'КАЖДЫЙ' if i<101 else 'ШАГ'
    h,w=288,384
    y,x=np.mgrid[:h,:w].astype('float32')
    mask=Image.new('L',(w,h))
    if word:
        face=mono(min(109,int(552/len(word))))
        a,b,r,d=face.getbbox(word)
        ImageDraw.Draw(mask).text(((w-r-a)/2,(h-d-b)/2),word,font=face,fill=255,stroke_width=2)
    typ=cv.resize(cv.resize(np.array(mask),(130,98),interpolation=cv.INTER_AREA),(w,h),interpolation=cv.INTER_NEAREST)
    shift=(rng.normal(0,.9,(h,1))+np.sin(y*.22+i*.57)*1.42).astype('float32')
    typ=cv.remap(typ,x+shift,y,cv.INTER_LINEAR,borderMode=cv.BORDER_REPLICATE)
    noise=cv.resize(rng.normal(0,26,(64,84)).astype('float32'),(w,h))
    noise+=rng.normal(0,13,(h,w))
    snow=(157+noise+np.sin(y*1.87)*10.-22*np.exp(-((y-i*23%344)/13)**2))
    snow*=np.clip(1.03-.185*((x/192-1)**4+(y/144-1)**4),.55,1.)
    snow*=1.-.91*(typ/255.)
    return np.uint8(np.clip(cv.merge([snow*.96,snow*1.06,snow*.51]),0,238))
def insert(frame,tile,xy):
    h,w=tile.shape[:2]
    x0,y0=np.maximum(np.floor(xy.min(0)-3),0).astype(int)
    x1,y1=np.minimum(np.ceil(xy.max(0)+3),W).astype(int)
    if x1<=x0 or y1<=y0:return
    to=xy-np.float32([x0,y0])
    mat=cv.getPerspectiveTransform(np.float32([[0,0],[w-1,0],[w-1,h-1],[0,h-1]]),to)
    roi=frame[y0:y1,x0:x1]
    patch=cv.warpPerspective(tile,mat,(x1-x0,y1-y0),borderMode=cv.BORDER_REPLICATE)
    m=np.zeros(roi.shape[:2],np.uint8)
    cv.fillConvexPoly(m,np.int32(to.round()),255,lineType=cv.LINE_AA)
    cv.copyTo(patch,m,roi)

def trim(a,points,i):
    if 347<=i<358:points=cv.convexHull(points).reshape(-1,2)
    pts=np.int32(points.round())
    for color,scale in [((18,16,10),.0072),((218,231,230),.0037)]:
        cv.polylines(a,[pts],True,color,max(1,round(W*scale)),cv.LINE_AA)

def dialogue(a,i):
    # Brief in-world dialogue panels, timed to the two original conversations.
    first=i<241
    y=round(W*(.752 if first else .623))
    h=round(W*(.248 if first else .203))
    band=a[y:y+h]
    if first:
        band[:]=cv.addWeighted(band,.17,np.full_like(band,(27,47,34)),.84,0.)
        text="Он слепой. Просто не шуми."
        text=text[:max(0,round((i-204)*1.07))]
        face=ImageFont.truetype(str(F/'IBMPlexSans-Regular.ttf'),round(W*.053))
        im=Image.new('RGBA',(W,h))
        d=ImageDraw.Draw(im)
        d.text((.036*W,h*.62),text,font=face,anchor='lm',fill=(159,192,177,255),stroke_width=max(1,W//670),stroke_fill=(10,20,17,255))
    else:
        band[:]=cv.addWeighted(band,.28,np.full_like(band,(12,58,30)),.75,0.)
        face=ImageFont.truetype(str(F/'IBMPlexSans-Regular.ttf'),round(W*.038))
        im=Image.new('RGBA',(W,h))
        d=ImageDraw.Draw(im)
        d.rectangle((W*.78,0,W,h),fill=(8,31,10,141))
        d.text((.031*W,h*.47),'Ты выключил кулер?',font=face,anchor='lm',fill=(166,201,166,255))
        d.text((.88*W,h*.47),'Да.',font=face,anchor='mm',fill=(166,201,166,255))
        d.polygon([(.8*W,h*.47),(.814*W,h*.43),(.814*W,h*.51)],fill=(185,221,194,255))
    band[:]=cv.cvtColor(np.asarray(Image.alpha_composite(Image.fromarray(cv.cvtColor(band,cv.COLOR_BGR2RGBA)),im)),cv.COLOR_RGBA2BGR)

@lru_cache(None)
def lut(r,g,b,gamma,base):
    x=np.arange(256,dtype='float32')/255.
    return np.clip((x**gamma*255)[:,None]*np.float32([[b,g,r]])+np.float32([[base*.51,base,base*.93]]),0,255).astype('uint8').reshape(256,1,3)
def grade(a,i):
    def colour(r,g,b,gamma=1.,base=3.,sat=.89):
        gray=cv.cvtColor(a,cv.COLOR_BGR2GRAY)
        flat=cv.addWeighted(a,sat,cv.cvtColor(gray,cv.COLOR_GRAY2BGR),1-sat,0)
        return cv.LUT(flat,lut(r,g,b,gamma,base))
    if i<83 or i>=478:
        if i in (30,31,40,41,43,44,48,49,55,62,68,69,81,82):
            return colour(.92,1.,.88,.89,5)
        if i>=504:return colour(.63,.72,.81,1.09,3.)
        if i>=478:return colour(.43,.55,.57,1.28,3.1)
        if i<48:return colour(.48,.59,.55,1.33,4)
        return colour(.52,.59,.61,1.22,3)
    if i<112:return colour(.54,.69,.82,1.33,4)
    if i<118:return colour(.43,.52,.45,1.24,3.)
    if i<138 or 147<=i<189:return colour(.55,.73,.91,.94,5.,.68)
    if i<147:return colour(.65,.67,.64,1.2,1.)
    if i<201 or 241<=i<252:
        if i in [199,200]:return colour(1.07,1.17,.78,.85,9.)
        return colour(.63,.72,.57,1.06,6.)
    if i<241:return colour(.89,.99,.86,.97,3.4,.77)
    if i<308:return colour(.74,.87,.48,1.,10.5,.97)
    if i<318:return colour(.99,1.19,.69,.86,8.)
    if i<347:return colour(.65,.72,.56,1.07,7.)
    if i<358:return colour(.39,.41,.43,1.06,5.,.88)
    if i<389:
        if i<377:return colour(.75,.91,.72,.95,5.5,.83)
        return colour(.44,.49,.51,1.03,5.,.89)
    if i<396:return colour(.45,.67,.84,1.55,1.)
    if i<407:return colour(.39,.43,.46,1.31,4.2)
    if i<434:return colour(.68,1.,.9 if i<415 else .74,1.136,1.,1.)
    if i<442:return colour(.45,.55,.4,1.22,2.)
    if i<452:return colour(1.,1.11,1.03,.93,6.)
    if i<460:return colour(.73,.83,.33,1.01,8.5)
    return colour(.73,.71,.48,1.02,5.)
def arc(a,i,point):
    # Burning tip and its sparks in screen space, anchored to the 3D prop.
    if i<199:return
    rng=np.random.default_rng(i+401)
    over=np.zeros_like(a)
    x,y=point
    size=1.39 if i<201 else .81
    def flicker(x,y,r):
        cv.circle(over,(round(x),round(y)),round(r*W*size),(84,187,255),-1,lineType=cv.LINE_AA)
    for j in range(55):
        age=(j/55+(i-199)*.173)%1
        vx,vy=rng.uniform(-.17,.17),rng.uniform(-.3,.03)
        px=x+W*size*vx*age
        py=y+W*size*(vy*age+.106*age**2)
        cv.line(over,(round(px),round(py)),(round(px+.032*W*vx),round(py+.032*W*(vy+.212*age))),(44,149,253),max(1,W//594),cv.LINE_AA)
    flicker(x,y,.031)
    for j in range(6):
        ang=1.07*j+i*.12
        cv.line(over,(round(x),round(y)),(round(x+math.sin(ang)*W*.086*size),round(y+math.cos(ang)*W*.086*size)),(84,195,252),max(1,W//151),cv.LINE_AA)
    cv.add(a,over,dst=a)
    sm=cv.resize(over,(240,240),interpolation=cv.INTER_AREA)
    cv.addWeighted(a,1,cv.resize(cv.GaussianBlur(sm,(0,0),9),(W,W)),2.3,0,dst=a)
Y,X=np.mgrid[-1:1:256j,-1:1:256j].astype('float32')
falloff=cv.resize(np.uint8(255*np.clip(1.-.18*(Y*Y+X*X)**1.35,.52,1.)),(W,W))
shade=cv.cvtColor(falloff,cv.COLOR_GRAY2BGR)
def optics(a,i):
    # Diffuse the bright practicals only, preserving the character and hard cuts.
    sm=cv.resize(a,(320,320),interpolation=cv.INTER_AREA)
    hot=cv.subtract(sm,(121,121,121))
    glow=cv.addWeighted(cv.GaussianBlur(hot,(0,0),2.6),.41,cv.GaussianBlur(hot,(0,0),10.8),.73,0)
    a=cv.add(a,cv.resize(glow,(W,W)))
    a=cv.multiply(a,shade,scale=1./255)
    rng=np.random.default_rng(1723+i)
    if 82<=i<=86:
        amp={82:.012,83:.038,84:.025,85:.015,86:.005}[i]
        a=np.roll(a,round(W*{82:.1,83:.5,84:0,85:.52,86:0}[i]),axis=0)
        for j in range(170):
            lo=int(j*W/170);hi=int((j+1)*W/170)
            s=int(W*amp*(rng.normal(0,.31)+.46*np.sin(j*1.82+i)))
            a[lo:hi]=np.roll(a[lo:hi],s,axis=1)
    return playback(a,i)

def corridor(a,plate,i):
    # The render pass tags the metal body in red and only the visor in green.
    m=cv.imread(str(D/f'm{i:03d}.png'))
    x,y,w,h=cv.boundingRect(m[:,:,2])
    x0=max(0,round((x-3)*W/540))
    x1=min(W,round((x+w+3)*W/540))
    y0=max(0,round((y-3)*W/540))
    y1=min(W,round((y+h+3)*W/540))
    region=np.s_[y0:y1,x0:x1]
    mask=cv.resize(m[:,:,2],(W,W))[region]
    mask=cv.cvtColor(mask,cv.COLOR_GRAY2BGR)
    body=plate[region]
    body=cv.LUT(body,lut(1.04,1.11,1.04,.83 if i<48 else .89,3.))
    a[region]=cv.add(cv.multiply(a[region],255-mask,scale=1./255),cv.multiply(body,mask,scale=1./255))
    iris=m[:,:,1]
    yy,xx=np.nonzero(iris>60)
    if not len(xx):return
    cx,cy=(xx.mean()+.5)*W/540,(yy.mean()+.5)*W/540
    r=(.0066+.0011*np.sqrt(len(xx)))*W
    extent=round(5*r)
    x0,y0=max(0,round(cx)-extent),max(0,round(cy)-extent)
    x1,y1=min(W,round(cx)+extent),min(W,round(cy)+extent)
    row,col=np.mgrid[y0:y1,x0:x1]
    d2=((row-cy)**2+(col-cx)**2)/(r*r)
    glow=128*np.exp(-d2*2.8)+63*np.exp(-d2*.32)+26*np.exp(-d2*.12)
    tint=np.float32([.97,1.,.34]) if i<504 else np.float32([.8,1.,.63])
    flare=np.uint8(np.clip(glow[:,:,None]*tint,0,255))
    a[y0:y1,x0:x1]=cv.add(a[y0:y1,x0:x1],flare)

def scene(i):
    a=cv.imread(str(D/f'{P}{i:03d}.png'))
    if a is None:raise FileNotFoundError(i)
    plate=a
    a=grade(a,i)
    if i<83 or i>=504:corridor(a,plate,i)
    if 83<=i<112:insert(a,tube(i),tracks[i])
    if 170<=i<189:insert(a,SIGN,tracks[i])
    if 147<=i<=164 or 347<=i<358 or 380<=i<=384 or 416<=i<428:trim(a,tracks[i],i)
    if 189<=i<=200 or 241<=i<252:arc(a,i,tracks[i][0])
    if 201<=i<241 or 308<=i<318:dialogue(a,i)
    return a

def cut(i):
    if i>=506:return np.zeros((W,W,3),np.uint8)
    a=scene(i)
    if 371<=i<380:
        # The brief picture-in-picture recall on the last pickup.
        insert_frame=scene(294+(i-371))
        x0,r0,t0,b0=W//14,W-W//14,round(.272*W),round(.756*W)
        a[t0:b0,x0:r0]=cv.resize(insert_frame[round(.21*W):round(.775*W)],(r0-x0,b0-t0),interpolation=cv.INTER_AREA)
    return optics(a,i)

if __name__=='__main__':
    if PROOF or len(sys.argv)>1:
        for n in (list(map(int,sys.argv[1:])) if len(sys.argv)>1 else sorted(tracks)):
            # Limited previews only have the first frame of the recall available.
            if PROOF and 371<=n<380 and 294+n-371 not in tracks:continue
            cv.imwrite(str(D/f'v{n:03d}.png'),cut(n),[cv.IMWRITE_PNG_COMPRESSION,1])
    else:
        assert set(tracks)==set(range(506))
        with concurrent.futures.ThreadPoolExecutor(3) as pool:
            for n in range(0,513,12):
                for frame in pool.map(cut,range(n,min(513,n+12))):
                    sys.stdout.buffer.write(frame.tobytes())
                if n%60==0:print('Composited',n,file=sys.stderr)
