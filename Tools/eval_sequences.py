"""Compare complete decoded strings, without teacher forcing."""
from train_calls import model,tuning,json,Path
from sol_generate import function_call
root=Path('Build')
e=tuning.load(model(),root/'functions-v61.npz')
tokens=json.loads((root/'function-tokens.json').read_text())
test=json.loads((root/'sequence-test.json').read_text())
rows=[]
for q,expected in test + [(q,'') for q in ['readme','README','How do I import notes?','How do I save chats?', 'What memory systems does Sol use?', 'Hello! My name is Alex.', 'What is my name?', 'Explain importing notes and saving chats','How can I import notes and save chats?']]:
    answer=function_call(e,q,tokens)
    rows.append([q,expected,answer])
    print(q,answer,flush=True)
(root/'decoded.json').write_text(json.dumps(rows))
print(sum(y==a for q,y,a in rows[:32]),sum(y==a for q,y,a in rows[32:53]))
