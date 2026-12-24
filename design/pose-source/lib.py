"""The 100 poses. Directions are in the body's own frame: x = their left, y = up, z = forward. yaw turns the whole person."""
import sys,math;sys.path.insert(0,'/tmp/w/s')
import poses as OLD
def mx(d): return (-d[0],)+tuple(d[1:])
A=dict(  # left arm: clavicle lift, upper, lower, hand
 down=(0,(.2,-.97,.05),(.08,-.98,.2)), relax=(0,(.3,-.94,-.1),(.02,-.95,.32)),
 hip=(0,(.72,-.62,-.28),(-.72,-.55,.42),(-.55,-.8,.2)), pocket=(0,(.42,-.88,-.22),(-.24,-.9,.36),(-.2,-.97,.1)),
 backp=(0,(.4,-.85,-.4),(-.3,-.9,-.15),(-.3,-.9,-.2)),
 hair=(14,(.72,.66,.1),(-.72,.62,-.1),(-.85,-.1,-.3)), up=(18,(.45,.88,.05),(.2,.97,.1)), vee=(16,(.68,.72,.05),(.6,.8,.05)),
 behind=(14,(.88,.45,-.1),(-.9,.36,-.3),(-.9,0,-.2)), wide=(4,(.98,-.05,.08),(.98,.12,.12)), low=(0,(.75,-.65,0),(.8,-.55,.15)),
 wave=(6,(.86,-.2,.15),(.35,.93,.1),(.15,.98,0)), chin=(0,(.12,-.86,.5),(-.4,.86,.32),(-.5,.8,0)), cheek=(4,(.42,-.55,.7),(-.45,.88,-.1),(-.4,.85,-.2)),
 across=(0,(.1,-.93,.35),(-.88,-.05,.45),(-.9,.1,.2)), foldU=(0,(.33,-.92,.22),(-.84,.2,.5),(-.8,.35,-.4)), foldD=(0,(.33,-.92,.2),(-.86,.06,.5),(-.95,.1,.2)),
 phone=(0,(.12,-.9,.42),(-.45,.6,.66),(-.4,.8,.3)),kneest=(0,(.12,-.97,.2),(-.02,-.99,.05),(0,-.7,.6)), collar=(0,(.45,-.82,.3),(-.62,.72,.32),(-.7,.6,.1)), shade=(12,(.78,.3,.5),(-.9,.42,.02),(-.95,.05,.1)),
 point=(6,(.93,.2,.25),(.93,.26,.22)), reach=(4,(.3,-.25,.92),(.15,.12,.98)), swingF=(0,(.15,-.86,.5),(-.05,-.35,.93)), swingB=(0,(.22,-.82,-.55),(.1,-.72,-.68)),
 runF=(0,(.2,-.72,.62),(-.25,.72,.62)), runB=(0,(.3,-.45,-.85),(.05,-.75,.6)), bhd=(0,(.3,-.88,-.38),(-.5,-.84,-.25),(-.7,-.6,-.2)),
 knee=(0,(.25,-.8,.55),(-.05,-.62,.78)), kneeUp=(0,(.2,-.6,.78),(-.15,-.22,.96)), lap=(0,(.3,-.86,.42),(-.5,-.5,.72)), prop=(4,(.4,-.72,-.6),(.12,-.96,-.22),(.3,-.6,-.6)),
 elbowknee=(0,(.18,-.66,.74),(-.5,.1,.86)), chinknee=(0,(.2,-.62,.76),(-.35,.9,.15),(-.5,.7,-.1)), hug=(0,(.25,-.5,.82),(-.8,-.12,.55)),
 hat=(12,(.72,.6,.15),(-.86,.44,.05),(-.95,.0,0)), heart=(0,(.35,-.8,.5),(-.75,.6,.28)), out=(0,(.6,-.75,.25),(.65,-.3,.7)), jacket=(0,(.5,-.84,.1),(-.55,.5,.65)),
 hold=(0,(.45,-.88,.12),(.3,-.92,.25)), round=(4,(.75,-.55,-.3),(.75,-.4,-.35)), roundUp=(8,(.93,-.08,-.3),(.72,-.45,.35),(.2,-.95,.2)), bench=(6,(.9,-.12,-.35),(.9,-.3,-.1)), neck=(6,(.45,-.1,.88),(-.55,.3,.8)), waist=(0,(.5,-.72,.5),(-.55,-.1,.83)),
 five=(12,(.62,.62,.35),(.42,.9,.1)), dance=(10,(.7,.4,.55),(.35,.75,.55)))
