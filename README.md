# SOL Node for iPhone

Sol · v6.2, build 12 · iOS 17+ · SwiftUI, C and Accelerate

This is the iPhone companion to [SOL Node for Android](https://github.com/davidlones/SOL-NODE-LOCAL-SAAYN). It runs a spreadsheet-derived GPT-2 model and searches notes locally. The development target is iPhone 15 Pro.

See the [unified node report](Unified/README.md), [coverage matrix](Unified/Parity.md) and [Linux request](Unified/Linux-export.md).

**Source checkout.** This repository includes the app, inference engine, Xcode project, training recipes and tests. The standard build requires separately supplied resources. Run bash Tools/device-only.sh to compile an isolated simulator build without models. No personal library, trained weights, signing identity or installable binary is included.

## Try the command parser

With Xcode selected on an Apple silicon Mac, run the following from the checkout. This check needs no weights or personal notes.

```sh
bash Tools/check-calls.sh
```

## Use Sol

The top bar switches the next response between Sol v6.2, Sol v6.1, Original and Draft. Changing modes preserves the conversation, unsent text and pinned passage. Sol v6.1 restores the build 9 routing and guide excerpt strategy within the current app, using the same tuned weights and updated guide. Only v6.2 adds automatic device and guide rules. Explicit local device commands remain available across modes.

- **Chat** keeps recent turns in the prompt. Tap a starter to edit it, then send. Reply details shows the serialized model input, source, function and stop reason. You can stop a generation or save a local snapshot.
- **Library** combines keyword search with spreadsheet token embeddings. Switch to Semantic for vector search alone. Open a result to inspect its lines or pin a passage to a question.
- **Node** shows device status and offers a next-token check with the original weights. Try `Hello` and expect token 11, a comma.

| Example | What happens |
| --- | --- |
| `How do I save chats?` | Auto uses local guide evidence for this question. Explicit /ask and /readme still enter the established parser. |
| `/ask(search=hybrid) What memory systems does Sol use?` | Request a library search. A manual pin takes priority. |
| `/readme How do I import notes?` | Retrieve guide context and generate a reply. |
| `/readme(cache_only=true)` | Return the entire authored guide without generation. |

Only the explicit `cache_only=true` parameter enables cached replies. The switch edits the call itself. A cache miss never triggers generation. The model cannot select cache-only mode. Calls are limited to local operations.

## Build and test

1. Supply the four files listed in [Resources](Resources/README.md). The sample library has two synthetic notes. The seven guide chapters are compiled from Swift.
2. Open `SolPhone.xcodeproj` in Xcode. For a device, select your own team and an available bundle identifier. The provided build scripts produce unsigned arm64 apps.
3. Run the checks below. The host suite uses the shared engine on macOS. Verification compares each built bundle with the local resources and repeats the suite against those files.

```sh
bash Tools/host.sh
bash Tools/build.sh device
bash Tools/build.sh simulator
bash Tools/verify.sh
```

## Model and limitations

The C runtime maps the weights read-only and uses a per-request attention cache. The dialogue-v61-pairs and functions-v61 projections replace the last feed-forward output matrix for separate passes. The call pass decodes up to 64 steps over 25 tied vocabulary rows, including the end token. Swift validates the full sequence before dispatch. Reply details shows the executed call and the separate input sent to the dialogue pass. The vocabulary embeddings used in search are unchanged.

The model accepts up to 336 input tokens and generates up to 176 more. It normalizes input to printable English. It can misroute a question, invent details, repeat text or stop early. Check the cited passage. Short examples from the training set do not establish general conversation quality.

The optional training scripts in Tools use an external SolSearch Python environment, NumPy, a local spreadsheet cache and prior checkpoints. They document the development workflow. This checkout alone cannot reproduce the trained weights.

## Privacy and license

Bundled documents are readable inside a built app. Use synthetic notes for builds you share. Imports and saved conversations can contain sensitive text. Resetting imports leaves saved snapshots intact. Cloud reasoning is an explicit, reviewed action. Live server behavior remains unverified. Active chat is persisted. Saved snapshots remain separate.

Published under the [MIT License](LICENSE), matching the Android project. See [third-party notices](THIRD_PARTY_NOTICES.md) for provenance and resource scope.

See [v6.1 training and evaluation](V6.1.md) for the call grammar, regression results and limitations.
