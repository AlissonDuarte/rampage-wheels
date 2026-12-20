"""Extração da malha original (um primitivo com posições e índices)."""
from pathlib import Path
import numpy as np
import json, struct, sys
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
s=Path(sys.argv[1]).read_bytes()
n=struct.unpack_from('<I',s,12)[0]
j=json.loads(s[20:20+n])
def read(i,dtype):
    a=j['accessors'][i]
    v=j['bufferViews'][a['bufferView']]
    return np.frombuffer(s,dtype,3*a['count'] if dtype=='f' else a['count'],28+n+v.get('byteOffset',0)+a.get('byteOffset',0)).reshape(-1,3)
p=j['meshes'][0]['primitives'][0]
V=read(p['attributes']['POSITION'],'f')
T=read(p['indices'],'i')
lab=connected_components(coo_matrix((np.ones(3*len(T),np.int8),(T.ravel(),T[:,[1,2,0]].ravel())),shape=(len(V),)*2),directed=False)[1]
print(len(V),len(T),lab.max()+1)
for i in np.bincount(lab).argsort()[::-1][:20]:
    v=V[lab==i]
    print(i,len(v),v.min(0).round(4),v.max(0).round(4))
np.savez('original.npz',V=V,T=T,lab=lab)