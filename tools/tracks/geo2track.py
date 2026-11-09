import json, math, sys
import numpy as np
def load_geo(path):
    g=json.load(open(path)); f=g['features'][0]; c=np.array(f['geometry']['coordinates'],float)
    lat0=c[:,1].mean(); x=(c[:,0]-c[:,0].mean())*111320*math.cos(math.radians(lat0)); y=(c[:,1]-c[:,1].mean())*110540
    return np.c_[x,y], f['properties']
def resample(p,n):
    p=np.vstack([p,p[:1]]) if np.linalg.norm(p[0]-p[-1])>1e-6 else p
    d=np.r_[0,np.cumsum(np.linalg.norm(np.diff(p,axis=0),axis=1))]; t=np.linspace(0,d[-1],n,endpoint=False)
    return np.c_[np.interp(t,d,p[:,0]),np.interp(t,d,p[:,1])], d[-1]
if __name__=='__main__':
    j=json.load(open(sys.argv[1])); P=np.array(j['points']); print(len(P), P.min(0), P.max(0), j.get('lapLengthMeters'))
    p,props=load_geo(sys.argv[2]); print(props, len(p))
    q,L=resample(p,len(P)); q=q-(q.max(0)+q.min(0))/2; s=(P.max(0)-P.min(0))[0]/(q.max(0)-q.min(0))[0]; q*=s
    print('first', P[:2], q[:2], 'ratio', (P.max(0)-P.min(0)), (q.max(0)-q.min(0)))
