"""Use original SAAYN feature boundary; no corresponding live tool dispatch."""
from events import ROOT,LABELS,write
from train_calls import model,encode,tuning
from copy import copy
from pathlib import Path
from functools import lru_cache
import sys, json, time, hashlib, resource
import numpy as np

def rows(stem):
    manifest=json.loads(Path(__file__).with_name('manifest.json').read_text())
    data=(ROOT/(stem+'.jsonl')).read_bytes()
    assert hashlib.sha256(data).hexdigest()==manifest[stem]['sha256']
    return list(map(json.loads,data.splitlines()))

base=model()
def load(which):
    return tuning.load(base,Path('Build')/('functions-v61.npz' if which=='route' else 'dialogue-v61-pairs.npz'))
def token(word):
    (t,)=encode(base,' '+word)
    return t
labels=[token(w) for w in LABELS]
assert len(set(labels))==len(LABELS)
def features(prompt,target):
    p,a=encode(base,prompt),encode(base,' '+target)
    assert len(p)<=336
    x,r,y=tuning.features(base,[(p,a)])
    assert list(y)==[*a,50256] and len(x)==len(a)+1
    return x,r,y

def train(name,seed,long=False):
    start=time.monotonic()
    route=name!='dialogue'
    parent=load('route' if route else 'dialogue')
    proxy=copy(parent)
    dataset=rows('events' if route else 'dialogue')
    if route:
        vocab=labels+[50256]
        proxy.model_wte=base.model_wte[vocab]
    def batch(split):
        parts=[features(e[name],e['action']) if route else features(e['prompt'],e['answer'])
               for e in dataset if e['split']==split]
        x,r,y=[np.concatenate(v) for v in zip(*parts)]
        if route: y=np.array([vocab.index(t) for t in y])
        return x,r,y
    tr,dev=batch('train'),batch('dev')
    for s in seed:
        key=("long-" if long else "")+name+str(s)
        path=ROOT/(key+'.npz')
        if path.exists(): raise FileExistsError(path)
        t=time.monotonic()
        w,m=tuning.fit(proxy,tr,dev,epochs=(112 if long else 28) if route else 18,
                       lr=(.00055 if long else .00028) if route else .00022,seed=s,batch_size=64)
        m.update(parent=tuning.digest(parent.blocks[-1].mlp_c_proj_w),
                 targets=len(tr[2]),fit_seconds=time.monotonic()-t,
                 max_rss=resource.getrusage(resource.RUSAGE_SELF).ru_maxrss)
        tuning.save(base,w,m,path)
        recovered=tuning.load(base,path)
        assert np.array_equal(recovered.blocks[-1].mlp_c_proj_w,w)
        w.tofile(ROOT/(key+'.bin'))
        write(key+'.json',dict(m,trained=tuning.digest(w)))
        print('SAVED',key,m['best_epoch'],m['targets'],time.monotonic()-start,flush=True)

if __name__=='__main__':
    if sys.argv[1] in ('route','long'):
        for kind in ['history','state']: train(kind,[61,97],sys.argv[1]=='long')
    elif sys.argv[1]=='dialogue': train('dialogue',[61])
    else: raise ValueError('route or dialogue')
