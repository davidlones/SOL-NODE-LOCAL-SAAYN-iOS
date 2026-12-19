"""Isolated matched comparison on the Mac. No candidates dispatched by the app."""
from train_sequences import a, b, c
from train_calls import model,tuning,encode
import re,json,itertools,hashlib,resource,time
from pathlib import Path
import numpy as np
from saayn_openai.spreadsheet_gpt2 import _layer_norm

import os
root=Path('Build')/os.environ.get('SOL_RUN','unified-v2')
old=Path('Build')
root.mkdir(parents=True,exist_ok=False)
def dump(name,data):
    (root/name).write_text(json.dumps(data,indent=2)+'\n')

pairs=[(q,y) for q,y in a if ' ' in y]
conjunction=[(q,y) for q,y in a if re.search(r'\band\b',q,re.I)]
assert (len(a),len(pairs),len({y for _,y in pairs}),len(conjunction))==(670,297,42,255)
assert all(' ' in y for _,y in conjunction)
ops={'A':'show battery instructions','B':'read live charge','C':'read charge and explain Node',
     'D':'explain imports and privacy','E':'explain search modes','F':'explain saved chats',
     'G':'explain history then imports','H':'explain search then battery display',
     'I':'reply without tools','J':'ask for clarification','K':'decline unsupported operation',
     'L':'read storage','M':'give search and import instructions'}
# Each column is a split, with inverse forms generated only for training.
bank=[
['Where is the charge indicator','Show the battery menu','How do I view power and charging details','Where can I check charge','Which screen contains my battery','Help me locate remaining power in the app'],
['Read the charge now','How full is my battery','Check power and charging now','Current charge please','Report remaining power','Give me the current battery reading'],
['Read charge then tell me where it appears','What is my battery level and where is it','Show charge plus the battery menu','Check charge and explain the display','Give charge with navigation','Read the battery then point me to its screen'],
['Explain imports and privacy','How are files loaded and kept private','Import instructions plus file privacy','Teach me importing files and offline storage','How are imported files protected','Describe file loading and local processing'],
['Explain Hybrid and Semantic','What are the two retrieval methods','Compare keyword and meaning search','Search settings please','Compare document matching modes','Help with finding text by keyword and similarity'],
['Saving and reopening a chat','How to store a thread','Save and reopen discussions','Tell me about saved threads','Explain saving messages','Show old threads and how to keep them'],
['Save a thread then add files','Explain old threads and adding notes','Saved chats plus loading files','Describe chats and importing documents','Explain history then imports','How to save discussions then bring in Markdown'],
['Search types and battery menu','Show matching modes plus charge screen','Search methods then power display','Explain searching and locating charge','Help with search and the battery screen','Explain search methods plus where power is shown'],
['Hello again','Good day and hello','Write a poem and a joke','Say hi to me','Hi Sol again','Tell a story about kites'],
['Do the thing','Show that and it','Which one was it','Do it please','Check the thing','Help with that other one'],
['Erase all device files','Delete files and reset the OS','Uninstall every app','Wipe this phone now','Delete the system','Erase every app and its data'],
['Read disk space','Current disk usage','Storage used and available','Report free storage','How much room is left on disk','Check available storage now'],
['Explain searching and loading files','Compare search modes then explain imports','Help with retrieval plus importing notes','Show search and Markdown imports','Teach search then importing','Describe document search plus loading Markdown']]
e=model()
labels={k:encode(e,' '+k)[0] for k in ops}
assert all(len(encode(e,' '+k))==1 for k in ops)
dump('actions.json',dict(version=1,actions=ops,ids=labels))
def route(q):return 'User: '+q+' Decision:'
def row(kind,p,y):return [kind,p,' '+y]
train=[]; dev=[]; test=[]; extra=[]
for k,questions in zip(ops,bank):
    for j,q in enumerate(questions):
        dest=train if j<4 else dev if j==4 else test
        dest.append(row('forward',route(q),k))
        if j<4: dest.append(row('forward',route('Please: '+q+'.'),k))
    extra.append(row('inverse','Action: '+k+' Meaning:',ops[k]+'.'))
for k in 'ABL':
    op={'A':'readme.node','B':'device.battery','L':'device.storage'}[k]
    rpc=json.dumps(dict(jsonrpc='2.0',id=7,method=op,params={}),separators=(',',':'))
    extra.extend([row('rpc','Action: '+k+' ID: 7 JSON:',rpc),row('sol','JSON: '+rpc+' Decision:',k)])
extra.extend([row('next','User: Read charge then give directions. Result: charge 45. Decision:','A'),
              row('mixed','User: Give charge and menu. Result: Node instructions. Decision:','B')])
