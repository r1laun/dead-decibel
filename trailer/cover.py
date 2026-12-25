from post import *
im=grade(Image.open(D/'c2.jpg'))
mask=Image.fromarray(np.uint8(255*np.clip((np.arange(W)[None,:]-265)/760,0,1)**1.35)).resize(im.size)
im=Image.composite(im,black,mask)
dr=ImageDraw.Draw(im)
scope(dr,400,510,455,115,.47,'#802922')
label(dr,(64,322),'DEAD',256,paper,False,'lm',4)
label(dr,(66,598),'DECIBEL',200,red,False,'lm',4)
label(dr,(80,810),'CO-OP HORROR',48,mint,True,'lm')
for i in range(9):
 dr.line((477+i*25,831,494+i*25,790),fill=mint,width=9)
im.save('trailer/Dead-Decibel-Cover.jpg',quality=95,subsampling=0)
im.resize((720,405)).save(D/'cover.jpg',quality=94)
