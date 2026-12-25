import sys; sys.path.insert(0,'/Users/boop/code/endless-drive/tools/mapdata/tokyo')
import pickle; from common import *
X=pickle.load(open(CACHE+'/x.pkl','rb')); ch=X['ch']
for a in sys.argv[1:]:
    x,z=map(float,a.split(',')); print('==',x,z)
    for i,c in enumerate(ch):
        d=np.hypot(*(c['p']-[x,z]).T)
        if d.min()<9:
            k=int(d.argmin()); n=len(d); print(' ',i,c['w'][k]['name'] or 'ramp',c['w'][k]['id'],'G' if c['ghost'] else '','L%d t%d n%d'%(c['t'][-1],c['t'][k],c['n'][k]),'d%.1f'%d.min(),'dir',np.round(c['T'][k],2),'st',[int(s>=0) for s in c['street']],'y@28m',[(round(float(c['y'][j]),1),float(c['lv'][j])) for j in range(max(0,k-14),min(n,k+15),7)],'g %.1f'%c['g'][k])
