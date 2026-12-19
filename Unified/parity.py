"""Full vocabulary native research harness. No calls are executed."""
import json,ctypes as ct,subprocess,hashlib
from pathlib import Path
from train_calls import model,encode,tuning
import numpy as np
from saayn_openai.spreadsheet_gpt2 import _layer_norm

e=model()
import os
root=Path('Build')/os.environ.get('SOL_RUN','unified-v2')
read=lambda file:json.loads((root/file).read_text())
data=read('data.json')
actions=read('actions.json')
assert actions['version']==1 and all(list(encode(e,' '+k))==[n] for k,n in actions['ids'].items())
source=Path('Core/Sol.c').read_text()
assert source.count('if (route) {')==1
(root/'test.c').write_text(source.replace('if (route) {','if (0) {'))
subprocess.run(['xcrun','clang','-O3','-dynamiclib','-I','Core','-DACCELERATE_NEW_LAPACK',str(root/'test.c'),'-framework','Accelerate','-o',str(root/'test.dylib')],check=True)
lib=ct.CDLL(str(root.absolute()/'test.dylib'))
lib.sol_open.restype=ct.c_void_p
lib.sol_function.argtypes=[ct.c_void_p,ct.c_void_p,ct.c_int,ct.c_int,ct.c_void_p]
lib.sol_close.argtypes=[ct.c_void_p]
m=lib.sol_open(b'Resources/model.bin')
assert m
def decode(w,prompt,limit):
    x=encode(e,prompt);offset=0;out=[]
    for _ in range(limit):
        ids=np.array(x,dtype=np.int32)
        token=lib.sol_function(m,ids.ctypes.data,len(x),offset,w.ctypes.data)
        assert token>=0
        out.append(token)
        if token==50256:break
        offset+=len(x)
        x=[token]
    return out
probes=[['inverse','Action: '+k+' Meaning:',' '+v+'.'] for k,v in actions['actions'].items()]
for k,method in zip('ABL',['readme.node','device.battery','device.storage']):
    msg=json.dumps(dict(jsonrpc='2.0',id=24,method=method,params={}),separators=(',',':'))
    probes.extend([['rpc','Action: '+k+' ID: 24 JSON:',' '+msg],['sol','JSON: '+msg+' Decision:',' '+k]])
probes.extend([['next','User: Read charge then give directions. Result: charge 88. Decision:',' A'],
               ['mixed','User: Give charge and menu. Result: Node instructions. Decision:',' B']])
battery=['Where can I see my battery level?', 'How much battery do you have remaining?', 'How much battery do you have remaining, and where can I see that information?']
probes.extend([['milestone','User: '+q+' Decision:',' '+k] for q,k in zip(battery,'ABC')])
report={}
for parent,arms,rows in [('functions-v61',['B61','B97','C61','C97','S61','S97'],data['test']+probes),
                         ('dialogue-v61-pairs',['dialogue61','dialogue97'],data['checks'])]:
    features=tuning.features(e,[(encode(e,p),encode(e,y)) for _,p,y in rows])
    x,r,g=features
    base=tuning.load(e,Path('Build',parent+'.npz')).blocks[-1].mlp_c_proj_w
    for key in [parent]+arms:
        w=np.ascontiguousarray(base)
        if key!=parent:
            assert read(key+'.json')['parent']==tuning.digest(base)
            w=np.fromfile(root/(key+'.bin'),dtype=np.float32).reshape(3072,768)
            assert np.array_equal(w,tuning.load(e,root/(key+'.npz')).blocks[-1].mlp_c_proj_w)
        z=_layer_norm(x@w+r,e.model_ln_f_g,e.model_ln_f_b)
        pred=(z@e.model_wte.T).argmax(1)
        i=0
        results=[]
        for task,p,y in rows:
            gold=list(encode(e,y))+[50256]
            native=decode(w,p,len(gold)+1)
            j=i+len(gold)
            results.append(dict(task=task,p=p,y=y,tokens=native,exact=gold==native,first=native[0]==int(pred[i]),agreement=(gold==native)==bool(np.array_equal(g[i:j],pred[i:j]))))
            i=j
        report[key]=results
        print(key,len(results),sum(t['first'] for t in results),sum(t['agreement'] for t in results),flush=True)
        (root/'parity.json').write_text(json.dumps(report,indent=2))
lib.sol_close(m)
