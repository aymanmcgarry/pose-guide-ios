# clay figures of our own poses, rendered in Blender
import sys,numpy as np,bpy,math
sys.path.insert(0,'/tmp/w/s')
import body as B,rend as R,poses
W0=dict(wall='ana',hip='ana',walk='bea',hair='cy',back='eli',step='bes',up='cy',cross='dan',chin='ana',floor='bea',pocket='dan',mirror='ana',lean='cy')
O={'bes':dict(hairst='bun'),'ana':dict(hairst='pony'),'bea':dict(hairst='bun'),'cy':dict(hairst='pony',skirt=1),'dan':dict(sex='male',hairst='short',hairvol=.12),'eli':dict(sex='male',hairst='short',hairvol=.12)}
def hexl(h): return [(lambda c:c/12.92 if c<=.04045 else ((c+.055)/1.055)**2.4)(int(h[i:i+2],16)/255) for i in(1,3,5)]+[1]
def mat(name,h,rough=.45):
    m=bpy.data.materials.new(name);m.use_nodes=True;b=m.node_tree.nodes['Principled BSDF'];b.inputs['Base Color'].default_value=hexl(h);b.inputs['Roughness'].default_value=rough
    b.inputs['Subsurface Weight'].default_value=.12;b.inputs['Coat Weight'].default_value=.0;return m
def clip(v,T,cut):
    """cut triangles where the interpolated field is negative"""
    V=list(map(tuple,v));F=[];E={}
    def e(a,b,fa,fb):
        k=(min(a,b),max(a,b))
        if k not in E:
            t=fa/(fa-fb);V.append(tuple(v[a]+(v[b]-v[a])*t));E[k]=len(V)-1
        return E[k]
    for t,c in zip(T,cut):
        if (c>=0).all(): F.append(tuple(int(i) for i in t));continue
        if (c<0).all(): continue
        p=[]
        for i in range(3):
            a,b=int(t[i]),int(t[(i+1)%3]);fa,fb=c[i],c[(i+1)%3]
            if fa>=0:p.append(a)
            if (fa>=0)!=(fb>=0):p.append(e(a,b,fa,fb))
        if len(p)>2:F.append(tuple(p))
    return V,F
def scene():
    bpy.ops.wm.read_factory_settings(use_empty=True);s=bpy.context.scene;s.render.engine='CYCLES';s.cycles.samples=40;s.cycles.use_denoising=True
    s.render.film_transparent=True;s.view_settings.view_transform='Standard';s.render.image_settings.color_mode='RGBA'
    w=bpy.data.worlds.new('w');s.world=w;w.use_nodes=True;w.node_tree.nodes['Background'].inputs[0].default_value=(1,1,1,1);w.node_tree.nodes['Background'].inputs[1].default_value=.42
    for loc,e,sz in(((-9,-12,16),2300,6),((11,-6,9),500,8),((2,12,14),900,5)):
        l=bpy.data.lights.new('l','AREA');l.energy=e;l.size=sz;o=bpy.data.objects.new('l',l);o.location=loc;s.collection.objects.link(o)
        from mathutils import Vector
        o.rotation_euler=(Vector((0,0,8))-Vector(loc)).to_track_quat('-Z','Y').to_euler()
    return s
def add(s,figs,cols):
    M=[mat('skin',cols[0]),mat('top',cols[1]),mat('bot',cols[2]),mat('shoe',cols[3]),mat('hair',cols[4])]
    for who,pose,at in figs:
        st=O[who];v,_=B.pose(st.get('sex','female'),poses.P[pose]);v[:,1]-=v[:13380,1].min()
        for u,T,c0,c1,CUT,SEL,n in R.layers(v,st,st.get('sex','female')):
            for part,c in(((SEL),c0),((-SEL-1e-6),c1)):
                if c==c1 and c0==c1 and part is not SEL: continue
                V,F=clip(u,T,CUT)
                if c0!=c1:
                    # second clip by SEL on whole triangles
                    V,F=clip(u,T,np.minimum(CUT,part))
                if not F: continue
                me=bpy.data.meshes.new('m');me.from_pydata([(x+at[0],-z,y) for x,y,z in V],[],F);me.update();me.validate()
                o=bpy.data.objects.new('m',me);s.collection.objects.link(o);me.materials.append(M[c-1])
                for p in me.polygons:p.use_smooth=True
                import bmesh
                bm=bmesh.new();bm.from_mesh(me);bmesh.ops.remove_doubles(bm,verts=bm.verts,dist=1e-4);bmesh.ops.delete(bm,geom=[x for x in bm.verts if not x.link_faces],context='VERTS');bm.to_mesh(me);bm.free()
                sm=o.modifiers.new('s','SMOOTH');sm.factor=.5;sm.iterations=4 if c in(2,3,5) else 1
                sb=o.modifiers.new('u','SUBSURF');sb.levels=sb.render_levels=1