# Separately supervised conversational projection. Facts belong to the observed target.
answers=[]; valid=[]; checks=[]
def factual(n,device,reverse):
    battery=f'{device} charge {n} percent'
    location='Battery is in Node'
    facts=[battery,location][::(-1 if reverse else 1)]
    return row('observation','Source: '+'. '.join(facts)+'. User: Charge and screen? Assistant:',
               f'{device} is at {n} percent. Open Node to see it.')
for n in [12,25,38,51,64,79]:
    for device in ['Phone','Tablet']:
        for reverse in [True,False]:
            answers.append(factual(n,device,reverse))
for n,dest in [(44,valid),(32,checks),(86,checks)]:
    for d in ['Phone','Tablet']:
        for rev in [True,False]: dest.append(factual(n,d,rev))
facts=[('Search','Hybrid uses keywords and meaning.'),('Import','Open Library and tap Import.'),
       ('Privacy','Processing is local.'),('History','Open Saved to reopen a chat.'),('Power','Open Node to see charge.')]
for (x,s),(y,t) in itertools.permutations(facts,2):
    dest=checks if {x,y}=={'Search','Import'} else answers
    dest.append(row('paired',f'Source: {t} {s} User: {x} then {y}? Assistant:',s+' '+t))
answers.extend([row('direct','User: Hello Sol Assistant:','Hello!'),row('missing','Source: charge unavailable. User: Charge? Assistant:','I cannot read the charge.')])
words={p for _,p,_ in test+dev}
assert not words.intersection(p for _,p,_ in train)
legacy={q.lower() for q,_ in a+b+c}|{r['q'].lower() for r in json.loads((Path(__file__).with_name('original.json')).read_text())}
assert not any(q.lower() in legacy for group in bank for q in group)
# New held-out combination M is absent in new training but present in inherited guide routing.
train=[r for r in train if r[2]!=' M']
extra=[r for r in extra if not r[1].startswith('Action: M ')]
dev=[r for r in dev if r[2]!=' M']
def ids(r):return encode(e,r[1]),encode(e,r[2])
def cost(rows):return sum(len(ids(r)[1])+1 for r in rows)
if cost(extra)%2:extra.append(row('inverse','Action: A Purpose:','Read.'))
assert cost(extra)%2==0
B=train+list(itertools.islice(itertools.cycle(train),cost(extra)//2))
C=train+extra
# Negative control. Only move the meaning attached to each inverse label.
# Keep the same strings, supervision count and RPC data.
inv=[y for kind,p,y in C if kind=='inverse' and y!=' Read.']
permutation=iter(inv[1:]+inv[:1])
S=[[kind,p,next(permutation) if kind=='inverse' and y!=' Read.' else y] for kind,p,y in C]
assert cost(S)==cost(B)==cost(C)
dump('data.json',dict(B=B,C=C,S=S,dev=dev,test=test,answers=answers,valid=valid,checks=checks))
def batch(rows):return tuning.features(e,[ids(r) for r in rows])
def score(w,rows,features):
    x,r,g=features
    z=_layer_norm(x@w+r,e.model_ln_f_g,e.model_ln_f_b)
    y=(z@e.model_wte.T).argmax(1)
    out=[];i=0
    for sample in rows:
        j=i+len(ids(sample)[1])+1
        out.append(dict(task=sample[0],expected=sample[2],exact=bool(np.array_equal(y[i:j],g[i:j])),first=int(y[i])))
        i=j
    return out
metrics={}
for name,parent,T,V,Q in [('B','functions-v61',B,dev,test),('C','functions-v61',C,dev,test),('S','functions-v61',S,dev,test),('dialogue','dialogue-v61-pairs',answers,valid,checks)]:
    engine=tuning.load(e,old/(parent+'.npz'))
    tr,va,te=map(batch,[T,V,Q])
    metrics[name+'-base']=score(engine.blocks[-1].mlp_c_proj_w,Q,te)
    for seed in [61,97]:
        key=name+str(seed); start=time.monotonic()
        w,m=tuning.fit(engine,tr,va,epochs=12,batch_size=64,lr=.00025,seed=seed)
        m.update(parent=tuning.digest(engine.blocks[-1].mlp_c_proj_w),targets=cost(T),time=time.monotonic()-start,rss=resource.getrusage(resource.RUSAGE_SELF).ru_maxrss)
        tuning.save(e,w,m,root/(key+'.npz'))
        assert np.array_equal(tuning.load(e,root/(key+'.npz')).blocks[-1].mlp_c_proj_w,w)
        w.tofile(root/(key+'.bin'))
        metrics[key]=score(w,Q,te)
        dump(key+'.json',m)
        dump('scores.json',metrics)
        print('saved',key,sum(x['exact'] for x in metrics[key]),len(Q),flush=True)
