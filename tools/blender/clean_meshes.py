"""Удаление нулевых треугольников в индексированных GLB без изменения имен, UV, скининга и клипов."""
from pathlib import Path
import numpy as np
import json,struct
for f in (Path(__file__).resolve().parents[2]/'assets/models').glob('*.glb'):
 b=f.read_bytes();l=struct.unpack_from('<I',b,12)[0];g=json.loads(b[20:20+l]);b=bytearray(b[28+l:])

 def arr(i):
  a=g['accessors'][i];v=g['bufferViews'][a['bufferView']];return np.frombuffer(b,dtype={5126:'f',5123:'H',5125:'I',5121:'B'}[a['componentType']],count=a['count']*(3 if a['type']=='VEC3' else 1),offset=v.get('byteOffset',0)+a.get('byteOffset',0))
 bad=flip=cnt=0
 for m in g.get('meshes',[]):
  for q in m['primitives']:
   cnt+=1
   xyz=arr(q['attributes']['POSITION']).reshape(-1,3);idx=arr(q['indices']).reshape(-1,3);x,y,z=xyz[idx].transpose((1,0,2));n=np.cross(y-x,z-x);bad+=(np.linalg.norm(n,axis=1)<1e-10).sum()
   keep=np.linalg.norm(n,axis=1)>=1e-10
   if not keep.all():
    compact=idx[keep].reshape(-1).copy()
    assert len(compact)>0
    a=g['accessors'][q['indices']]
    idx.reshape(-1)[:len(compact)]=compact
    a.update(count=len(compact),min=[int(compact.min())],max=[int(compact.max())])
 if bad:
  data=json.dumps(g,separators=(',',':')).encode()
  data+=b' '*(-len(data)%4)
  f.write_bytes(struct.pack('<4sIII4s',b'glTF',2,28+len(data)+len(b),len(data),b'JSON')+data+struct.pack('<I4s',len(b),b'BIN\0')+b)
  print(f.name,bad)
