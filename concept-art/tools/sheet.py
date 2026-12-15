import sys,glob,os
from PIL import Image
d,out=sys.argv[1],sys.argv[2]
fs=sorted(glob.glob(d+'/*.png'))
ims=[Image.open(f).crop((0,0,500,520)).resize((250,260)) for f in fs]
W=Image.new('RGB',(250*min(4,len(ims)),260*((len(ims)+3)//4)),'white')
for i,im in enumerate(ims):W.paste(im,((i%4)*250,(i//4)*260))
W.save(out)
