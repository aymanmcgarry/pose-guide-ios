"""Writes App/Resources/monthly.json: one entry per month, each with its theme and 10 poses."""
import json,re,glob,lib,monthly
T={}
for f in glob.glob('/tmp/w/p/mo?.json')+glob.glob('/tmp/w/p/mt?.json'): T.update(json.load(open(f)))
comp=lambda d:re.sub(r'-?\d+\.?\d*',lambda m:str(round(float(m[0]))),d)
out=[]
for m,theme,ids in monthly.M:
    P=[]
    for i in ids:
        q=T[i];t,g,_=lib.S[i];o=dict(id=i,title=t,group=g,free=False,w=q['w'],h=q['h'],outline=comp(q['s']))
        for a,b in(('t','top'),('b','bottom'),('t2','top2'),('b2','bottom2'),('f','shoes'),('r','hair')):
            if q.get(a): o[b]=comp(q[a])
        P.append(o)
    out.append(dict(month=m,theme=theme,poses=P))
base=json.load(open('/home/user/pose-guide-ios/App/Resources/poses.json'))
allp=base+[p for m in out for p in m['poses']]
for k in('id','title','outline'): 
    v=[p[k] for p in allp]; d={x for x in v if v.count(x)>1}; assert not d,(k,[x[:40] for x in d])
json.dump(out,open('/home/user/pose-guide-ios/App/Resources/monthly.json','w'),separators=(',',':'),ensure_ascii=False)
import collections
print(len(json.dumps(out))//1024,'KB',collections.Counter(p['group'] for m in out for p in m['poses']),[p['id'] for m in out for p in m['poses'] if not all(p.get(k) for k in('top','bottom','shoes','hair'))])