L=dict(  # left thigh, calf, foot
 st=((.03,-1,0),(.01,-1,-.03)), rel=((.17,-.97,.2),(.03,-.98,-.2)), wide=((.3,-.95,.03),(.26,-.96,-.03)), xin=((-.12,-.98,.16),(-.2,-.97,-.05)),
 step=((.0,-.93,.38),(0,-.99,.02),(.03,-.25,.97)), trail=((.04,-.95,-.3),(.02,-.86,-.5),(0,-.93,.35)), foot=((.06,-.6,.8),(.0,-.72,-.68),(0,-.75,.65)),
 toe=((.12,-.92,.36),(-.04,-.9,-.44),(0,-.93,.35)), tip=((.03,-1,0),(.01,-1,-.03),(0,-.85,.5)), out=((.36,-.93,.08),(.3,-.95,.0),(.5,-.35,.8)),
 knee=((.06,-.1,1),(.0,-.98,-.15),(0,-.7,.7)), runF=((.03,-.2,.98),(.02,-.8,-.6),(0,-.6,.8)), runB=((.04,-.76,-.65),(.02,-.55,-.84),(0,-.9,-.3)), kickB=((.05,-.96,-.1),(.05,-.1,-1),(0,-.7,-.7)),
 lunge=((.05,-.55,.84),(0,-1,.02),(.03,-.25,.97)), lback=((.06,-.72,-.7),(.03,-.5,-.86),(0,-.85,.3)), kick=((.1,-.25,.97),(.06,-.3,.95),(0,.4,.9)),
 jback=((.12,-.75,-.3),(.05,-.05,-1),(0,-.6,-.8)), star=((.6,-.8,.05),(.62,-.78,0),(.6,-.65,.45)), jknee=((.2,-.1,.97),(.05,-.75,-.66),(0,-.8,.6)),
 sit=((.14,-.06,.99),(.05,-1,.02),(.12,-.28,.95)), sitw=((.45,-.06,.9),(.12,-.99,.05),(.35,-.28,.9)), sitx=((-.16,.14,.98),(-.42,-.8,.42),(-.35,-.6,.72)), sitf=((.14,-.12,.98),(.05,-.88,.48),(.1,-.1,.95)), sitb=((.12,-.12,.98),(.05,-.93,-.36),(.08,-.55,.83)),
 fig4=((.72,.1,.68),(-.96,-.05,.2),(-.5,-.3,.8)), up=((.1,.6,.79),(.02,-.93,.36),(.05,-.25,.97)), long=((.1,-.02,1),(.05,-.06,1),(.1,.7,.7)), indian=((.86,.06,.5),(-.95,-.1,.3),(-.5,-.3,.8)), sideA=((.25,-.05,.96),(.85,-.1,-.52),(.8,-.15,-.5)), sideB=((-.55,-.05,.83),(-.93,-.06,-.36),(-.9,-.1,-.4)),
 squat=((.42,.42,.8),(.05,-.86,-.5),(.25,-.35,.9)), kneel=((.12,-.98,.15),(.05,-.12,-.99),(0,-.35,-.93)), heel=((.2,-.18,.96),(.02,-.1,-.99),(0,-.2,-.98)), half=((.1,-.02,1),(.02,-1,-.02),(.05,-.25,.97)), stepup=((.05,-.25,.97),(.02,-1,-.05),(.03,-.25,.97)))
def ry(d,a):
    a=math.radians(a);c,s=math.cos(a),math.sin(a);x,y,z=d;return (c*x+s*z,y,-s*x+c*z)
def rl(d,a):  # lean the whole person sideways or forward
    return d
def pose(al,ar,ll,lr,yaw=0,head=(0,0,0),lean=0,side=0,twist=0,hips=0):
    """head=(turn, nod down, tilt); lean=bend forward; side=curve of the back; twist=shoulders against hips"""
    p={'pelvis':{'r':[('x',lean*.3),('z',hips),('y',yaw)]}}
    p['spine_01']={'r':[('x',lean*.35),('z',-hips*1.3+side*.5),('y',twist*.4)]};p['spine_02']={'r':[('x',lean*.35),('z',side*.5),('y',twist*.3)]};p['spine_03']={'r':[('y',twist*.3)]}
    p['neck_01']={'r':[('y',head[0]*.35)]};p['head']={'r':[('x',head[1]-lean*.55),('z',head[2]),('y',head[0]*.65)]}
    for s,a,l in(('l',al,ll),('r',ar,lr)):
        f=(lambda d:d) if s=='l' else mx
        q=A[a];
        if q[0]: p['clavicle_'+s]={'r':[('z',q[0] if s=='l' else -q[0])]}
        for b,d in zip(('upperarm_','lowerarm_','hand_'),q[1:]): p[b+s]={'d':ry(f(d),yaw+twist*.8)}
        for b,d in zip(('thigh_','calf_','foot_'),L[l]): p[b+s]={'d':ry(f(d),yaw)}
    return p
