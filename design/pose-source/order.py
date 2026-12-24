import sys,json,re,glob;sys.path[:0]=['/tmp/w/p','/tmp/w/s']
import lib
FREE='hip cross walk floor hair couple pocket dance step wall'.split()
T={}
for f in glob.glob('/tmp/w/p/t?.json')+glob.glob('/tmp/w/p/two?.json'): T.update({k:v for k,v in json.load(open(f)).items()}) if 'two' not in f else None
for f in glob.glob('/tmp/w/p/two?.json'): T.update(json.load(open(f)))
g={k:[i for i in lib.S if lib.S[i][1]==k and i not in FREE] for k in lib.G}
rest=[];n={k:len(v) for k,v in g.items()};tot=sum(n.values());c={k:0 for k in g}
for j in range(tot):   # spread the four groups evenly through the list
    k=max((k for k in g if c[k]<n[k]),key=lambda k:(j+1)*n[k]/tot-c[k]);rest.append(g[k][c[k]]);c[k]+=1
def comp(d):
    d=re.sub(r'-?\d+\.?\d*',lambda m:str(round(float(m[0]))),d)
    return d
out=[]
for i in FREE+rest:
    q=T[i];t,gr,_=lib.S[i];o=dict(id=i,title=t,group=gr,free=i in FREE,w=q['w'],h=q['h'],outline=comp(q['s']))
    for a,b in(('t','top'),('b','bottom'),('t2','top2'),('b2','bottom2'),('f','shoes'),('r','hair')):
        if q.get(a): o[b]=comp(q[a])
    out.append(o)
assert len(out)==100==len({o['id'] for o in out})==len({o['title'] for o in out})
json.dump(out,open('/home/user/pose-guide-ios/App/Resources/poses.json','w'),separators=(',',':'),ensure_ascii=False)
print(len(out),len(json.dumps(out))//1024,'KB',{k:sum(o['free'] and o['group']==k for o in out) for k in lib.G})
