import sys;sys.path[:0]=['/tmp/w/p','/tmp/w/s']
sys.argv,ids=[sys.argv[0]],sys.argv[1:]
import sil,lib,monthly
_s=sil.sc
def sc(): s=_s();s.cycles.samples=4;s.render.threads_mode='FIXED';s.render.threads=1;s.render.image_settings.compression=0;return s
sil.f.scene=sc
_a=sil.f.add
def add2(s,figs,cols):
    _a(s,figs[:1],cols);_a(s,figs[1:],[cols[0],'#ff00ff','#00ffff',cols[3],cols[4]])
sil.f.add=add2
from fig3d import *
sil.f.poses.P=type('D',(dict,),{})(sil.f.poses.P)
for i in ids:
    fs=[]
    for n,(w,p,at) in enumerate(lib.S[i][2]): sil.f.poses.P[f'{i}{n}']=p;fs.append((w,f'{i}{n}',(at[0],-at[2],0)))
    sil.f.shoot('n_'+i,fs,sil.C,cz=11,h=28,W=1408 if len(fs)<2 else 1856,H=1792)
