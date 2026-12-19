# Linux Codex request for a sanitized SOL Node export

Please prepare a local directory for David to transfer manually. Leave deployed systems and services unchanged. Include these items from the actual Android checkout.

- Version, build, commit, dirty status, release lineage and changes since Galaxy S4 v0.6.11 build 25 and Sandbox v0.2.0. Identify any differences from the installed APK.
- assets/android-api.json and tools/make-sdk-catalog.py plus a normalized catalogue.json array of function IDs for comparison. Keep aliases, scopes, caller restrictions, argument ranges, units, result and error schemas, freshness rules, consent, cancellation, deadlines and retry semantics.
- Relevant Java and native inference workers, Python worker and broker interfaces, SDK stubs, limits, reset behavior, test vectors and contract tests. Include FunctionGemma provenance, license instructions, tokenizer/template, control tokens, model and runtime version and SHA-256 of the expected weights. Exclude weights.
- docs/{ARCHITECTURE,PYTHON_API,FUNCTIONGEMMA,MANAGEMENT,DISPLAY_CLOCK_CAMERA,UNIVERSAL_RUNTIME}.md and current SOL-37 health, SSE, delegation, result and cancellation schemas.
- Synthetic transcripts and failure fixtures for enrollment, revocation, authenticated discovery, routes and replay checks, service controls, signed updates, consent and controller replies, Clock scheduling and deduplication, ESP, RGB565 byte order and sequences, camera roles and session expiry, GENESIS and virtual device identity.
- Include checksums and redistribution terms. Remove history, personal content, credentials, real endpoint secrets, identifiers, keys, private addresses, captures, binaries and real payloads. Do not publish.

On the Mac from the SOL-v6.2 checkout, substitute the sanitized directory for EXPORT. The comparison reads JSON only. It does not execute imported code or authorize discovered IDs.

~~~sh
mkdir -p Build/linux-review
cp -n "$EXPORT/catalogue.json" Build/linux-review/catalogue.json
python3 Unified/catalogue.py Build/linux-review/catalogue.json
~~~

Review each difference against the raw schemas. Keep the old aliases and add newly documented names to Unified/catalogue.json before regenerating the matrix. No modern peer format has been assumed.
