import sys;sys.path.insert(0,'/tmp/w/s')
import fig3d as f
from fig3d import *
f.O['cy']['skirt']=1
C=['#ff0000','#00ff00','#0000ff','#ffff00','#000000']
_s=f.scene
def sc():
    s=_s();s.cycles.samples=8;s.cycles.use_denoising=False;return s
f.scene=sc
def em(name,h,rough=0):
    m=bpy.data.materials.new(name);m.use_nodes=True;t=m.node_tree;t.nodes.clear();e=t.nodes.new('ShaderNodeEmission');o=t.nodes.new('ShaderNodeOutputMaterial');e.inputs[0].default_value=hexl(h);t.links.new(e.outputs[0],o.inputs[0]);return m
f.mat=em
for p in sys.argv[1:]:
    if p=='couple': f.shoot('i_couple',[('cy','cpA',(-2.55,0,0)),('eli','cpB',(2.75,0,0))],C,cz=9.6,h=25,W=1280,H=1600)
    else: f.shoot('i_'+p,[(W0[p],p,(0,0,0))],C,cz=9.6,h=25,W=960,H=1600)
