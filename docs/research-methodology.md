<!--
Copyright 2026 Rohit Dahiya
SPDX-License-Identifier: Apache-2.0
-->

# iOSpectra research methodology

## Evidence levels

- **Verified facts:** file path/name, byte size, SHA-256, parsed Mach-O metadata, tool-reported version, and metadata explicitly present in the input.
- **Automated observations:** matching by UUID/architecture or name/architecture, hash equality/change, added/removed binaries, parsed dependencies/symbols, and Ghidra function byte fingerprints.
- **Heuristic rankings:** component weights and security-relevant function-name tokens used to prioritize human review. These rankings do not establish a bug.
- **Manual validation:** inspect relevant source/decompiled logic, control/data flow, bounds and integer behavior, memory ownership, parser validation, error paths, and platform context. Verify that apparent differences are not rebasing, relocation, compiler, or symbol artifacts before making a security claim.

## Candidate interpretation

For each candidate, preserve component/binary identifiers, baseline and target labels, matching evidence, comparison evidence, heuristic score and triage confidence, rationale, and next manual step. Where BinDiff ran, its database-provided function confidence and similarity remain in the comparison evidence as separate fields; they are not substituted with the candidate's heuristic triage confidence. Treat missing symbols and incomplete matching as limitations. No CVE, exploitability, or vulnerability claim is generated. Responsible disclosure remains a researcher task after validation.

## Comparison cautions

A changed SHA-256 proves the file bytes differ, not that executable logic changed. Exact function byte hashes are sensitive to addresses, relocations, compiler output, and instruction layout. Name-based function alignment may miss renamed or stripped functions. BinDiff's native confidence and similarity are useful matching evidence, not evidence of a vulnerability; changed-by-similarity classification is a triage aid. Validate results against independent metadata and manually inspect promising changes.
