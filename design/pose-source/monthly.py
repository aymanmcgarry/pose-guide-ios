"""The monthly poses: 10 a month, made the same way as the first 100."""
import lib
from lib import A,L,P_,S,ry,mx
import math
A.update(
 flex=(6,(.95,.12,.1),(-.12,.98,.1),(-.3,.9,0)), crown=(16,(.62,.76,.12),(-.62,.76,.05),(-.7,.6,0)), shrug=(8,(.4,-.86,.2),(.66,.5,.5),(.95,.1,.2)), robotdown=(4,(.98,.02,.1),(-.02,-.98,.12),(0,-.98,.1)),
 wrap=(6,(.5,-.22,.84),(-.93,.12,.15),(-.9,.1,-.4)), wraplow=(0,(.5,-.72,.55),(-.93,-.05,.2),(-.9,0,-.4)), front=(4,(.4,-.72,.6),(-.9,-.12,.35),(-.95,-.1,.1)),
 kiss=(2,(.2,-.7,.68),(-.32,.86,.1),(-.3,.8,.5)), offer=(2,(.45,-.55,.7),(.35,.15,.92)), tie=(0,(.15,-.8,.58),(-.1,-.97,.2)), fist=(16,(.3,.94,.1),(.05,.99,.05)),
 book=(0,(.18,-.9,.4),(-.42,.12,.9),(-.3,.4,.8)), bag=(2,(.4,-.9,-.1),(-.1,.98,.18),(-.3,.8,-.4)), clap=(2,(.35,-.62,.7),(-.55,.7,.45),(-.4,.85,.2)),
 floorprop=(8,(.08,-.95,.3),(-.12,-.2,.97),(0,-.15,.98)), headprop=(10,(.0,-.55,.83),(.0,.93,-.36),(0,.8,-.6)), sideL=(0,(.98,-.05,.2),(.96,.2,.2)), overL=(12,(.35,.9,.1),(-.75,.6,.2)),
 hug1=(4,(.62,-.35,.7),(-.62,.12,.78)), shoulderH=(8,(.93,.12,.2),(.75,.1,.6)), low2=(0,(.45,-.88,.15),(.5,-.85,.2)), lift=(10,(.35,.5,.8),(.1,.9,.42)), hold2=(0,(.3,-.9,.3),(.35,-.6,.72)))
L.update(
 walkw=((.02,-.88,.48),(0,-.97,.2),(.03,-.1,.99)), trailw=((.04,-.9,-.44),(.02,-.72,-.69),(0,-.95,.3)), cross2=((-.2,-.96,.2),(-.08,-.99,-.05)), side=((.5,-.86,.05),(.5,-.86,0)),
 lieup=((.05,-.04,-1),(.02,.9,-.43),(0,.9,.3)), lie=((.06,-.03,-1),(.02,.02,-1),(0,-.2,-.98)), bendk=((.1,.72,.7),(.03,-.9,.43),(.05,-.2,.98)), sitlow=((.12,.3,.95),(.05,-.95,.3),(.1,-.2,.97)),
 tuck=((.1,.3,.95),(.05,-.75,-.66),(0,-.75,.65)), ball=((.08,-.85,.5),(-.05,-.72,-.7),(0,-.98,.2)), plie=((.72,-.6,.35),(.1,-.99,-.05),(.75,-.3,.6)), arab=((.05,-.25,-.97),(.03,-.05,-1),(0,.1,-1)))
def lie(al,ar,ll,lr,yaw,flat,arch,head=(0,0,0),roll=0):
    """Lying down. flat = how far the body is tipped forward, arch = chest lifted."""
    p=P_(al,ar,ll,lr,yaw,head);p['pelvis']={'r':[('z',roll),('x',flat),('y',yaw)]}
    for b in ('spine_01','spine_02','spine_03'): p[b]={'r':[('x',-arch/3)]}
    p['neck_01']={'r':[('x',-arch*.25)]};p['head']={'r':[('x',head[1]),('z',head[2]),('y',head[0])]}
    return p
M=[]  # (month, theme, ids)
cur=None
def month(m,t):
    global cur;cur=[];M.append((m,t,cur))
def one(i,t,g,w,p): S[i]=(t,g,[(w,p,(0,0,0))]);cur.append(i)
def two(i,t,a,pa,b,pb,xa,xb,dy=0): S[i]=(t,'two',[(a,pa,(-xa,0,0)),(b,pb,(xb,dy,0))]);cur.append(i)
a,b_,c_,d_='standing','sitting','moving','two'

