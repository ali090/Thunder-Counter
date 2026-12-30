#!/usr/bin/env python3
"""Convert a KHR_mesh_quantization glb (Meshy export) to plain float glb that Godot can import."""
import json, struct, sys
import numpy as np
CT = {5120:('b',1),5121:('B',1),5122:('h',2),5123:('H',2),5125:('I',4),5126:('f',4)}
NC = {'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}
def read_acc(j, binb, ai):
    a = j['accessors'][ai]; bv = j['bufferViews'][a['bufferView']]
    fmt, sz = CT[a['componentType']]; n = NC[a['type']]
    stride = bv.get('byteStride') or sz*n
    off = bv.get('byteOffset',0) + a.get('byteOffset',0)
    out = np.empty((a['count'], n), dtype=np.dtype(fmt).newbyteorder('<'))
    raw = np.frombuffer(binb, dtype=np.uint8)
    for i in range(n):
        idx = off + np.arange(a['count'])*stride + i*sz
        buf = np.stack([raw[idx+k] for k in range(sz)],1).copy().reshape(-1)
        out[:,i] = np.frombuffer(buf.tobytes(), dtype=np.dtype(fmt).newbyteorder('<'))
    return out
def main(src, dst):
    d = open(src,'rb').read()
    jl = struct.unpack('<I', d[12:16])[0]
    j = json.loads(d[20:20+jl])
    p = 20+jl; bl = struct.unpack('<I', d[p:p+4])[0]; binb = d[p+8:p+8+bl]
    # node scale per mesh (bake into positions)
    mscale = {}
    for nd in j['nodes']:
        if 'mesh' in nd:
            if 'scale' in nd: mscale[nd['mesh']] = np.array(nd['scale'])
            elif 'matrix' in nd:
                m = np.array(nd['matrix']).reshape(4,4).T; mscale[nd['mesh']] = np.array([np.linalg.norm(m[:3,i]) for i in range(3)])
            nd.pop('scale', None)
            if 'matrix' in nd and np.allclose(nd['matrix'], np.eye(4).T.flatten()) is False: pass
    newbin = bytearray(binb)
    cache = {}
    for mi, m in enumerate(j['meshes']):
        sc = mscale.get(mi, np.ones(3))
        for prim in m['primitives']:
            for name, ai in list(prim['attributes'].items()):
                a = j['accessors'][ai]
                if a['componentType'] == 5126 and not (name=='POSITION' and mi in mscale and not np.allclose(sc,1)): continue
                key = (ai, tuple(sc) if name=='POSITION' else None)
                if key not in cache:
                    arr = read_acc(j, binb, ai).astype(np.float64)
                    if a.get('normalized'):
                        c = a['componentType']
                        arr = {5120:np.maximum(arr/127.0,-1),5121:arr/255.0,5122:np.maximum(arr/32767.0,-1),5123:arr/65535.0}[c]
                    if name == 'POSITION': arr = arr*sc
                    arr = arr.astype('<f4')
                    while len(newbin)%4: newbin.append(0)
                    off = len(newbin); newbin += arr.tobytes()
                    j['bufferViews'].append({'buffer':0,'byteOffset':off,'byteLength':arr.nbytes})
                    na = {'bufferView':len(j['bufferViews'])-1,'componentType':5126,'count':a['count'],'type':a['type']}
                    if name=='POSITION': na['min']=arr.min(0).tolist(); na['max']=arr.max(0).tolist()
                    j['accessors'].append(na); cache[key] = len(j['accessors'])-1
                prim['attributes'][name] = cache[key]
    j['buffers'][0]['byteLength'] = len(newbin)
    for k in ('extensionsUsed','extensionsRequired'):
        if k in j:
            j[k] = [e for e in j[k] if e != 'KHR_mesh_quantization']
            if not j[k]: del j[k]
    js = json.dumps(j, separators=(',',':')).encode()
    while len(js)%4: js += b' '
    while len(newbin)%4: newbin.append(0)
    total = 12 + 8+len(js) + 8+len(newbin)
    open(dst,'wb').write(struct.pack('<4sII',b'glTF',2,total)+struct.pack('<II',len(js),0x4E4F534A)+js+struct.pack('<II',len(newbin),0x004E4942)+bytes(newbin))
    print(src,'->',dst,len(d)//1024,'KB ->',total//1024,'KB')
main(sys.argv[1], sys.argv[2])
