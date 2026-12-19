# Local resources

The project expects four local files in this directory. Git ignores them.

| File | Expected content |
| --- | --- |
| `model.bin` | 507,196,416 bytes of little-endian float32 spreadsheet GPT-2 parameters with the dialogue projection appended. See Tools/prepare.py for tensor order. |
| `functions.bin` | 9,437,184 bytes, the functions-v61 float32 projection of shape 3072 × 768. |
| `tokenizer.json` | The matching vocabulary, BPE scores and 50,257 token strings under vocab, scores and tokens. |
| `Sol-notes.json` | Nonempty array of objects with name and text strings. Use Tests/sample-notes.json for the example suite. |

If you already have compatible resources, copy them locally. If you have the SolSearch NPY cache and the dialogue-v61-pairs.npz and functions-v61.npz checkpoints, pack them with Python 3.10+ and NumPy.

```sh
python3 Tools/prepare.py --cache /path/to/gpt2-small-npy --checkpoints /path/to/checkpoints
```

The packer checks checkpoint metadata, tensor dimensions and hashes. Supply `--manifest /path/to/weights.sha256` to check the base cache too. Use only inputs from a trusted source. The packer supplies the synthetic sample notes if no notes file exists. The tests assume compatible trained weights and the example library. Optional Python/native routing parity checks use Build/decoded.json produced by Tools/eval_sequences.py.

For local use, `python3 Tools/prepare.py --notes /path/to/folder` creates a separate import file in Private. The explicit `--bundle /path/to/folder` option replaces the bundled notes and puts those documents in every subsequent build. These options read plain text and Markdown. Do not redistribute builds containing private data.
