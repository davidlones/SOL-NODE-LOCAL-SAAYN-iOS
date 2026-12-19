"""Create an isolated probe, never modify the signed app or its resource directory."""
from learn import ROOT, base, encode, labels, rows, write, tuning
from pathlib import Path
import os,shutil,re,sys
from learn import token
if "slots" in sys.argv: labels=[token(k) for k in ("A","B","C","done")]
from events import CODES

src=Path('Core/Sol.c').read_text()
src,n=re.subn(r'const int labels\[\]=\{[^}]+\};',
              'const int labels[]={'+','.join(map(str,labels+[50256]))+'};',src)
assert n==1
(ROOT/'probe.c').write_text(src)
folder=ROOT/'native'
folder.mkdir(exist_ok=True)
for f in ['tokenizer.json','functions.bin','model.bin']:
    shutil.copyfile(Path('Resources')/f,folder/f)
w=tuning.load(base,ROOT/'dialogue61.npz').blocks[-1].mlp_c_proj_w
with (folder/'model.bin').open('r+b') as f:
    f.seek(-w.nbytes,os.SEEK_END)
    f.write(w.tobytes())

probes=[]
for e in rows('events'):
    if e['split'] in ['pair','rename','opcode','triple'] and e['kind']=='empty':
        req=e['status']['requested']
        probes.append(dict(id=e['id'],req=req,group=e['split'],codes=CODES[e['namespace']],
                           swapped=e['split']=='opcode',first=e['history']))
write('rollouts.json',probes)
tests=[]
for e in rows('dialogue'):
    if e['split']=='pair' and ('-1-2-1-' in e['id'] or '-1-2--1-' in e['id']):
        tests.append(dict(prompt=e['prompt'],target=e['answer'],ids=encode(base,e['prompt'])))
write('answers.json',tests)
