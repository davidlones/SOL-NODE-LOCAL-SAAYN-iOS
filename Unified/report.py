"""Persist only synthetic metrics and hashes, outside the private resource directory."""
from pathlib import Path
from collections import Counter
import json,os,hashlib
here=Path(__file__).parent
root=Path('Build')/os.environ.get('SOL_RUN','unified-v2')
read=lambda name:json.loads((root/name).read_text())
def digest(path):
    with path.open('rb') as f:
        h=hashlib.sha256()
        for block in iter(lambda:f.read(1048576),b''):h.update(block)
        return h.hexdigest()
raw=read('parity.json')
assert len(raw)==10
out={'arms':{},'comparisons':{},'input_hashes':{}}
for key,rows in raw.items():
    assert all(x['agreement'] and x['first'] for x in rows)
    entry={'comparisons':len(rows),'tasks':{},'correct_actions':[x['y'].strip() for x in rows if x['task']=='forward' and x['exact']]}
    for task in sorted({x['task'] for x in rows}):
        part=[x for x in rows if x['task']==task]
        entry['tasks'][task]=[sum(x['exact'] for x in part),len(part)]
    if (root/(key+'.bin')).exists():
        info=read(key+'.json')
        entry['training']={k:info[k] for k in ['seed','parent','targets','steps','best_epoch','time','rss']}
        entry['sha256']=digest(root/(key+'.bin'))
    out['arms'][key]=entry
for seed in ['61','97']:
    for a,b in [('B','C'),('C','S')]:
        items=[(x,y) for x,y in zip(raw[a+seed],raw[b+seed]) if x['task']=='forward']
        assert all(x['p']==y['p'] for x,y in items)
        out['comparisons'][a+b+seed]=dict(Counter('tie' if x['exact']==y['exact'] else a if x['exact'] else b for x,y in items))
for path in [root/'actions.json',root/'data.json',root/'parity.json',Path('Resources/model.bin'),Path('Resources/functions.bin'),Path('Resources/tokenizer.json'),Path('Build/decoded.json')]:
    out['input_hashes'][path.name]=digest(path)
out['native_checks']=sum(len(v) for v in raw.values())
(here/'results.json').write_text(json.dumps(out,indent=2)+'\n')
print(out['native_checks'],out['comparisons'])