P_=pose
S={} # id -> (title, group, [(who,pose,(x,y,z))])
def one(i,t,g,who,p): S[i]=(t,g,[(who,p,(0,0,0))])
old=lambda k:OLD.P[k]
s='standing'
one('hip','Hand on hip',s,'ana',old('hip'));one('cross','Arms crossed',s,'dan',old('cross'));one('wall','Against a wall',s,'ana',old('wall'));one('hair','Hand in hair',s,'cy',old('hair'));one('pocket','Hands in pockets',s,'dan',old('pocket'))
one('back','Looking back',s,'eli',old('back'));one('up','Arms up',s,'cy',old('up'));one('chin','Thinking',s,'ana',old('chin'));one('mirror','Mirror photo',s,'ana',old('mirror'));one('lean','Leaning in',s,'cy',old('lean'))
one('hips2','Both hands on hips',s,'bea',P_('hip','hip','wide','wide',0,(12,-4,0)))
one('bothhair','Both hands in hair',s,'bea',P_('hair','hair','rel','st',-14,(18,-6,6),hips=5))
one('behindhead','Hands behind head',s,'eli',P_('behind','behind','wide','wide',10,(-14,-8,0)))
one('onepocket','One hand in pocket',s,'dan',P_('pocket','relax','rel','st',-18,(26,0,0)))
one('ankles','Ankles crossed',s,'bes',P_('hip','down','xin','st',-8,(18,0,-6),hips=-5))
one('wave','Wave hello',s,'ana',P_('wave','pocket','rel','st',0,(6,-4,-6)))
one('wide','Arms out wide',s,'cy',P_('wide','wide','wide','wide',0,(0,-14,0)))
one('vee','Reach for the sky',s,'eli',P_('vee','vee','wide','wide',0,(0,-16,0)))
one('hat','Hold your hat',s,'bea',P_('hat','hip','rel','st',8,(-16,2,8)))
one('shade','Look into the distance',s,'dan',P_('shade','pocket','rel','st',34,(8,-4,0)))
one('point','Point the way',s,'eli',P_('point','pocket','wide','wide',0,(38,-4,0)))
one('collar','Hand on collar',s,'dan',P_('collar','pocket','rel','st',-10,(20,0,0)))
one('lapels','Hold your jacket',s,'eli',P_('collar','collar','wide','wide',0,(-20,0,0)))
one('elbow','Hold your elbow',s,'cy',P_('down','across','rel','st',12,(-18,4,6)))
one('cheek','Hand on cheek',s,'bes',P_('cheek','across','rel','st',-14,(10,2,10)))
one('bhd','Hands behind back',s,'bea',P_('bhd','bhd','xin','st',18,(-24,-2,-4)))
one('profile','Side view',s,'ana',P_('relax','relax','rel','st',82,(0,-4,0)))
one('profilecross','Side view, arms crossed',s,'dan',P_('foldD','foldU','st','rel',58,(-34,0,0)))
one('footwall','Foot against the wall',s,'eli',P_('pocket','pocket','foot','st',42,(-28,0,0)))
one('shoulder','Over the shoulder',s,'cy',P_('hip','relax','rel','st',138,(54,0,0),twist=16))
one('backhat','Back view, hand on hat',s,'bea',P_('hat','down','rel','st',176,(-14,-4,0)))
one('backarms','Back view, arms wide',s,'cy',P_('wide','wide','wide','wide',180,(0,-8,0)))
one('backpockets','Back pockets',s,'ana',P_('backp','backp','rel','st',154,(48,0,0)))
one('phone','Looking at your phone',s,'dan',P_('phone','pocket','rel','st',24,(-6,20,0)))
one('selfie','Holding up the phone',s,'ana',P_('reach','hip','rel','st',20,(-4,-4,6)))
one('coffee','Holding a coffee',s,'bes',P_('phone','pocket','st','rel',-20,(30,2,0)))
one('strap','Holding a bag strap',s,'bea',P_('collar','down','rel','st',-26,(34,0,0)))
one('laugh','Laughing, hand on chest',s,'cy',P_('collar','relax','rel','st',14,(-18,-16,-8),lean=-6))
one('hipout','Hip out',s,'bea',P_('hair','hip','rel','st',0,(-12,0,6),hips=-10))
one('lookdown','Looking down',s,'eli',P_('pocket','collar','rel','st',-20,(16,24,0)))
one('lookup','Looking up',s,'bes',P_('bhd','bhd','rel','st',40,(-6,-26,0)))
one('power','Feet apart',s,'dan',P_('relax','relax','wide','wide',0,(0,-4,0)))
one('tiptoe','On your toes',s,'cy',P_('up','low','tip','tip',30,(0,-14,0)))
one('leanfwd','Hands on knees',s,'ana',P_('kneest','kneest','toe','toe',28,(-22,-14,0),lean=46))
one('frame','Hands together',s,'eli',P_('heart','heart','wide','wide',0,(0,0,-6)))
one('stretch','Side stretch',s,'bes',P_('up','hip','wide','wide',0,(0,-4,6),side=16))
s='sitting'
one('step','On the steps',s,'bes',old('step'));one('floor','On the floor',s,'bea',old('floor'));one('sit','Elbows on knees',s,'dan',old('sit'))
one('chair','On a chair',s,'ana',P_('lap','lap','sit','sit',36,(-26,0,0)))
one('legsx','Legs crossed',s,'bea',P_('lap','lap','sitx','sit',42,(-34,0,0)))
one('fig4','Ankle on knee',s,'eli',P_('knee','relax','fig4','sit',24,(-10,-2,0)))
one('wideseat','Relaxed on a bench',s,'dan',P_('bench','lap','sitw','sitw',12,(-10,-4,0),lean=-10))
one('chinseat','Chin on hand',s,'ana',P_('chinknee','lap','sit','sitb',44,(-22,6,0),lean=26))
one('sideseat','Side on a bench',s,'cy',P_('knee','prop','sitf','sitb',80,(-30,-4,0)))
one('backseat','Leaning back',s,'eli',P_('prop','prop','sitf','sit',62,(-22,-12,0),lean=-20))
one('crosslegged','Cross-legged',s,'bes',P_('knee','knee','indian','indian',0,(10,0,0)))
one('hugknees','Hugging your knees',s,'cy',P_('hug','hug','up','up',64,(-44,2,0),lean=16))
one('onelong','One leg out',s,'bea',P_('kneeUp','prop','up','long',66,(-36,0,0),lean=-8))
one('bothlong','Legs out, leaning back',s,'ana',P_('prop','prop','long','long',74,(-20,-16,0),lean=-22))
one('sidelegs','Legs to the side',s,'ana',P_('lap','prop','sideA','sideB',-6,(12,0,-4)))
one('squat','Low squat',s,'bea',P_('elbowknee','elbowknee','squat','squat',18,(-12,0,0),lean=30))
one('kneel','On your knees',s,'bes',P_('hip','relax','kneel','kneel',30,(-18,-2,0)))
one('heels','Sitting on your heels',s,'bea',P_('lap','lap','heel','heel',40,(-26,0,0)))
one('oneknee','Down on one knee',s,'eli',P_('knee','hip','half','kneel',56,(-34,0,0)))
one('ledge','On a ledge',s,'cy',P_('prop','prop','sitb','sitf',24,(-18,-10,6)))
one('stairlean','Lounging on the steps',s,'dan',P_('knee','prop','sitf','sitb',50,(-28,-6,0),lean=-14))
one('seathair','Seated, hand in hair',s,'ana',P_('hair','lap','sit','sitf',-32,(26,0,8)))
s='moving'
one('walk','Walking',s,'bea',old('walk'))
one('stroll','Walking, hand in pocket',s,'dan',P_('swingF','pocket','trail','step',26,(-22,0,0)))
one('walkside','Walking past',s,'ana',P_('swingB','swingF','step','trail',84,(-10,-2,0)))
one('walkaway','Walking away',s,'eli',P_('swingB','swingF','step','trail',168,(0,0,0)))
one('walkback','Walking away, looking back',s,'cy',P_('swingF','swingB','trail','step',150,(62,0,0),twist=12))
one('run','Running',s,'bes',P_('runB','runF','runF','runB',62,(-24,-6,0),lean=12))
one('jump','Jump',s,'ana',P_('vee','vee','jback','jback',52,(-30,-12,0)))
one('star','Star jump',s,'eli',P_('vee','vee','star','star',0,(0,-10,0)))
one('runjump','Leap',s,'bea',P_('wide','vee','kick','lback',70,(-20,-10,0)))
one('skip','Skipping',s,'ana',P_('swingB','up','knee','tip',40,(-20,-8,0)))
one('twirl','Twirl',s,'cy',P_('low','up','toe','tip',-28,(24,-10,0),twist=22))
one('dance','Dancing',s,'bes',P_('dance','low','rel','toe',18,(-20,-4,8),hips=9))
one('dance2','Both hands up, dancing',s,'dan',P_('five','dance','wide','rel',-12,(14,2,-8),hips=-8))
one('kick','Kick a leg up',s,'eli',P_('wide','low','kick','st',58,(-30,-6,0)))
one('kickback','Heel up behind',s,'bea',P_('low','hair','kickB','st',60,(-46,-4,6)))
one('climb','Going up the steps',s,'dan',P_('swingB','swingF','stepup','trail',64,(-26,-6,0),lean=8))
one('balance','Walking a line',s,'ana',P_('wide','wide','step','trail',14,(0,10,4)))
one('lunge','Big step',s,'eli',P_('hip','hip','lunge','lback',58,(-34,0,0)))
one('spinback','Turning around',s,'bea',P_('low','swingB','toe','st',112,(56,0,0),twist=26))
one('cheer','Cheering',s,'dan',P_('up','five','jknee','tip',8,(0,-14,0)))
s='two'
def two(i,t,a,pa,b,pb,xa,xb,dy=0,z=0): S[i]=(t,s,[(a,pa,(-xa,0,z)),(b,pb,(xb,dy,0))])
two('couple','Holding hands','cy',old('cpA'),'eli',old('cpB'),2.55,2.75)
two('sidehug','Arm around','ana',P_('round','hip','rel','st',14,(18,0,-8)),'dan',P_('relax','round','st','rel',-14,(-14,0,6)),1.45,1.5)
two('facing','Face to face','bea',P_('waist','waist','st','rel',84,(0,-10,0)),'eli',P_('waist','waist','rel','st',-84,(0,10,0)),1.25,1.35)
two('backtoback','Back to back','cy',P_('foldD','foldU','st','rel',-74,(40,0,0)),'dan',P_('foldD','foldU','rel','st',74,(-40,0,0)),1.0,1.05)
two('walktwo','Walking together','ana',P_('hold','swingB','step','trail',8,(22,0,0)),'eli',P_('relax','hold','trail','step',-8,(-22,0,0)),2.4,2.5)
two('headrest','Head on shoulder','bea',P_('hold','relax','rel','st',10,(4,4,-22),side=-6),'dan',P_('pocket','down','st','rel',-6,(-8,2,8)),1.2,1.3)
two('five','High five','cy',P_('up','hip','step','trail',28,(12,-6,0)),'eli',P_('hip','up','trail','step',-28,(-12,-6,0)),3.6,3.7)
two('jumptwo','Jump together','bea',P_('up','up','jback','jback',38,(-14,-10,0)),'dan',P_('up','up','jback','jback',-38,(14,-10,0)),3.3,3.4)
two('sittwo','Sitting side by side','ana',P_('lap','lap','sit','sitf',16,(18,0,-6)),'dan',P_('knee','knee','sitw','sit',-14,(-18,0,0)),1.6,1.9)
two('dancetwo','Slow dance','cy',P_('neck','low','st','rel',72,(4,-8,0)),'eli',P_('waist','waist','rel','st',-72,(-4,8,0)),1.45,1.55)
two('seatstand','One sits, one stands','bea',P_('lap','lap','sitx','sit',24,(8,0,0)),'eli',P_('pocket','relax','st','rel',-16,(-14,4,0)),1.9,2.0)
two('leansync','Same pose, side by side','bes',P_('hip','down','rel','st',-16,(22,0,0)),'dan',P_('hip','down','rel','st',-16,(22,0,0)),2.3,2.3)
import fig3d as _f
_f.O['cy']['skirt']=1;_f.O['eli']['sl']=6.0;_f.O['bes']['sl']=5.6
G=['standing','sitting','moving','two']
if __name__=='__main__':
    import collections;print(len(S),collections.Counter(v[1] for v in S.values()))
