<!--
Copyright 2026 Rohit Dahiya
SPDX-License-Identifier: Apache-2.0
-->

# iOSpectra architecture

## Pipeline modules

`Start-IOSResearch.ps1` loads the checked-in config, validates identifiers and stage names, invokes orchestration, and persists a uniquely named environment snapshot. `IosResearchPipeline.psm1` coordinates stages, authorization gates, run state, logs, and dependencies. Focused modules implement config validation, environment probes, firmware inventory, `ipsw` extraction, dyld cache inventory and optional image extraction, Mach-O parsing, binary comparisons, candidate ranking, and reports. The Ghidra adapter runs the checked-in Java function exporter and can run the installed, version-matched BinExport script. The BinDiff adapter parses the resulting SQLite database with the Python standard library.

## Data flow and stage dependencies

```text
validate -> environment -> inventory -> extract -> shared-cache -> macho -> binary-diff -> candidates -> report
              environment probes are recorded; tool gates apply only to dependent stages
```

Stages use role-tagged prior results where available and can run from configured local roots. `inventory` hashes local input files and reads available IPSW/OTA metadata. `extract` calls only local `ipsw extract`; no remote option is used. `shared-cache` calls verified `ipsw dyld info` and calls `ipsw dyld extract` for individual images only with explicit extraction approval. It filters cache architectures and image install names by component. `macho` prefers completed per-image extraction outputs, then completed firmware extraction directories, and finally configured `analysisInputPaths`. `binary-diff` consumes the Mach-O stage's baseline and target inventories. With `-AnalyzeFunctions`, changed binaries go through Ghidra and BinExport, then BinDiff; caller-supplied exports are also supported. Parsed native confidence and similarity are attached to function evidence. `candidates` ranks evidence without asserting vulnerability. `report` records provenance and limitations.

## State and resumability

Each run has a unique ID and directory. `run.json` records requested device/build labels, config hash, tool inventory, input hashes, stage status, timestamps, exit codes, validation details, and output paths. Logs are JSONL. New records and report artifacts use create-new behavior; state updates only apply to that run ID. Resume reuses successful stages when their relevant inputs and config are unchanged; input/config changes invalidate dependent stages. Failed/interrupted stages record failure details. Retried operations use new output attempts or directories; old artifacts remain.

The input hash manifest uses SHA-256 and includes configured firmware paths, analysis paths, shared-cache paths, and BinExport files when firmware access was explicitly approved. Directory input is hashed file-by-file in sorted path order. Mock mode does not open these inputs.

## Authorization and safety

`-AuthorizedResearch` and `-AllowFirmwareAccess` are required for real local firmware reading. Extraction additionally requires `-AllowExtraction`, and configuration authorization must be true. No network is used by the implemented pipeline. The approved download adapter always fails closed. No firmware modification, device operation, exploit execution, installation, ACL change, or cleanup is performed. Tests use synthetic temporary files and do not execute `ipsw` extraction.

## Evidence and limitations

Observed metadata and hashes are facts about the files processed. Binary identity uses UUID/architecture first and name/architecture fallback; this is matching evidence, not a numeric confidence score. Equal whole-file SHA-256 means byte-identical; changed hashes mean byte-changed and do not establish semantic changes. Ghidra function fingerprints are exact instruction-byte hashes plus names and can be affected by relocation. BinDiff confidence and similarity are copied from its result database without recalculation. Candidate scores and their low triage confidence are separate heuristics and require manual validation.

The Windows synthetic integration exercised Ghidra headless import and function inventory, BinExport export, BinDiff database generation, parsing, candidate ranking, and report generation on locally generated PE fixtures. This does not validate Apple firmware extraction, shared-cache processing, or cross-build iOS firmware comparison. The checked-in SQLite parser fixture remains a separate mock test.
