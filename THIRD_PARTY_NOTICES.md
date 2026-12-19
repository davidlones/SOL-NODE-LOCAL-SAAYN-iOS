# Provenance

Core/Sol.c adapts the native inference helper from [SOL Node for Android](https://github.com/davidlones/SOL-NODE-LOCAL-SAAYN) for Apple Accelerate. The Android MIT copyright notice is retained in LICENSE and included in the application bundle.

The project builds on [Spreadsheets Are All You Need](https://github.com/ianand/spreadsheets-are-all-you-need) and the GPT-2 architecture. This source release excludes upstream workbooks, vocabulary data, model tensors, trained checkpoints and user documents. The MIT grant covers the SOL source and accompanying documentation. External resources and dependencies retain their own terms.

The native target links Apple system frameworks. The offline preparation and training tools use NumPy and, for training, the separately supplied SolSearch Python implementation. No Apple SDK, NumPy distribution or external Python package is bundled.