def cam(s,cx,cz,h,W,H,pitch=4):
    c=bpy.data.cameras.new('c');c.type='PERSP';c.lens=85;c.sensor_fit='VERTICAL';c.sensor_height=24
    d=h/(2*math.tan(math.atan(12/85)));o=bpy.data.objects.new('c',c);a=math.radians(pitch);o.location=(cx,-d*math.cos(a),cz+d*math.sin(a));o.rotation_euler=(math.pi/2-a,0,0);s.collection.objects.link(o);s.camera=o
    s.render.resolution_x=W;s.render.resolution_y=H
def shoot(name,figs,cols,cx=0,cz=8.6,h=19.5,W=480,H=800):
    s=scene();add(s,figs,cols);cam(s,cx,cz,h,W,H);s.render.filepath=f'/tmp/w/s/out/{name}.png';bpy.ops.render.render(write_still=True)

def toy(s,figs,col,vox=.1,it=26):
    """one smooth faceless figure per person"""
    k=0
    for who,pose,at in figs:
        st=dict(O[who],**({'hairst':'bald'} if len(figs)>1 else {}));sex=st.get('sex','female');v,_=B.pose(sex,poses.P[pose]);v[:,1]-=v[:13380,1].min()
        V=[];F=[]
        def put(u,f):
            b=len(V);V.extend((x+at[0],-z,y) for x,y,z in u);F.extend(tuple(int(i)+b for i in t) for t in f)
        r=B.SH[sex];Y=r[:,1]
        T=R.FS['body'];put(v,T)
        T=R.FS['helper-tights'];n=R.normals(v,T);g=v+n*(.07+.16*np.clip((0-Y)/7,0,1)*(Y<0))[:,None]*0
        cut=np.minimum(9-np.abs(r[:,0]),np.minimum(Y+9,6.9-Y));a,f=clip(g,T,cut[T]);put(a,f)
        if 0:
            T=R.FS['helper-skirt'];n=R.normals(v,T);a,f=clip(v+n*.15,T,(Y+3.4)[T]);put(a,f)
        for i,(u,T,c0,c1,CUT,SEL,n) in enumerate(R.layers(v,dict(st,hairvol=.32,hairst={'long':'pony','short':'bald'}.get(st['hairst'],st['hairst'])),sex)):
            if c0==5 and len(u)==260:
                a,f=clip(u,T,CUT);put(a,f)
            if c0==4: put(u,T)
        me=bpy.data.meshes.new('m');me.from_pydata(V,[],F);me.update();o=bpy.data.objects.new('m',me);s.collection.objects.link(o)
        me.materials.append(mat('t%d'%k,col if isinstance(col,str) else col[k],.62));k+=1
        so=o.modifiers.new('th','SOLIDIFY');so.thickness=.1;so.offset=0
        m=o.modifiers.new('r','REMESH');m.mode='VOXEL';m.voxel_size=vox;m.use_smooth_shade=True
        sm=o.modifiers.new('s','SMOOTH');sm.factor=.5;sm.iterations=it
def shoot2(name,figs,col,cx=0,cz=9.6,h=25,W=480,H=800,**k):
    s=scene();toy(s,figs,col,**k);cam(s,cx,cz,h,W,H);s.render.filepath=f'/tmp/w/s/out/{name}.png';bpy.ops.render.render(write_still=True)
if __name__=='__main__':
    for a in sys.argv[1:]:
        n,p,c=a.split(':')
        if p=='couple': shoot2(n,[('cy','cpA',(-2.55,0,0)),('eli','cpB',(2.75,0,0))],c.split(','),W=640,H=800)
        else: shoot2(n,[(W0[p],p,(0,0,0))],c)
