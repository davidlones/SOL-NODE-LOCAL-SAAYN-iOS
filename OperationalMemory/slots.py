"""Secondary study. Request position rather than action name, with completion as a separate symbol."""
from learn import *
from events import CODES
from measure import scores,matrix

dataset=rows('events')
positions=[' A',' B',' C',' done']
vocab=[token(x.strip()) for x in positions]+[50256]
parent=load('route')
proxy=copy(parent)
proxy.model_wte=base.model_wte[vocab]
def slot(e):
    s=e['status']
    return s['requested'].index(s['next']) if not s['finished'] else 3

for kind in ['history','state']:
    # Input states at the next-decision boundary are invariant under replacing
    # the subsequent target token. Recompute the EOS rows for training.
    def batch(split):
        cache={}
        items=[]
        for e in dataset:
            if e['split']!=split: continue
            prompt=e[kind]
            if prompt not in cache:
                cache[prompt]=features(prompt,positions[slot(e)].strip())
            items.append(cache[prompt])
        x,r,y=(np.concatenate(a) for a in zip(*items))
        return x,r,np.array([vocab.index(t) for t in y])
    tr,dev=batch('train'),batch('dev')
    with np.load(ROOT/(kind+'-features.npz')) as d:
        start=np.r_[0,d['ends'][:-1]][d['index']]
        x,r=d['x'][start],d['r'][start]
    for seed in [61,97]:
        key='slot-'+kind+str(seed)
        w,m=tuning.fit(proxy,tr,dev,epochs=112,lr=.00055,seed=seed,batch_size=64)
        m.update(parent=tuning.digest(matrix(parent)),targets=len(tr[2]))
        tuning.save(base,w,m,ROOT/(key+'.npz'))
        w.tofile(ROOT/(key+".bin"))
        predicted=scores(x,r,w,proxy.model_wte).argmax(1)
        records=[dict(id=e['id'],gold=slot(e),guess=int(t),correct=bool(slot(e)==t))
                 for e,t in zip(dataset,predicted,strict=True)]
        write(key+'.json',dict(metrics=m,trained=tuning.digest(w),records=records))
        print('SAVED',key,m['best_epoch'],flush=True)
