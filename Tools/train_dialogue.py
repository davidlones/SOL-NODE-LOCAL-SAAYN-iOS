"""Train an independent v5 response projection on the app's prompt format."""
import sys,hashlib,json
from pathlib import Path
import numpy as np
sys.path.insert(0,str(Path.home()/'Desktop/SolSearch'))
from train_local import model,examples,encode,tuning
base=model()
parent=Path.home()/'.local/share/sol-search/checkpoints/dialogue-v4.npz'
engine=tuning.load(base,parent)
out=Path('Build/dialogue-v5.npz')
if out.exists(): raise FileExistsError(out)
train,valid=json.loads(Path('Build/dialogue-data.json').read_text())
# Rehearse ordinary turns, including recall. Exclude legacy requests for a source.
old,held=examples()
train.extend([p,a] for p,a in old if 'select a source' not in a and ('User: Hello!' in p or 'my name' in p or 'memory' in p))
for name in ['Mary','Ben','Jane','Luke','Emma','Tom']:
    greeting=f'User: /ask(search=off, cache_only=false) Hello! My name is {name}. Assistant:'
    train.extend([[greeting,f' Hello, {name}!'],[greeting+f' Hello, {name}! User: What is my name? Assistant:',f' Your name is {name}.']])
# Contrast different questions over identical passages and changed facts over identical questions.
for item in ['red','green','yellow','blue','orange','purple','gray','black']:
    source=f'Function: pinned Source: The door is {item}. The flag is white. User: '
    train.extend([[source+'What color is the door? Assistant:',f' The door is {item}.'],
                  [source+'What color is the flag? Assistant:',' The flag is white.']])
for item in ['pink','brown']:
    valid.append([f'Function: pinned Source: The door is {item}. The flag is white. User: What color is the door? Assistant:',f' The door is {item}.'])
def features(rows):
    return tuning.features(engine,[(encode(engine,p),encode(engine,a)) for p,a in rows])
print('rows',len(train),len(valid),flush=True)
a,b=features(train),features(valid)
w,m=tuning.fit(engine,a,b,epochs=23,lr=.00024,batch_size=64)
m.update(parent=tuning.digest(engine.blocks[-1].mlp_c_proj_w),examples=[len(train),len(valid)],tokens=[len(a[2]),len(b[2])],dataset_sha256=hashlib.sha256(json.dumps([train,valid]).encode()).hexdigest())
tuning.save(base,w,m,out)
print(m['best_epoch'],m['tokens'],tuning.digest(w))
