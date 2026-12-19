"""Score greedy prefixes exactly, sharing frozen features across projections."""
from learn import rows, ROOT, base, token, labels, load, write, tuning, np, encode, features
from events import LABELS, CODES, prompts
from saayn_openai.spreadsheet_gpt2 import _layer_norm
from collections import defaultdict
import json, sys, time

def matrix(m):
    return m.blocks[-1].mlp_c_proj_w

def scores(x,r,w,vocab):
    h=_layer_norm(x@w+r,base.model_ln_f_g,base.model_ln_f_b)
    return h@vocab.T

def build(name):
    is_route=name!='dialogue'
    cases=rows('events' if is_route else 'dialogue')
    inputs={}
    index=[]
    for e in cases:
        prompt=e[name] if is_route else e['prompt']
        target=e['action'] if is_route else e['answer']
        if prompt not in inputs:
            inputs[prompt]=(len(inputs),target)
        i,old=inputs[prompt]
        assert old==target
        index.append(i)
    # Accurate first error and exact string incl. EOS, without rewarding tokens after an error.
    grouped=[features(q,t) for q,(_,t) in inputs.items()]
    x,r,y=[np.concatenate(items) for items in zip(*grouped)]
    ends=np.cumsum([len(arr[2]) for arr in grouped])
    np.savez(ROOT/(name+'-features.npz'),x=x,r=r,y=y,ends=ends,index=index)
    print(name,len(inputs),len(cases),flush=True)

def measure(name):
    route=name!='dialogue'
    cases=rows('events' if route else 'dialogue')
    with np.load(ROOT/(name+'-features.npz')) as d:
        x,r,y,ends,index=(d[k] for k in ['x','r','y','ends','index'])
    begins=np.r_[0,ends[:-1]]
    models={'base':load('route' if route else 'dialogue')}
    for seed in ([61,97] if route else [61]):
        key=name+str(seed)
        models[key]=tuning.load(base,ROOT/(key+'.npz'))
        if route: models['long-'+key]=tuning.load(base,ROOT/('long-'+key+'.npz'))
    vocab=base.model_wte[labels+[50256]] if route else base.model_wte
    for model,m in models.items():
        pred=np.concatenate([scores(x[i:i+128],r[i:i+128],matrix(m),vocab).argmax(1)
                             for i in range(0,len(y),128)])
        if route: pred=np.array(labels+[50256])[pred]
        results=[]
        for e,i in zip(cases,index):
            j,k=begins[i],ends[i]
            output=pred[j:k]
            item=dict(id=e['id'],correct=bool(np.array_equal(output,y[j:k])),
                      initial=int(output[0]),first_error=next((z for z,(a,b) in enumerate(zip(output,y[j:k])) if a!=b),None))
            if route:
                t=int(output[0])
                item['guess']=LABELS[labels.index(t)] if t!=50256 else '<eos>'
            results.append(item)
        write(name+'-'+model+'.json',results)

def summary():
    data={}
    for arm in ['history','state','dialogue']:
        routing=arm!='dialogue'
        cases=rows('events' if routing else 'dialogue')
        for name in ['base',arm+'61']+([arm+'97','long-'+arm+'61','long-'+arm+'97'] if routing else []):
            out=json.loads((ROOT/(arm+'-'+name+'.json')).read_text())
            key=arm+'-'+name
            groups=defaultdict(list)
            for e,p in zip(cases,out,strict=True):
                assert e['id']==p['id']
                bucket=e['split']
                groups[bucket].append((e,p))
                detail=e['namespace'] if routing else e['task']
                groups[bucket+'/'+detail].append((e,p))
                if bucket=='pair' and routing:
                    groups['case/'+e['kind']].append((e,p))
            data[key]={}
            for group,items in groups.items():
                result=dict(n=len(items),exact=sum(p['correct'] for e,p in items))
                if routing:
                    done=[p for e,p in items if e['status']['finished']]
                    result.update(finished=len(done),overcall=sum(not p['correct'] for p in done),
                        early=sum(p['guess']==CODES[e['namespace']][-1] and not e['status']['finished'] for e,p in items),
                        action=sum(p['guess']==e['action'] for e,p in items))
                data[key][group]=result
            if routing:
                # Success means every greedy choice incl. STOP along the only correct trajectory.
                for group in ['pair','rename','opcode']:
                    chains=defaultdict(list)
                    for e,p in groups[group]:
                        path=['empty','first','complete']
                        if e['kind'] in path: chains[e['id'].rsplit('-',1)[0]].append(p['correct'])
                    assert all(len(x)==len(path) for x in chains.values())
                    data[key][group]['paths']=[sum(all(x) for x in chains.values()),len(chains)]
            else:
                for group in ['pair','triple']:
                    flips=defaultdict(list)
                    for e,p in groups[group+'/fact']:
                        if '-first-' in e['id']: flips[e['id'][:-2]].append(p['correct'])
                    assert all(len(x)==2 for x in flips.values())
                    data[key][group]['flips']=[sum(all(x) for x in flips.values()),len(flips)]
    write('summary.json',data)

if __name__=='__main__':
    if sys.argv[1]=='features':
        for arm in ['history','state','dialogue']: build(arm)
    else:
        for arm in ['history','state','dialogue']: measure(arm)
        summary()
