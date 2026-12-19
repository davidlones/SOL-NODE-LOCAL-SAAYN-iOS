"""Separate literal overlap and exact sequence accuracy from token accuracy."""
from train_sequences import a,b,c,Path,json
from train_calls import model,tuning
from sol_generate import function_call
import re
def prompts(data): return {' '.join(q.lower().split()) for q,_ in data}
def valid(s):
    if s in ('/readme()', '/ask(search=hybrid)', '/ask(search=semantic)', '/ask(search=off)'):
        return True
    calls=s.split(' ')
    return len(set(calls))==len(calls) and 1<=len(calls)<=2 and all(
        re.fullmatch(r'/readme\(section=(overview|calls|models|search|imports|history|node)\)',x) for x in calls)
print('Train/validation duplicate prompts', len(prompts(a)&prompts(b)))
print('Train/test duplicate prompts', len(prompts(a)&prompts(c)))
rows=json.loads(Path('Build/decoded.json').read_text())
assert [tuple(r[:2]) for r in rows[:len(c)]]==c
def report(group):
    print('n',len(group),'exact',sum(y==r for q,y,r in group),'valid',sum(valid(r) for q,y,r in group))
report(rows[:32])
report(rows[32:53])
blind=[
    ('Where do I load a text document and keep this conversation?', 'imports history'),
    ('Walk me through chat history and then file imports.', 'history imports'),
    ('Show me search modes plus the battery display.', 'search node'),
    ('Describe the library search and how to run diagnostics.', 'search node'),
    ('Explain your model options and chat snapshots.', 'models history'),
    ('Explain the manual commands and changing models.', 'calls models'),
    ('Explain file imports and offline privacy.', 'imports'),
    ('How can I look at the battery level?', 'node'),
    ('Where can I find a previous chat?', 'history'),
    ('Could you describe your search options?', 'search'),
]
assert not prompts(blind)&(prompts(a)|prompts(b)|prompts(c))
e=tuning.load(model(),Path('Build/functions-v61.npz'))
tokens=json.loads(Path('Build/function-tokens.json').read_text())
independent=[]
for q,targets in blind:
    expected=' '.join('/readme(section='+s+')' for s in targets.split())
    actual=function_call(e,q,tokens)
    independent.append([q,expected,actual])
    print(q,actual)
report(independent)
