# Local validation record

Synthetic test runs only. Random IDs and timestamps removed from the sample turn. No app installation or live chat POST.

~~~text
54 catalogue entries, 27 workflows, 16 read IDs
PASS starter syntax, explicit cache control, prompt preservation and invalid calls
PASS guide only
PASS live path with fixture
How much battery do you have remaining, and where can I see that information? Open Node to change the node label and inspect connectivity, battery level, available storage and physical memory.

Simulation · Battery 73% · charging
fixture · [fixture time] Local controller · [fixture ID] · local
Requested node, battery
Completed node, battery
Accepted guide(6) → device.battery · retries 0
Unsupported none
device.battery · [fixture ID] · ok Sol README · Node and troubleshooting L3
PASS combined controller
PASS partial evidence
PASS partial evidence
PASS Walk me through chat history and then file imports.
PASS Show me search modes plus the battery display.
PASS Explain file imports and offline privacy.
PASS one operation covers two facts
PASS Could you describe your search options?
PASS preserve /readme(cache_only=true) battery
PASS preserve /ask battery
PASS preserve Hello and welcome
PASS preserve What memory systems does Sol use?
PASS manual mode
PASS rejected /android
PASS rejected /android device.battery 0
PASS rejected /battery peer
PASS rejected /android ssh.start
PASS rejected /android device.battery()
PASS weight free /network
PASS weight free /battery
PASS weight free /storage
PASS weight free /saayn
PASS weight free /status
PASS weight free /android device.status
PASS weight free /capabilities
PASS discovery
PASS discovery
PASS discovery
PASS discovery
PASS discovery
PASS no unauthorized reads
PASS stale
PASS duplicates deadline cancellation
PASS one retry
PASS next from observation
PASS ordered lookup blue
PASS ordered lookup blue
PASS missing stale repeat mismatched
PASS next from observation
PASS ordered lookup red
PASS ordered lookup red
PASS missing stale repeat mismatched
PASS additive snapshot
PASS fixed instant across DST and zones
PASS duplicates blocked and missed delivery uncertain
PASS terminal acknowledgment
PASS interrupted job does not resubmit
PASS reject wrong measurement type
PASS review zero sends, duplicate blocked, terminal cancellation
PASS fragmented partial disconnect
PASS stream complete and malformed rejected
PASS 565 big
PASS 565 little
~~~

## Host and unsigned bundle checks

~~~text
simulator
** BUILD SUCCEEDED **
device
** BUILD SUCCEEDED **
nomodel2
** BUILD SUCCEEDED **
Device-only build passed
host
Python/native sequence parity 62 62
PASS reject truncated weights
PASS Hello → comma
PASS Mike → quickly
PASS digit fallback
PASS cached step agrees with full input
PASS invalid cache, token and context rejected
PASS serialized conversation in follow-up
PASS name recall example
PASS projection switch changes generation
PASS reset
PASS independent draft
PASS bounded source
PASS cancel
PASS duplicate rejection preserves title index
PASS merge and deduplicate
PASS hybrid result count
PASS semantic radio retrieval
PASS memory passage
PASS automatic hybrid attachment
PASS social chat bypass
PASS social chat bypass
PASS social chat bypass
PASS draft bypass
PASS toggle off
PASS pinned override
PASS three memory types
PASS original after tuned
PASS cache switch
PASS full untruncated readme
PASS cached import instructions
PASS miss without generation
PASS guide in generation
PASS readable guide response
PASS guide in generation
PASS readable guide response
PASS guide in generation
PASS readable guide response
PASS guide in generation
PASS readable guide response
PASS explicit off
PASS explicit semantic
PASS guide visible in Library
PASS overview source and unchanged request
PASS multi-sentence generated overview
PASS overview source and unchanged request
PASS multi-sentence generated overview
PASS overview source and unchanged request
PASS multi-sentence generated overview
PASS overview source and unchanged request
PASS multi-sentence generated overview
PASS specific guide request
PASS invalid sequence leaves settings unchanged
PASS invalid sequence leaves settings unchanged
PASS invalid sequence leaves settings unchanged
PASS invalid sequence leaves settings unchanged
PASS invalid sequence leaves settings unchanged
PASS two learned section calls
PASS two topics
PASS Python and native function parity
PASS exact non-cache request
PASS exact non-cache request
PASS exact non-cache request
PASS exact non-cache request
PASS exact non-cache request
PASS exact non-cache request
PASS manual function override
PASS natural guide question
PASS natural chat route
PASS natural chat route
PASS natural chat route
verified
iphoneos bundle checks passed
Python/native sequence parity 62 62
iphonesimulator bundle checks passed
Python/native sequence parity 62 62
~~~

## Research checks

The previous independent Research/check.py verified the stored outputs for 11 arms and 208 paired decodes. OperationalMemory/verify.py checked cached native results against NumPy. The new projections were evaluated with a fresh test dylib. Columns give cases, matching first tokens and matching exact-answer verdicts.

~~~text
Native/NumPy checks Counter({'dialogue': 24, 'long-state61': 16, 'long-state97': 16, 'long-history97': 15, 'long-history61': 14})
Native/NumPy checks Counter({'slot-state61': 24, 'slot-state97': 24, 'slot-history97': 23, 'slot-history61': 22})
functions-v61 37 37 37
B61 37 37 37
B97 37 37 37
C61 37 37 37
C97 37 37 37
S61 37 37 37
S97 37 37 37
dialogue-v61-pairs 10 10 10
dialogue61 10 10 10
dialogue97 10 10 10
Build/unified-v2/B61.bin: OK
Build/unified-v2/B97.bin: OK
Build/unified-v2/C61.bin: OK
Build/unified-v2/C97.bin: OK
Build/unified-v2/dialogue61.bin: OK
Build/unified-v2/dialogue97.bin: OK
~~~
