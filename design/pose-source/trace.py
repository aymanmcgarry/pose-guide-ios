import sys,json;sys.path.insert(0,'/tmp/w/s')
import numpy as np
from PIL import Image
from scipy import ndimage as nd
from skimage.measure import find_contours
from rend import topath,smooth
C=np.array([[255,0,0],[0,255,0],[0,0,255],[255,255,0],[0,0,0]],float)
OUT={}
for p in 'wall hip walk hair back step up cross chin floor pocket mirror lean couple'.split():
    im=np.asarray(Image.open(f'/tmp/w/s/out/i_{p}.png').convert('RGBA')).astype(float);al=np.pad(im[...,3]>128,20);rgb=np.pad(im[...,:3],((20,20),(20,20),(0,0)))
    lab=np.argmin(((rgb[...,None,:]-C)**2).sum(-1),-1)
    # thin skin slivers between shirt and trousers become shirt
    skin=al&(lab==0);thin=skin&~nd.binary_opening(skin,np.ones((13,1)));
    near=nd.binary_dilation(al&(lab==1),iterations=9)&nd.binary_dilation(al&(lab==2),iterations=9)
    lab[thin&near]=1
    al=nd.binary_opening(al,np.ones((7,7)));l,k=nd.label(al);sz=nd.sum(al,l,range(1,k+1));al=np.isin(l,[i+1 for i,s in enumerate(sz) if s>4000]) 
    f=np.stack([nd.gaussian_filter((al&(lab==i)).astype(float),3.2) for i in range(5)]);lb=f.argmax(0)
    ys,xs=np.where(al);x0,x1,y0,y1=xs.min(),xs.max(),ys.min(),ys.max()
    def tr(m,mn):
        d=''
        for q in find_contours(nd.gaussian_filter(m.astype(float),2.2),.5):
            if len(q)<mn: continue
            q=q[:,::-1]-[x0,y0];d+=topath(smooth(q,True,3),True,.9)
        return d
    o=dict(w=int(x1-x0),h=int(y1-y0),s=tr(al,60))
    for i,n in ((1,'t'),(2,'b'),(3,'f'),(4,'r')):
        m=al&(lb==i);l,k=nd.label(m)
        if k: z=nd.sum(m,l,range(1,k+1));m=np.isin(l,[j+1 for j,s in enumerate(z) if s>500])
        o[n]=tr(nd.binary_dilation(m,iterations=1)&al,50)
    g=nd.binary_dilation(np.pad(al,60),iterations=1);OUT[p]=o
    print(p,o['w'],o['h'],{a:len(o[a]) for a in 'stbfr'})
json.dump(OUT,open('/tmp/w/s/n/fig.json','w'))