month('2027-02','For two')
two('m_embrace','Close hug','bea',P_('wrap','wrap','rel','st',78,(-34,4,16)),'dan',P_('wraplow','wraplow','st','rel',-78,(34,12,-10)),1.0,1.05)
two('m_lead','Follow me','cy',P_('hold','swingB','step','trail',38,(-14,-4,0)),'eli',P_('swingF','low','trail','step',44,(-46,0,0)),2.5,2.9)
two('m_forehead','Foreheads together','ana',P_('wraplow','wraplow','st','rel',82,(0,6,0)),'eli',P_('wraplow','wraplow','rel','st',-82,(0,18,0)),1.5,1.5)
two('m_behind','Hug from behind','cy',P_('across','across','rel','st',6,(14,4,8)),'dan',P_('front','front','st','wide',-4,(-16,14,-6)),.45,.55);S['m_behind'][2][1]=S['m_behind'][2][1][:2]+((.55,0,-1.7),)
two('m_spin','Spin under the arm','ana',P_('low','fist','toe','tip',-30,(20,-8,0)),'eli',P_('hip','lift','rel','st',-20,(-24,-8,0)),2.3,2.7)
two('m_elbow','Arm in arm','bes',P_('hip','pocket','step','trail',10,(18,-4,0)),'dan',P_('pocket','hip','trail','step',-4,(-18,0,0)),1.75,1.85)
two('m_kneel','Down on one knee for you','bea',P_('cheek','low2','rel','st',74,(0,18,0)),'eli',P_('offer','offer','half','kneel',-80,(0,-22,0)),3.0,3.2)
two('m_sitback','Sitting back to back','cy',P_('knee','knee','up','up',-82,(24,-8,0),lean=6),'eli',P_('knee','knee','up','up',82,(-24,-8,0),lean=6),1.15,1.2)
two('m_whisper','Tell a secret','bea',P_('kiss','relax','rel','st',58,(0,0,0),lean=8),'dan',P_('pocket','pocket','rel','st',-14,(-26,10,-6)),1.45,1.6)
two('m_openarms','Run into my arms','ana',P_('offer','offer','runF','runB',74,(0,-8,0),lean=6),'eli',P_('offer','offer','wide','wide',-62,(-6,4,0)),3.5,3.3)

month('2027-03','City walk')
one('m_cross','Crossing the street',c_,'bea',P_('swingF','swingB','trailw','walkw',52,(-46,-2,0)))
one('m_coatwalk','Striding, hands in pockets',c_,'dan',P_('pocket','pocket','walkw','trailw',34,(-30,0,0)))
one('m_lamppost','Lean on a lamp post',a,'eli',P_('shoulderH','pocket','cross2','st',-14,(20,0,0),side=-6))
one('m_bagback','Bag over the shoulder',a,'cy',P_('bag','pocket','rel','st',28,(-34,-4,0)))
one('m_hail','Hailing a taxi',a,'ana',P_('up','low2','rel','st',38,(-10,-8,0)))
one('m_shoelace','Tying a shoelace',b_,'dan',P_('tie','tie','half','kneel',62,(-18,24,0),lean=34))
one('m_window','Looking in a shop window',a,'bes',P_('shade','relax','rel','st',118,(24,6,0),lean=10))
one('m_curb','Sitting on the curb',b_,'eli',P_('elbowknee','elbowknee','sitlow','sitlow',30,(-20,2,0),lean=22))
one('m_steps','Coming down the steps',c_,'ana',P_('swingB','low2','ball','step',18,(-10,14,0)))
one('m_glance','Glance back mid-step',c_,'dan',P_('swingB','swingF','walkw','trailw',122,(58,0,0),twist=14))

month('2027-04','Take a seat')
one('m_cup','Coffee in both hands',b_,'bes',P_('clap','clap','sit','sitb',28,(-18,8,0)))
one('m_read','Reading',b_,'ana',P_('book','book','sitx','sit',38,(-20,24,0)))
one('m_backward','Chair turned around',b_,'dan',P_('foldU','foldD','sitw','sitw',0,(12,0,0),lean=14))
one('m_edge','On the edge of the seat',b_,'bea',P_('prop','prop','sitb','sitb',34,(-28,-4,0),lean=10))
one('m_onekneeup','One knee up',b_,'eli',P_('kneeUp','prop','bendk','sitf',48,(-34,-2,0),lean=-6))
one('m_lookoff','Looking out the window',b_,'cy',P_('chinknee','lap','sit','sitf',72,(12,-4,0),lean=18))
one('m_laughseat','Laughing in a chair',b_,'bea',P_('collar','lap','sitx','sit',20,(-14,-18,8),lean=-8))
one('m_armback','Arm over the backrest',b_,'eli',P_('lap','bench','sit','sitw',-26,(24,-2,0)))
one('m_forward','Lean in, hands together',b_,'ana',P_('elbowknee','elbowknee','sit','sit',4,(0,-8,0),lean=30))
one('m_sidecurl','Curled up on the sofa',b_,'cy',P_('lap','hair','sideA','sideB',22,(-6,4,-10)))

