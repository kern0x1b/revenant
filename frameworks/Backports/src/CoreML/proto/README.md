# The Core ML model schema, vendored

These are **Apple's**, from `coremltools/mlmodel/format/` on
<https://github.com/apple/coremltools> — `Model.proto`, `FeatureTypes.proto`, `Parameters.proto`,
`DataStructures.proto`, `TreeEnsemble.proto` and `NeuralNetwork.proto`, with `LICENSE.txt` beside
them.

**The licence is BSD-3-Clause**, as stated in the vendored `LICENSE.txt`, which travels with the files.

**Pinned at `v3.0-beta`, commit `22088dd56d34a4da76122d36053e6bbcc69e424f`.**

A `.mlmodel` is a protobuf over this schema, so a writer uses these definitions. `CoreML/Codec.swift` implements the
wire format only; every field number the model messages use is read from these files.

Nothing is generated from them: this target has no protobuf compiler. A new field takes its number from these files.
