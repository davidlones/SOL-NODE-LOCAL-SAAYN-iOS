"""Generate the matrix or compare with a sanitized Linux export without executing it."""
import json,sys,re
from pathlib import Path
here=Path(__file__).parent
data=json.loads((here/'catalogue.json').read_text())
rows=data['entries']
ids={r['id'] for r in rows if r['kind']=='catalogue'}
assert len(ids)==54 and len({r['id'] for r in rows})==len(rows)
assert all(r['story'] and r['remaining'] and len(r['flags'])==7 for r in rows)
reads=set(re.findall(r'case \w+ = "([^"]+)"',(here.parent/'Core/Unified.swift').read_text()))
assert reads=={r['id'] for r in rows if '/android ' in r['providers']['local']}
matrix=['# SOL Lab parity',data['reference'],data['platform'],
        'Local coverage can be partial. Fixture checks can be parser-only. No simulator execution, physical or peer verification. Unsupported refers to local system actions. See catalogue.json for separate status flags.',
        '| Operation | Requested workflow | Local coverage | Consent and effects | Evidence | Remaining |',
        '|---|---|---|---|---|---|']
for r in rows:
    matrix.append('| '+' | '.join([r['id'],r['story'],r['providers']['local'],r['permission']+' · '+r['effects'],r['evidence'],r['remaining']])+' |')
text='\n'.join(matrix)+'\n'
target=here/'Parity.md'
if '--write' in sys.argv:target.write_text(text)
assert target.read_text()==text
print(len(ids),'catalogue entries,',len(rows)-len(ids),'workflows,',len(reads),'read IDs')
if len(sys.argv)==2 and sys.argv[1]!='--write':
    file=Path(sys.argv[1])
    assert file.stat().st_size<8000000
    payload=json.loads(file.read_text())
    if isinstance(payload,dict):
        payload=next((payload[k] for k in ('functions','tools','capabilities') if k in payload),payload)
    if isinstance(payload,dict):payload=list(payload)
    if not isinstance(payload,list) or not payload:raise ValueError('Expected an array of IDs or named functions')
    external=set()
    for r in payload:
        key=r if isinstance(r,str) else r.get('id') or r.get('name')
        if not isinstance(key,str) or not re.fullmatch(r'[A-Za-z0-9_.-]{1,128}',key):raise ValueError('Unknown format')
        external.add(key)
    if not external.intersection(ids):raise ValueError('Unrecognised catalogue, inspect manually')
    print('New IDs for review',sorted(external-ids))
    print('Keep legacy aliases',sorted(ids-external))
