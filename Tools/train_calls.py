"""Tune a separate spreadsheet GPT-2 projection for constrained next-token calls."""
import json,sys
from pathlib import Path
import numpy as np
sys.path.insert(0,str(Path.home()/'Desktop/SolSearch'))
from sol_search import model
from sol_generate import encode
from saayn_openai import tuning
from copy import copy

# Four prompt families, two model outputs. All help requests select guide context for generation.
train = [
"Hello|Hello! My name is Alex.|What is my name?|How are you?|Tell me a story|Explain radio waves|Find my notes on antennas|What memory systems does Sol use?|What is semantic memory?|Do you remember me?|What is AI?|What is Sol's architecture?|What does Sol remember?|How do I build a radio transmitter?|Search for memory|What is hybrid intelligence?|Summarize my notes|What is the capital of France?|Write a poem|Thanks|Tell me more|Who am I?|Look up the project description|What is procedural memory?|Where are my files?|How does memory work?|Tell me about space|My name is Jane|How does Sol store knowledge?|Tell me about computers|What was my last message?|What is in my library?|I like music|How do I get better at writing?",
"How do I save chats?|How can I import notes?|How does the app work?|Explain the cache only setting|What can you do?|How do I use the Library tab?|How do I attach a passage?|How can I switch models?|How do I use Draft?|Can I search offline?|How does hybrid search work?|How do I start a new chat?|How do I remove imports?|How do I see the prompt?|How should I use semantic search?|Explain the Node tab|Where is the save conversation button?|Show me how to use Sol|What does the cache toggle mean?|Can I import Markdown?|How do I use your app?|Explain the modes|How can I check my battery in Node?|Where can I read saved conversations?|How do I use function calls?|How can I stop a reply?|Explain automatic search|Explain how to pin an excerpt|How do I change the model?|Where is the readme button?",
"Show me the entire README|Read me your full user guide|Give me the whole guide|Open the manual|Show all the instructions|Display the complete guide|Read the whole manual to me|I want your entire app guide|Show your readme|Let me see the full documentation|README|Print the full user manual|Can you show me your entire guide?|Show me every section of the manual|Read the complete documentation|Show the entire Sol guide|Display all the help chapters|I want to read your manual|Give me all the documentation|Show me your guide from start to finish|Open README|Read me the full guide to this app",
"Use only the cache for saving chats|Give me a cached answer about imports|Cache only explain search|Show the saved chapter on privacy|Read the chapter about conversation history|Only cached replies for Node|Give me the exact guide section on Draft|From cache tell me how to import notes|I want the cached instructions for search|No generation just the section on models|Show me the cache only response about saving|Return the full section on local search|Only use saved text about diagnostics|Read the exact chapter on import|Show the saved answer on chat history|Use cached help for the library|Just the cached response on privacy|I want the guide chapter about models|Cached answer only about my chats|Read the section on saving chats verbatim|Give me only the cached chapter on Node|No generation show the chapter about the library"]
valid=["What do you remember?|What is a radio station?|Hi there|Find Sol's memory design|Write a short story",
"Where do I save my chats?|How does semantic search work?|Can I add text files?|How to view the original prompt?|What are the different app modes?",
"Read the entire user manual|Show me the complete README|Can I see all the documentation?|Show the whole app guide|Open your full manual",
"Only the cached answer for search|Show the exact section about importing|I want cached help on battery|Read the saved chapter on models|Cache only for saving chats"]
test=["Good morning|What kind of memory does Sol have?|Explain episodic memory|My name is Riley|What is an FM antenna?|Find documents about radio|Tell me a joke|Can you recall my name?",
"Can you explain how to save a conversation?|How do I bring in a Markdown file?|What is the difference between hybrid and semantic search?|Where are my saved chats?|What does Draft mode do?|How can I use this app offline?|How can I attach a note to a message?|What does Node show?",
"Please show the full README|Let me read the whole Sol handbook|Bring up your entire manual|I would like the complete user guide|Show all seven guide sections|Display the entire help guide|Can you read me your whole documentation?|Open the full app instructions",
"Show only cached instructions for importing files|Give me the chapter on saving conversations verbatim|I need a cached answer about semantic search|Read the saved text on Node|No generation just the help section for privacy|Use only the cache about drafts|I want the cached section for app settings|Show the exact chapter on diagnostics"]
if __name__=='__main__':
    e=model()
    paths=Path("Build")
    target=paths/"functions-v2.npz"
    if target.exists(): raise FileExistsError(target)
    labels=[encode(e,' '+c) for c in 'AB']
    assert all(len(a)==1 for a in labels)
    ids=[a[0] for a in labels]
    print('LABELS',ids,flush=True)
    def data(split):
        rows=[]
        for c,questions in enumerate(split):
            for q in questions.split('|'):
                x,r=e.forward(np.array(encode(e,'User: '+q+' Function:')),training_features=True)
                rows.append((x[-1].copy(),r[-1].copy(),min(c,1)))
        return tuple(np.stack(a) for a in zip(*rows))
    a,b,c=map(data,[train,valid,test])
    # Balance the ordinary requests against all three help families.
    a=tuple(np.concatenate([part,part[a[2]==0]]) for part in a)
    # Restrict the vocabulary in the loss only. All transformer features use original weights.
    restricted=copy(e)
    restricted.model_wte=e.model_wte[ids]
    w,info=tuning.fit(restricted,a,b,epochs=32,lr=.00025,batch_size=16)
    from saayn_openai.spreadsheet_gpt2 import _layer_norm
    def score(weight):
        x,r,y=c
        logits=_layer_norm(x@weight+r,e.model_ln_f_g,e.model_ln_f_b)@restricted.model_wte.T
        pred=logits.argmax(1)
        print('TEST',int((pred==y).sum()),len(y),pred.tolist())
        return logits.tolist()
    score(e.blocks[-1].mlp_c_proj_w)
    scores=score(w)
    tuning.save(e,w,dict(info,ids=ids,examples=list(map(lambda d:len(d[2]),[a,b,c]))),target)
    w.tofile('Resources/functions.bin')
    (paths/'routes.json').write_text(json.dumps(dict(questions='|'.join(test).split('|'),scores=scores)))
