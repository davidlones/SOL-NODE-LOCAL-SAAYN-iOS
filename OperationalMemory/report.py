"""Aggregate without retaining raw prompts, weights or user content in Git."""
from events import ROOT
from collections import Counter
import json

def read(name):
    return json.loads((ROOT/(name+'.json')).read_text())

def aggregate():
    events=list(map(json.loads,(ROOT/'events.jsonl').read_text().splitlines()))
    result={'next':{},'closed_loop':{},'dialogue':{},'parity':{}}
    summary=read('summary')
    result['dialogue']={k:v for k,v in summary.items() if k.startswith('dialogue-')}
    for seed in ('61','97'):
        for kind in ('history','state'):
            for prefix in ('','long-','slot-'):
                name=prefix+kind+seed
                if prefix=='slot-':
                    m=read(name)
                    rows=m['records']
                    config=m['metrics']
                else:
                    config=read(name)
                    rows=read(kind+'-'+name)
                scores={}
                for group in ['train','dev','pair','rename','opcode','order','triple']:
                    counts=Counter()
                    for e,r in zip(events,rows,strict=True):
                        assert e['id']==r['id']
                        if e['split']!=group: continue
                        correct=r['correct'] if prefix=='slot-' else e['action']==r['guess']
                        counts['total']+=1
                        counts['hits']+=int(correct)
                        counts[e['namespace']]+=int(correct)
                        counts['complete']+=int(e['status']['finished'])
                        stop=r['guess'] in ('done','Mu',3)
                        counts['premature']+=int(stop and not e['status']['finished'])
                        counts['overrun']+=int(not stop and e['status']['finished'])
                    scores[group]=counts
                result['next'][name]=dict(scores=scores,selected=config['best_epoch'],
                                         parent=config['parent'],weights=read(name)['trained'])
    for file in ['native-summary','slots-summary']:
        data=read(file)
        result['parity'].update(data['parity'])
        result['closed_loop'].update(data['metrics'])
    return result

if __name__=='__main__':
    result=aggregate()
    (ROOT/'results.json').write_text(json.dumps(result,indent=2)+'\n')
    for k,v in result['next'].items():
        print(k,v['selected'],dict(v['scores']['pair']))
    print('parity',result['parity'])