month('2027-05','Celebrate')
one('m_captoss','Throw your cap',c_,'ana',P_('fist','low','rel','tip',18,(0,-22,0)))
one('m_flex','Show your muscles',a,'dan',P_('flex','flex','wide','wide',0,(0,-4,0)))
one('m_onefist','Fist in the air',a,'cy',P_('fist','hip','wide','wide',14,(-8,-12,0)))
one('m_heart','Heart overhead',a,'bea',P_('crown','crown','rel','st',0,(0,-4,0)))
one('m_kiss','Blow a kiss',a,'cy',P_('kiss','hip','rel','st',24,(-16,0,8)))
one('m_shrug','Who, me?',a,'eli',P_('shrug','shrug','wide','st',0,(0,-2,10)))
one('m_clap','Clapping',a,'bes',P_('clap','clap','rel','st',16,(-10,-6,-6)))
one('m_toast','Raise a glass',a,'dan',P_('lift','pocket','rel','st',26,(-14,-8,0)))
one('m_tuck','Tuck jump',c_,'bea',P_('vee','vee','tuck','tuck',58,(-36,-10,0)))
two('m_carryhand','Hands up together','ana',P_('fist','hip','rel','st',4,(8,-10,0)),'eli',P_('hip','fist','st','rel',-4,(-8,-10,0)),2.15,2.25)

month('2027-06','By the sea')
one('m_front','On your front, feet up',b_,'ana',lie('floorprop','floorprop','lieup','lieup',74,82,46,(-26,-16,0)))
one('m_sun','Face to the sun',b_,'bea',P_('prop','prop','bendk','long',62,(-10,-30,0),lean=-24))
one('m_wade','Stepping into the water',c_,'bea',P_('low','low','step','ball',44,(-18,20,0)))
one('m_shells','Picking up a shell',b_,'bes',P_('knee','tie','squat','ball',44,(-14,20,0),lean=30))
one('m_splash','Kick the water',c_,'dan',P_('low','wide','kick','ball',32,(-10,0,0),lean=-4))
one('m_hairwind','Wind in your hair',a,'ana',P_('hair','relax','cross2','st',64,(-20,-10,0)))
one('m_horizon','Watching the waves',b_,'eli',P_('hug','hug','up','up',150,(22,0,0),lean=14))
one('m_beachrun','Run with arms out',c_,'bea',P_('wide','wide','runF','runB',48,(-24,-10,0)))
one('m_kneelsand','Kneeling, hands in lap',b_,'bea',P_('lap','lap','heel','heel',0,(12,0,0)))
one('m_sideheel','One knee down, chin up',b_,'ana',P_('knee','relax','bendk','heel',36,(-24,-12,0)))

month('2027-07','Dance floor')
one('m_plie','Deep bend',c_,'cy',P_('crown','wide','plie','plie',0,(16,-4,0)))
one('m_arabesque','Leg behind you',c_,'ana',P_('reach','low','st','arab',78,(0,-8,0),lean=22))
one('m_disco','Point to the ceiling',c_,'dan',P_('vee','hip','side','ball',0,(20,-10,0),hips=-8))
one('m_sway','Sway',c_,'bea',P_('crown','hip','rel','ball',10,(-12,0,10),hips=10,side=8))
one('m_robot','Robot arms',c_,'eli',P_('flex','robotdown','wide','toe',0,(0,0,0)))
one('m_slide','Slide to the side',c_,'cy',P_('low','fist','side','ball',0,(26,-4,0),side=10))
one('m_snap','Snap your fingers',c_,'dan',P_('clap','offer','toe','st',22,(-18,0,8),hips=6))
one('m_lowdance','Get low',c_,'bes',P_('low','offer','squat','squat',24,(-20,-6,0),lean=20))
two('m_kickline','Kick line','ana',P_('round','hip','kick','st',20,(-6,-6,0)),'dan',P_('hip','round','kick','st',20,(-10,-6,0)),1.6,1.6)
two('m_partners','Dance hand in hand','ana',P_('offer','low','toe','st',46,(-6,-4,0)),'dan',P_('low','offer','st','toe',-46,(6,-4,0)),2.9,3.1)
assert all(len(x[2])==10 for x in M),[(x[0],len(x[2])) for x in M]
IDS=[i for x in M for i in x[2]]
assert len(set(IDS))==60
