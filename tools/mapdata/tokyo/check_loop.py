# Can a car stay on the expressway for ever, and does the inner circular close in both directions?
import sys,json,struct; sys.path.insert(0,'/Users/boop/code/endless-drive/tools/mapdata/tokyo')
from common import *; import compression.zstd as zstd, pickle
from collections import deque
ix=json.load(open(OUT+'/lanes.json'))['lanes']; b=zstd.decompress(open(OUT+'/lanes.bin','rb').read()[ix[0]:ix[0]+ix[1]]); q=4; L={}
for i in range(struct.unpack_from('<I',b,0)[0]):
    n=struct.unpack_from('<I',b,q)[0]; nm=b[q+4:q+4+n].decode(); q+=4+n+(-n%4); l=struct.unpack_from('<I',b,q)[0]; L[nm]=b[q+4:q+4+l]; q+=4+l+(-l%4)
I=lambda k:np.frombuffer(L[k],'<i4'); P=np.frombuffer(L['points'],'<f4').reshape(-1,3); st,ns,nx=I('start'),I('next_start'),I('next'); x0=json.load(open(OUT+'/extra.json'))['first_x_lane']; N=len(st)-1
print('lanes',N,'expressway',N-x0,'dead ends',sum(ns[i]==ns[i+1] for i in range(N)),'expressway dead ends',sum(ns[i]==ns[i+1] for i in range(x0,N)))
adj={i:[int(j) for j in nx[ns[i]:ns[i+1]] if j>=x0] for i in range(x0,N)}
# lanes from which one can stay on the expressway for ever: peel off those that must leave
alive=set(adj); ch=True
while ch:
    ch=False
    for i in list(alive):
        if not any(j in alive for j in adj[i]): alive.discard(i); ch=True
print('can stay on the expressway for ever from',len(alive),'lanes')
gap=[math.dist(P[st[i+1]-1],P[st[j]]) for i in range(N) for j in nx[ns[i]:ns[i+1]]]; gx=[math.dist(P[st[i+1]-1],P[st[j]]) for i in range(x0,N) for j in nx[ns[i]:ns[i+1]]]; print('joint gap max m: all %.2f, expressway %.2f'%(max(gap),max(gx)))
# loop: shortest closed drive round the palace (winding number +-1 about the palace centre)
c=np.array(proj(139.7528,35.6780)); L2={i:float(np.linalg.norm(np.diff(P[st[i]:st[i+1]],axis=0),axis=1).sum()) for i in range(x0,N)}
def turn(i):
    a=np.unwrap(np.arctan2(P[st[i]:st[i+1],2]-c[1],P[st[i]:st[i+1],0]-c[0])); return float(a[-1]-a[0])
import heapq
W={i:turn(i) for i in adj}
for sg,nm in ((1,'clockwise'),(-1,'anticlockwise')):
    best=None
    for s in [i for i in alive if abs(P[st[i]][0]-c[0])<120 or abs(P[st[i]][2]-c[1])<120][:60]:
        D={(s,0):0}; h=[(0,s,0,0.0)]
        while h:
            d,i,w,a=heapq.heappop(h)
            if d>40000: break
            if i==s and d>0 and abs(a*sg-2*math.pi)<.8: best=min(best or 1e9,d); break
            for j in adj[i]:
                a2=a+W[i]; k=(j,round(a2/ .5))
                if a2*sg<-1.6 or a2*sg>7.5: continue
                if d+L2[i]<D.get(k,1e9): D[k]=d+L2[i]; heapq.heappush(h,(d+L2[i],j,k[1],a2))
    print(nm,'loop round the palace:', 'none' if best is None else '%.1f km'%(best/1000))
