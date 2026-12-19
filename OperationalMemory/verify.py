"""Check replay invariants and compare cached native outputs with Python."""
from collections import Counter,defaultdict
from learn import token,base,encode,labels,rows,ROOT,write,tuning,np
from events import prompts, state
import json

def check():
    req=['history','imports']
    ok=('history','red')
    assert state(req,[ok,ok])['pending']==['imports']
    assert state(req,[ok,('node','green')])['pending']==['imports']
    assert state(req,[ok,('imports',None)])['next']=='imports'
    assert state(req,[ok,('history','blue')])['next']=='history'
    assert state(req,[ok,('imports','blue')])['finished']
    assert state(req[::-1],[])['next']=='imports'
    assert state(req[:1],[ok])['finished']
    assert state(req,[('history',None),ok])['pending']==['imports']
    for name,fields in [('events',['state','history']),('dialogue',['prompt'])]:
        samples=rows(name)
        for field in fields:
            train={e[field] for e in samples if e['split']=='train'}
            assert all(e[field] not in train for e in samples if e['split'] not in ['order','train'])
            if field=='state':
                assert all(e[field] in train for e in samples if e['split']=='order')
        if name=='events':
            for e in samples:
                s=e['status']
                assert not set(s['completed'])&set(s['pending'])
                assert set(s['requested'])==set(s['completed'])|set(s['pending'])
                assert len(s['pending'])==0 if s['finished'] else s['next']==s['pending'][0]
                assert 'pending:' not in e['state'].lower()

def greedy(m,prompt,route,slots=False):
    vocab=([token(t) for t in ("A","B","C","done")] if slots else labels)+[50256]
    ids=np.array(encode(base,prompt))
    kv=[]; result=[]
    for _ in range(2 if route else 24):
        scores=m.forward(ids,kv=kv,output_ids=vocab if route else None)
        t=vocab[scores.argmax()] if route else int(scores.argmax())
        result.append(t)
        if t==50256: break
        ids=np.array([t])
    return result

def replay(slots=False):
    stem='slots' if slots else 'native'
    logs=list(map(json.loads,(ROOT/(stem+'.jsonl')).read_text().splitlines()))
    assert len(logs)==(0 if slots else 24)+4*52
    counters=defaultdict(Counter)
    arms={}
    agreement=Counter()
    for obj in logs:
        mode=obj['mode']
        key='dialogue61' if mode=='dialogue' else mode
        if key not in arms:
            arms[key]=tuning.load(base,ROOT/(key+'.npz'))
        m=arms[key]
        if mode=='dialogue':
            counters[mode]['n']+=1
            counters[mode]['exact']+=int(obj['target']==obj['actual'].strip() and obj['stop']=='End of text')
            tokens=greedy(m,obj['prompt'],False)
            assert tokens[-1]==50256 and ''.join(base.id_to_token[t] for t in tokens[:-1])==obj['actual']
            agreement[mode]+=1
        else:
            k=mode+'/'+obj['group']
            counters[k][obj['outcome']]+=1
            if sum(counters[k].values())<=2:
                for prompt,tokens in zip(obj['prompts'],obj['tokens'],strict=True):
                    assert greedy(m,prompt,True,slots)==tokens
                    agreement[mode]+=1
    write(stem+'-summary.json',dict(metrics=counters,parity=agreement))
    print('Native/NumPy checks',agreement)

if __name__=='__main__':
    check()
    replay()
    replay(True)
