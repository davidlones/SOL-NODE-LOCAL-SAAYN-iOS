# Sol v6.2 · Unified Node build 12

Build 12 updates the original Sol app in place. The top bar selects the v6.2 controller, v6.1 compatibility behavior, Original, or Draft without clearing the chat. The compatibility option uses the build 9 learned router and passage selection in the current app. Earlier builds 10 and 11 used a separate development identity.

## What to try

- In Chat select the default Sol v6.2 mode, enable Auto search and detach any pinned passage. Ask where to see the battery, how much remains, then both. The local controller selects authored spans, current measurements or both. Reply details shows the source lines, operation, request and call IDs, target, retries and unresolved facts. A missing reading stays missing. The 73% value in the test output is synthetic.
- Type /capabilities, /battery, /status, /network, /storage, /saayn or /android device.battery. The 16 local read IDs work independently of model initialization. The device-only build omits model resources and indexed search. Explicit /ask, /readme, cache_only, pinning, Original and Draft retain their own paths in a full build. Automatic fact recognition is a small English keyword controller and can overmatch, overlook qualifiers or miss additional topics. It never authorizes device changes.
- Save a conversation from Chat. Clear Chat and open Saved to resume a copy. Active, protected storage is separate from read-only snapshots. Older snapshots decode without observations. The original app container retains its history.
- Node shares device providers with Chat. Try foreground speech and volume, an individual location fix, accelerometer, torch, system camera UI, short video and local history. Files and clipboard offers a temporary selected folder and scratchpad. The display preview accepts raw 160 × 80 RGB565 frames. Unified Clock uses one-time notifications, optional private labels, manual acknowledgment and a label-free log export. It is not a verified medication delivery system. There is no synchronized fleet, recurring Westminster schedule or authenticated camera viewer.
- Sandbox or /python opens a multiline editor with protected revisions and an explicit read-policy tester. No Python interpreter runs. An iOS build would need a separately audited distribution model, cancellation and isolation. Local FunctionGemma is absent. The separately provisioned Q4_K_M model needs provenance, templates, a tested native GGUF runtime, licensing and physical memory tests.
- Cloud reasoning opens a draft. Edit the outgoing question, optionally append the previous exchange or successful observed data, review the exact JSON and cancel or explicitly send. Both service health and the public knowledge query returned HTTP 502 during development. No real chat post was made. Live SSE, persistence and server health schema remain unverified. No enrolled controller, delegated calls, remote shell, remote updates or virtual devices are available.

[Matrix](Parity.md) covers 54 release-record identifiers and 27 workflows. [Machine-readable inventory](catalogue.json) distinguishes local coverage, blocked equivalents and verification. [Compatibility](Compatibility.md) describes the internal schema and safety boundaries. [Linux export request](Linux-export.md) lists the missing sources. The public Android checkout was v0.3.0 at ead3d5cd9cf6ea696a8cbdae8dffc8af273a7c28. Its public chat client informed this transport. Do not assume the later S4 contract.

## Validation on the Mac

Run from the repository root with Xcode and Python 3.

~~~sh
bash Tools/unified.sh
bash Tools/device-only.sh
~~~

The first command runs the catalogue, legacy syntax and offline Swift tests. The second copies only source into a fresh ignored build directory and compiles without weights, tokenizer or notes. Neither launches an app. The UI requires physical checks for authorization changes, backgrounding, notifications, file providers, capture and accessibility.

Supply the original model resources as described in Resources/README.md for the next commands. Use a clean development copy and synthetic sample notes. No private Desktop folder belongs in distributable artifacts.

~~~sh
cp -n Tests/sample-notes.json Resources/Sol-notes.json
mkdir -p Build
cp -n Unified/decoded.json Build/decoded.json
cmp Unified/decoded.json Build/decoded.json
python3 Tools/project.py
bash Tools/host.sh
bash Tools/build.sh simulator
bash Tools/build.sh device
bash Tools/verify.sh
~~~

The host checks run on macOS, including when pointed at iOS resources. They are not device benchmarks. The suite caught an import/history failure after reordering prose. Keeping up to five original neighboring sentences around each top hit for that workflow restored both topics. Other named sections use ranked complete sentences, measured with the actual tokenizer, and protected evidence before older turns. The general search index still uses overlapping passages. Full cache replies retain the complete authored guide. On the four old failure prompts the controller passes ordered coverage checks. This is deterministic evidence selection, not a claim of four newly learned routes.

## Projection experiments

The unchanged routing curriculum has 670 rows, 297 paired rows and all 42 ordered pairs. All 255 rows containing the standalone word “and” expect two actions. The new supervision includes conjunctions without two actions, ambiguity, unsupported requests, and multiple actions without a conjunction. It does not alter the deployed curriculum.

