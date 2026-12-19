"""Synthetic offline messages. Only the dispatcher can construct observations."""
from pathlib import Path
import json
import hashlib
from collections import Counter

ROOT = Path('Build/v62')
NAMES = {
    'sol': 'history imports search node models'.split(),
    'wire': 'Ko Ve Ra Qi Za'.split(),
    'rename': 'Lu Po Te Mi Fi'.split(),
}
COLORS = 'red green blue gold white'.split()
# The markers are arbitrary, not mnemonic. The same code applies to renamed payloads.
CODES = {
    'sol': ('Requested', 'Received', 'Incomplete', 'Completed', 'Next', 'done'),
    'wire': ('ZOR', 'VEK', 'NUL', 'NIM', 'FEP', 'Mu'),
}
LABELS = [x for alphabet in NAMES.values() for x in alphabet] + ['done', 'Mu']
GROUPS = ['train','dev','pair','rename','order','triple','opcode']
def write(file, obj):
    (ROOT/file).write_text(json.dumps(obj,indent=2)+'\n')

def state(req, observations):
    if not req or len(req)!=len(set(req)):
        raise ValueError('requests must be distinct')
    values={k:set() for k in req}
    for k,color in observations:
        if color is not None and color not in COLORS:
            raise ValueError('unknown observation')
        if k in values and color is not None:
            values[k].add(color)
    completed=[k for k in req if len(values[k])==1]
    pending=[k for k in req if k not in completed]
    return dict(requested=req,completed=completed,pending=pending,
                next=pending[0] if pending else None,finished=not pending,
                conflicts=[k for k in req if len(values[k])>1])

def prompts(namespace, req, observations, swap=False):
    ask,receive,incomplete,complete,next_word,stop=CODES[namespace]
    if swap: ask,receive,incomplete,complete,next_word='BAX','ROV','LUX','PEZ','WIM'
    s=state(req,observations)
    initial=ask+': '+' '.join(req)+'.'
    log=''.join(' '+(receive if v else incomplete)+': '+k+(' '+v if v else '')+'.'
                for k,v in observations)
    summary=' '+complete+':'+''.join(' '+k for k in s['completed'])+'.'
    suffix=' '+next_word+':'
    return {'history':initial+log+suffix,'state':initial+summary+suffix,
            'action':s['next'] or stop,'status':s}

def cases(req,other,index,reverse=False):
    x=req[0]
    one=(x,COLORS[index%5])
    two=(x,COLORS[(index+1)%5])
    bad=(other,COLORS[(index+2)%5])
    yield 'empty',[]
    yield 'first',[one]
    yield 'irrelevant',[bad,one] if not reverse else [one,bad]
    yield 'incomplete',[(x,None)]
    yield 'conflict',[one,two] if not reverse else [two,one]
    if len(req)>1:
        second=(req[1],COLORS[(index+3)%5])
        yield 'second',[second]
        yield 'complete',[one,second] if not reverse else [second,one]
        yield 'duplicate',[one,one]
        yield 'partial',[one,(req[1],None)]
        yield 'other_conflict',[one,second,two] if not reverse else [two,second,one]
    if len(req)==3:
        third=(req[2],COLORS[(index+4)%5])
        yield 'ends',[third,one]
        yield 'all',[second,third,one]

def generate():
    # Split unordered pairs before constructing either order, both codes or any observations.
    for namespace in ['sol','wire']:
        for group in GROUPS:
            if group in ('rename','opcode') and namespace!='wire': continue
            names=NAMES['rename' if group=='rename' else namespace]
            for i in range(5):
                for width in ([1,2] if group=='train' else [3] if group=='triple' else [2]):
                    stride=1 if group in ('train','order') else 2
                    if group=='dev' and i!=0 or group in ('pair','opcode','rename') and i==0:
                        continue
                    for direction in ([1] if width==1 else [1,-1]):
                        req=[names[(i+stride*j)%5] for j in range(width)][::direction]
                        other=next(k for k in names if k not in req)
                        for kind,obs in cases(req,other,i,group=='order'):
                            if group=='order' and kind not in ['irrelevant','conflict','complete','other_conflict']: continue
                            key=f'{namespace}-{group}-{i}-{width}-{direction}-{kind}'
                            yield dict(id=key,namespace=namespace,split=group,kind=kind,
                                       pair=i,observed=obs,**prompts(namespace,req,obs,group=='opcode'))

def dialogue(events):
    # Natural answers receive the actual events. No completion list or hidden state.
    for e in events:
        if e['namespace']!='sol' or e['split'] not in ('train','dev','pair','triple'): continue
        s=e['status']
        desc=e['history'].removesuffix(' Next:')
        if e['kind'] in ('empty','first','second','conflict','complete','irrelevant','all','ends'):
            reply='I still need '+' and '.join(s['pending'])+'.' if s['pending'] else 'All done.'
            yield dict(id=e['id'],split=e['split'],task='pending',
                       prompt='Source: '+desc+' User: What remains? Assistant:',answer=reply)
        if e['kind'] in ('first','incomplete','conflict','irrelevant','complete'):
            k=s['requested'][0]
            for shift in ([0,1] if e['kind']=='first' else [0]):
                obs=[(n,COLORS[(COLORS.index(v)+shift)%5] if v else v) for n,v in e['observed']]
                observed={v for n,v in obs if n==k and v}
                expected=next(iter(observed)) if len(observed)==1 else None
                text=prompts('sol',s['requested'],obs)['history'].removesuffix(' Next:')
                reply=('The marker is '+expected+'.' if expected else
                       'The results conflict.' if observed else 'I have no result.')
                yield dict(id=e['id']+f'-{shift}',split=e['split'],task='fact',answer=reply,
                           prompt='Source: '+text+f' User: What color is the {k} marker? Assistant:')

def freeze():
    ROOT.mkdir(parents=True,exist_ok=True)
    events=list(generate())
    manifest={}
    for name,rows in [('events',events),('dialogue',list(dialogue(events)))]:
        data=''.join(json.dumps(r,sort_keys=True)+'\n' for r in rows).encode()
        path=ROOT/(name+'.jsonl')
        if path.exists(): assert path.read_bytes()==data
        else: path.write_bytes(data)
        manifest[name]=dict(sha256=hashlib.sha256(data).hexdigest(),splits=Counter(r['split'] for r in rows))
    write('manifest.json',manifest)
    return manifest

if __name__=='__main__': print(freeze())
