"""Continue from dialogue-v5, retaining short answers and training longer guide turns."""
import sys, json, hashlib
from pathlib import Path
sys.path.insert(0,str(Path.home()/'Desktop/SolSearch'))
from train_local import model,examples,encode,tuning
refine='--pairs' in sys.argv
base=model()
engine=tuning.load(base,Path('Build/dialogue-v61.npz' if refine else 'Build/dialogue-v5.1.npz'))
out=Path('Build/dialogue-v61-pairs.npz' if refine else 'Build/dialogue-v61.npz')
if out.exists(): raise FileExistsError(out)
train,valid=json.loads(Path('Build/dialogue-data.json').read_text())
continuations={
    ' I can search': ' Open Library to find a passage, then tap Use in chat to ask me about it. For the complete guide, turn on Cache only and send /readme(cache_only=true).',
    ' Turn on': ' I will return a complete chapter if I find one. Turn it off to let me write a reply from the guide.',
    ' Draft continues': ' Pin a passage in Library if you want to give it a source.',
    ' Hybrid uses': ' Try Hybrid for a specific title and Semantic for related ideas.',
    ' Open Library': ' I can search them on this phone once indexing finishes.',
    ' Open the Chat': ' Tap Saved to read the snapshot later.',
    ' Open Node': ' This checks the original model on your phone.'
}
def extend(rows):
    for row in rows:
        for start,tail in continuations.items():
            if row[1].startswith(start):
                row[1]+=tail
                break
extend(train)
extend(valid)
prompt,answer=train[0]
prefix=prompt.rsplit(' User: ',1)[0]
for q in ['README','Help me get started','Tell me about this app','Please show the full README']:
    train.append([prefix+' User: '+q+' Assistant:',answer])
valid.append([prefix+' User: What can you help me with? Assistant:',answer])
old,_=examples()
train.extend([p,a] for p,a in old if 'select a source' not in a and ('Hello!' in p or 'my name' in p or 'memory' in p))
for color in ['red','yellow','green','blue','black','orange']:
    for item,value in [('door',color),('flag','white')]:
        train.append([f'Function: pinned Source: The door is {color}. The flag is white. User: What color is the {item}? Assistant:', f' The {item} is {value}.'])
if refine:
    pairs=[row for row in train if row[1].startswith(" To import notes,")]
    # Rehearse single tasks too. Validate both the combined answer and single tasks.
    train=train[::4]+pairs*4
    held=pairs[0][0].rsplit(' User: ',1)[0]+' User: Help me add notes and keep a chat Assistant:'
    valid.append([held,pairs[0][1]])
def features(rows):
    return tuning.features(engine,[(encode(engine,p),encode(engine,a)) for p,a in rows])
print(len(train),len(valid),flush=True)
a,b=features(train),features(valid)
w,m=tuning.fit(engine,a,b,epochs=12 if refine else 22,lr=.000075 if refine else .00015,batch_size=64)
m.update(parent=tuning.digest(engine.blocks[-1].mlp_c_proj_w),examples=[len(train),len(valid)],tokens=[len(a[2]),len(b[2])],dataset_sha256=hashlib.sha256(json.dumps([train,valid]).encode()).hexdigest())
tuning.save(base,w,m,out)
print(m['best_epoch'],m['tokens'],tuning.digest(w))