All arms update only the final 3072 × 768 feed-forward output projection. The spreadsheet base, tokenizer, embeddings and attention remain frozen. Routing starts from functions-v61. Dialogue starts independently from dialogue-v61-pairs. No gradients pass between them. Each routing arm sees 374 target tokens per epoch, 72 optimization steps total, batch size 64, learning rate 0.00025, 12 epochs. Dialogue uses 604 targets per epoch and 120 steps. Validation chooses the checkpoint. Scores require the entire target and EOS under full-vocabulary greedy decoding. They are deliberately stricter than first-token accuracy.

| Arm | Seed 61 | Seed 97 |
|---|---:|---:|
| Forward-only B | 1/13 | 1/13 |
| Mixed inverse, JSON-RPC and continuation C | 2/13 | 2/13 |
| Same as C with shuffled inverse meanings S | 2/13 | 2/13 |
| Grounded dialogue, unseen charge values | 3/8 | 1/8 |
| Grounded dialogue, held-out pair orders | 0/2 | 0/2 |

The parent projection got 0/13 under this new compact protocol. It had no training for these codes. B got only live battery. Both C and S added storage, for one paired win and zero losses over B on each seed. C and S tied on every forward item. All missed the ordinary no-call case, the held-out M combination and all three exact battery milestone questions. Explanation exact match was zero even on the familiar inverse prompts. The ID-swapped JSON-RPC probes and two continuation probes also had no exact successes. One continuation is a training example. The dialogue parent had 0/10. A correct mixed response needs both selection and generation. With zero correct milestone routes there is no evidence for a successful autonomous joint loop. No candidate was promoted.

These small tests measure adaptation to a new grammar. The inherited curriculum already exposed every ordered guide pair. M is held out only in the new supervision. The C-versus-B difference includes RPC and protocol examples. S is a cyclic permutation of inverse meanings, leaving other targets unchanged. Its tie with C provides no evidence that the correct inverse meanings caused the extra success. This does not resolve the general transfer hypothesis. The earlier 52/112 and 59–62/112 evaluations used different tasks and decoding constraints. See OperationalMemory for the earlier artificial-symbol and state experiments.

The temporary native harness selects the supplied experimental projection and bypasses the 25-row restriction only in a generated test copy of Sol.c. On 289 cases across parents and candidates, the native first token and whole-answer exact-match verdict agreed with Python. This does not establish logit agreement or equality of every incorrect continuation. Python uses teacher-forced prefixes. Native decoding is autoregressive. All six repeated initial projections reproduced byte for byte. Fit times were about 3 seconds per router and 5–8 seconds per dialogue arm on this Mac. The training process high-water mark was about 738 MiB. No iPhone latency, memory, throughput or thermal data is available.

[Scores and hashes](results.json) · [Data](data.json) · [Action vocabulary](actions.json) · [Native outputs](parity.json) · [Original diagnostics](original.json)

To reproduce, use the existing SolSearch environment, its original spreadsheet cache, the matching Resources files, Build/functions-v61.npz and Build/dialogue-v61-pairs.npz. The source archive excludes these dependencies. Use a fresh SOL_RUN each time. The report command refreshes results.json with local timing.

~~~sh
export PATH="$HOME/Desktop/SolSearch/.venv/bin:$PATH"
export PYTHONPATH="$PWD/Tools:$HOME/Desktop/SolSearch"
export SOL_RUN="repeat-$(date +%s)"
python Unified/experiment.py
python Unified/parity.py
python Unified/report.py
cmp Unified/data.json "Build/$SOL_RUN/data.json"
cmp Unified/parity.json "Build/$SOL_RUN/parity.json"
~~~

## Recovery

Local baseline 2ffcf946f0fe83d953e86c30bef4c8a4fed00005 and public 9dcb2b355dd25cc5eaf54929a8920527e371baac have identical tracked trees. The immediate research parent is e24dc6f. Use the existing original checkout for build 9 or create a separate detached worktree. The app identifier is one.system42.solphone. For everyday comparisons select Sol v6.1. Before a binary downgrade, back up all app data. Older binaries may omit newer files or fields.

~~~sh
git worktree add --detach ../sol-build9-recovery 2ffcf946f0fe83d953e86c30bef4c8a4fed00005
~~~

For distribution review consult Apple's [App Review guidelines](https://developer.apple.com/app-store/review/guidelines/), [background execution guidance](https://developer.apple.com/documentation/backgroundtasks/choosing-background-strategies-for-your-app), [local notifications](https://developer.apple.com/documentation/usernotifications/scheduling-a-notification-locally-from-your-app) and [directory access](https://developer.apple.com/documentation/uikit/providing-access-to-directories). No background daemon or downloadable code execution was enabled.
