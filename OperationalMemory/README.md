# SOL v6.2 — Compositional Protocol Learning and Operational Memory

**The model tracked positions better than names.** With a compact record of completed work, predicting a request position led to 12 and 13 ordered completions out of 16 native two-step trials. With the same record, predicting names led to one success in each seed. After renaming the payload symbols, none of eight tasks per seed finished. The position models often remembered which step came next and then repeated a completed operation.

This is a local research branch from build 9. All prompts, observations and effects are synthetic. The phone, real tool dispatcher, Android app and live services are unchanged. No candidate is recommended for deployment.

## Controlled comparison

The caller supplies an ordered request. The history arm receives the observation stream. The state arm receives the requested list and completed list in request order. A deterministic reducer ignores unrelated observations, treats duplicates as one, leaves missing results pending, and reopens conflicting results. A complete observation resolves an incomplete one. Only offline gold records contain pending, next and finished. No model input includes these answers. The state arm benefits from preprocessing. This does not demonstrate learned conflict resolution or persistent memory across sessions.

The second experiment replaces literal name output with A, B, C or done. A fixed decoder maps the position back to a requested item. Only A and B are positive training targets. In the invented protocol the explicit completion symbol Mu also becomes done in the position arm. This reduces the vocabulary, unifies completion signals and removes name copying. It is an exploratory comparison after inspecting the name results. The gain cannot be attributed solely to state representation.

| Input and target | Next decision /160, seeds 61 and 97 | Ordered native runs /16, seeds 61 and 97 |
|---|---:|---:|
| History, name | 72, 75 | 0, 0 |
| State, name | 68, 74 | 1, 1 |
| History, position | 123, 126 | 0, 2 |
| State, position | 136, 137 | 12, 13 |

Each next-decision score compares the first predicted token against the expected action. A constant first-position guess gets 80/160. The native Swift and C harness requires an action followed by EOS, supplies only observations of the actions actually taken, and checks the final completion signal. It stops on an invalid or repeated operation or a bounded step limit. In all four state/position failures for seed 61 and all three for seed 97 the model repeated an operation. The two seeds saw the same requests. They are not independent samples of new tasks.

The SOL alphabet contains history, imports, search, node and models. The artificial alphabet uses Ko, Ve, Ra, Qi and Za with ZOR, VEK, NUL, NIM and FEP markers. These are arbitrary roles assigned to existing GPT-2 pieces. No embeddings were added. Five adjacent unordered pairs per alphabet train both orders. One diagonal pair per alphabet is reserved for development and four for test. The 160 cases are 16 ordered pairs times ten observation patterns. The 250 training rows include single requests. Only 100 training state strings are distinct after reduction.

Reversing observations over familiar tasks deliberately leaves 80 state inputs identical to training inputs. These are invariance checks. The 80 renamed-payload probes, 80 changed-opcode probes and 240 triple probes are separate challenges. Across both seeds all four designs finished zero of eight renamed, zero of eight changed-opcode and zero of twenty three-operation native runs per design and seed. Despite 56/80 correct individual renamed decisions for each state/position model, neither produced the correct stop signal for any of the eight already complete cases. The result points to a completion failure. The third position was never a positive training example, so triple failures have a separate confound.

## Dialogue and evidence

A separate full-vocabulary dialogue projection was trained on 165 observation-linked examples with 975 answer and EOS labels. Its development set contained 24 examples. On 96 held-out pair examples it reproduced 20/48 factual responses and 6/48 pending-work explanations exactly. The prior projection scored 0/96 under this strict template check. Changing one color while holding the request fixed produced both correct answers in 7/8 cases and 9/10 triple cases. The latter tests factual copying, not three-operation sequencing. A copied color is much easier than resolving unfinished work.

The dialogue decoder received raw observations independently of the router. Successful routing and verbalization were measured separately. This experiment starts with parsed requests. It does not measure natural-language intent extraction, live chat success or the original ten regressions.

## Reproduction

Use a clean macOS checkout with Xcode command-line tools and the existing Desktop/SolSearch environment. Supply the two original build 9 NPZ files and three public-source build resources listed in input.sha. No private notes, network calls or installations are needed. From the branch root run

    bash OperationalMemory/run.sh

The script refuses to replace an existing Build/v62 run. The original source and weights are fingerprinted. Ignore Build/v62 in Git. It holds the frozen event and dialogue JSONL, training curves, weights, prediction traces, generated C probe, native binaries and timings. The manifest pins the data before training. The results file records selected epochs, hashes, aggregate scores and native outcomes. To roll back, leave this worktree and return to build 9. No app files were switched.

All trainable matrices are independent copies of the spreadsheet GPT-2 block 11 MLP output projection. Adam uses batch size 64. Short name runs use 28 epochs at 0.00028, longer name and position arms use 112 epochs at 0.00055, with 500 supervised tokens per epoch. The dialogue run uses seed 61 and 18 epochs at 0.00022. Selection uses minimum development token loss. It can choose different epochs for different arms. Only the four longer routing designs appear in the comparison table. Prompt and externally supplied observation tokens have no loss. Exact greedy sequence correctness requires every gold-path argmax, including EOS, to match. A later gold token cannot repair an earlier error.

The isolated harness changes the C output vocabulary in a generated copy and inserts the tuned dialogue projection in a scratch model. The Swift/C engine ran on macOS. NumPy reproduced 154 sampled native routing steps including EOS checks and 24/24 dialogue outputs. This is parity, not accuracy. Six of those 24 answers matched the reference. No simulator or physical-device run was attempted.

The next test should train on several randomized alphabets and vary the completion token independently of action naming. Include three-step training with disjoint held-out combinations and a simple deterministic set-difference baseline. When requests and completions are already structured, the reducer can compute the next index exactly. The practical model question is whether it can infer that structure from noisy text.
