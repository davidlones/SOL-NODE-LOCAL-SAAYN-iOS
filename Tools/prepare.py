"""Pack local resources. Only --bundle explicitly includes a real notes folder."""
import argparse, hashlib, json, os, shutil
from pathlib import Path
import numpy as np
home=Path.home()
root=Path(__file__).resolve().parents[1]
parser=argparse.ArgumentParser()
parser.add_argument('--cache',type=Path,default=home/'.local/share/sol-search/cache/gpt2-small-npy')
parser.add_argument('--checkpoints',type=Path,default=root/'Build')
parser.add_argument('--manifest',type=Path)
mode=parser.add_mutually_exclusive_group()
mode.add_argument('--bundle',type=Path,metavar='DIR')
mode.add_argument('--notes',type=Path,metavar='DIR')
args=parser.parse_args()
cache=args.cache
dest=root/'Resources'
os.umask(0o077)
def digest(x):
    return hashlib.sha256(x).hexdigest()
def read(name):
    return json.loads((cache/(name+'.json')).read_text())
if args.notes or args.bundle:
    folder=args.notes or args.bundle
    files=[p for p in sorted(folder.rglob('*')) if p.is_file() and not p.is_symlink()
           and p.suffix.lower() in ('.txt','.md','.markdown') and p.resolve().is_relative_to(folder.resolve())
           and not any(x.startswith('.') for x in p.relative_to(folder).parts)]
    notes=[dict(name=str(p.relative_to(folder)),text=p.read_text(encoding='utf-8-sig')) for p in files]
    if not notes: raise ValueError('No notes found')
    private=dest if args.bundle else root/'Private'
    private.mkdir(exist_ok=True)
    (private/'Sol-notes.json').write_text(json.dumps(notes,ensure_ascii=False))
    print(len(files),'private files exported to',private)
    raise SystemExit
dest.mkdir(exist_ok=True)
if args.manifest:
    for line in args.manifest.read_text().splitlines():
        h,n=line.split('  ')
        if digest((cache/n).read_bytes())!=h: raise ValueError(n)
def projection(name):
    with np.load(args.checkpoints/name, allow_pickle=False) as z:
        w=z['weights']
        info=json.loads(z['metadata'].item())
    if (w.dtype!='<f4' or w.shape!=(3072,768) or not np.isfinite(w).all()
        or info['archive']!=read('metadata')['sha256']
        or info['original']!=digest(np.load(cache/'model_h11_mlp_c_proj_w.npy',allow_pickle=False).tobytes())
        or digest(w.tobytes())!=info['trained']):
        raise ValueError('Incompatible checkpoint: '+name)
    return w
tuned=projection('dialogue-v61-pairs.npz')
router=projection('functions-v61.npz')
D=768
with (dest/'model.tmp').open('wb') as out:
    def put(name,n):
        a=np.load(cache/('model_'+name+'.npy'),allow_pickle=False) if name else tuned
        if a.dtype!='<f4' or a.size!=n: raise ValueError(name)
        a.tofile(out)
    for key,n in [('wte',50257*D),('wpe',1024*D),('ln_f_g',D),('ln_f_b',D)]:put(key,n)
    for i in range(12):
        for key,n in [('ln_1_g',D),('ln_1_b',D),('attn_c_attn_w',3*D*D),('attn_c_attn_b',3*D),
                      ('attn_c_proj_w',D*D),('attn_c_proj_b',D),('ln_2_g',D),('ln_2_b',D),
                      ('mlp_c_fc_w',4*D*D),('mlp_c_fc_b',4*D),('mlp_c_proj_w',4*D*D),('mlp_c_proj_b',D)]:
            put('h%d_%s'%(i,key),n)
    put(None,4*D*D)
    print(out.tell(),'bytes')
os.replace(dest/'model.tmp',dest/'model.bin')
# Filter unreachable Unicode keys to avoid Swift canonical-key collisions.
def ascii_map(name): return {k:v for k,v in read(name).items() if k.isascii()}
(dest/'tokenizer.json').write_text(json.dumps(dict(vocab=ascii_map('token_to_id'),scores=ascii_map('bpe_scores'),tokens=read('id_to_token'))))

router.tofile(dest/'functions.bin')
if not (dest/'Sol-notes.json').exists():
    shutil.copyfile(root/'Tests/sample-notes.json',dest/'Sol-notes.json')
