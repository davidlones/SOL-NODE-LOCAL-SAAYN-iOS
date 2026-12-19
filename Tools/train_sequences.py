"""Learn complete bounded read-only call sequences, including the EOS token."""
from train_calls import train,valid,test,model,encode,tuning,Path,np,json,copy
from itertools import combinations
from hashlib import sha256
import argparse

# Section names are a small tool vocabulary. No cache operation exists here.
names=['overview','calls','models','search','imports','history','node']
topics=[
'getting started|what you can do|the full README|your user guide|an overview|using Sol',
'function calls|the cache switch|manual commands|cache only mode|editing calls|cached answers',
'model choices|Draft mode|tuned weights|original GPT|generation limits|changing models',
'hybrid search|semantic search|finding a passage|searching documents|pinning sources|search modes',
'importing notes|adding documents|file formats|library imports|privacy|importing Markdown',
'saving chats|conversation history|saved conversations|chat snapshots|starting a new chat|saving a conversation',
'Node diagnostics|the battery display|checking the model|device status|the Hello diagnostic|the Node tab']
parts=[s.split('|') for s in topics]
def guide(i): return '/readme(section='+names[i]+')'
def ask(s): return '/ask(search='+s+')'
def groups(split):
    rows=[]
    for i,group in enumerate(split):
        for q in group.split('|'):
            target=[ask('hybrid'),'/readme()',guide(0),'/readme()'][i]
            rows.append((q,target))
    return rows
a,b,c=map(groups,[train,valid,test])
for q in ['readme','Show me the guide','Readme.sol','Show the guide please','read me','Sol README','How do I get started?','Tell me about the app']:
    a.append((q,guide(0)))
for j,words in enumerate(parts):
    for w in words:
        a.extend([('Tell me about '+w,guide(j)),('Explain '+w+'.',guide(j))])
    for k in range(j+1,len(names)):
        for t in range(4):
            l,r=(j,k) if t%2==0 else (k,j)
            q=['Explain ','Tell me about ','I need help with ','Show me '][t]+parts[l][t]+' and '+parts[r][t+1]
            a.append((q,guide(l)+' '+guide(r)))
        b.append(('Explain '+parts[j][4]+' and '+parts[k][0],guide(j)+' '+guide(k)))
        c.append(('Can you explain '+parts[k][0]+' and '+parts[j][1]+'?',guide(k)+' '+guide(j)))
for subject in ['radio','memory','AI','computers','space','antennas','energy','learning','birds','language']:
    a.extend([('Find notes on '+subject,ask('hybrid')),('Search by meaning for '+subject,ask('semantic')),('Use semantic search for '+subject,ask('semantic')),('Without search explain '+subject,ask('off'))])
for q in ['What is my name?','Hello','My name is Sam','Tell me a story','Hi there','What did I say?','Who am I?','How are you?','Hello! My name is Alex.','Thanks']:
    a=[pair for pair in a if pair[0]!=q]
    a.append((q,ask('off')))
initial=a.copy()
# Vary sentence form, section order and number of calls independently.
for i in range(7):
    for j in range(7):
        if i==j: continue
        for k,frame in enumerate(['How do I use {} and {}?', 'Can you cover {} plus {}?', 'Explain both {} and {}.', 'What about {} and {}?', 'I need {} and {}']):
            a.append((frame.format(parts[i][k],parts[j][(k+2)%6]),guide(i)+' '+guide(j)))
for q in ['What are the steps to import notes and save a conversation?', 'Show me how to import notes and save a chat','Walk me through importing files and saving my conversation.']:
    a.append((q,guide(4)+' '+guide(5)))
paired=a.copy()
for i,words in enumerate(parts):
    for w in words:
        for frame in ['How do I use {}?', 'Can you explain {}?', 'I need help with {}']:
            a.append((frame.format(w),guide(i)))
for q,i in [('How do I import notes?',4),('How do I save chats?',5),('How do I import files?',4),('How do I save my chat?',5),('How do I use Node?',6)]:
    a=[pair for pair in a if pair[0]!=q]
    a.append((q,guide(i)))
if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument("stage",type=int,choices=[1,2,3])
    stage=parser.parse_args().stage
    a,version,parent,epochs,lr=[
        (initial,'v3',None,22,.00042),
        (paired,'v3b','v3',26,.00034),
        (a,'v61','v3b',14,.00014)
    ][stage-1]
    target=Path(f'Build/functions-{version}.npz')
    if target.exists(): raise FileExistsError(target)
    e=model()
    prior=tuning.load(e,Path(f'Build/functions-{parent}.npz')) if parent else e
    labels=sorted({tok for _,call in a for tok in encode(e,' '+call)}|{50256})
    print('vocab',labels,'rows',len(a),len(b),len(c),flush=True)
    def data(rows):
        batch=[]
        for query,call in rows:
            prompt=encode(e,'User: '+query+' Function:')
            response=encode(e,' '+call)
            batch.append((prompt,response))
        x,r,y=tuning.features(e,batch)
        # Balance first decisions and section names against repeated syntax.
        pos=0; ix=[]
        for prompt,answer in batch:
            for j,token in enumerate([*answer,50256]):
                factor=5 if j==1 or (j and answer[j-1] in [8,28]) else 1
                if stage==1:
                    factor=4 if j in [1,4,5] else 1
                ix.extend([pos+j]*factor)
            pos+=len(answer)+1
        return x[ix],r[ix],np.array([labels.index(i) for i in y[ix]])
    tr,va=data(a),data(b)
    proxy=copy(prior)
    proxy.model_wte=e.model_wte[labels]
    w,m=tuning.fit(proxy,tr,va,epochs=epochs,lr=lr,batch_size=128)
    m.update(parent=tuning.digest(prior.blocks[-1].mlp_c_proj_w),labels=labels,examples=[len(a),len(b),len(c)],dataset=sha256(json.dumps([a,b]).encode()).hexdigest())
    tuning.save(e,w,m,target)
    w.tofile(target.with_suffix('.bin'))
    Path('Build/function-tokens.json').write_text(json.dumps(labels))
    Path('Build/sequence-test.json').write_text(json.dumps(c))
    print('saved',m['best_epoch'],flush=True)
