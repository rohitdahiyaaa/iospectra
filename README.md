<!--
Copyright 2026 Rohit Dahiya
SPDX-License-Identifier: Apache-2.0
-->

# iOSpectra
visit - https://rohitdahiyaaa.github.io/iospectra/
**Open-Source iOS Firmware Research & Binary Analysis Framework**  
*Automated. Local. Reproducible. Security Research.*

iOSpectra is a Windows PowerShell 5.1 workflow for authorized iOS firmware inventory, extraction, Mach-O and shared-cache analysis, function comparison, heuristic research prioritization, and auditable reports. It orchestrates locally installed tools. It does not download firmware, install dependencies, call an AI service, or require an API key at runtime.

> This repository is a validation project. Mock and synthetic executable evidence is available; real Apple firmware extraction and a complete firmware-to-report analysis have not been validated. Automated candidates are research leads, never confirmed vulnerabilities.

## How it works

The PowerShell module keeps configuration, environment probes, stage orchestration, run state, and reports in one local workflow. External tools perform archive and binary analysis. Runs retain stage status, input hashes, tool probes, logs, and artifacts so that completed stages can be reused only when recorded inputs and configuration still match.

```text
local IPSW / OTA
   ├─ validate and inventory
   ├─ explicitly authorized extraction (ipsw; optional 7-Zip/WSL paths)
   ├─ shared-cache and Mach-O inventory
   └─ Ghidra headless → BinExport → BinDiff → SQLite parser
                                      └─ heuristic candidates → reports + run state
```

Stages can be selected or resumed. Extraction requires explicit authorization flags and configuration; firmware acquisition is not part of the project. See [architecture](docs/architecture.md), [methodology](docs/research-methodology.md), and [execution guide](docs/execution-guide.md).

## Requirements

- Windows 11 and **Windows PowerShell 5.1** (`powershell.exe`). PowerShell 7 is rejected for operational stages.
- Python 3 with the standard-library `sqlite3` module for BinDiff parsing.
- For firmware work: a locally obtained `ipsw` executable supporting the commands used by the selected stages.
- For Ghidra analysis: Ghidra headless launcher plus a compatible BinExport extension/script.
- For function comparisons: BinDiff CLI supporting `--primary`, `--secondary`, and `--output_dir`.
- Java is needed by the installed Ghidra distribution. 7-Zip and WSL are only needed for configured workflows that use them.

The environment stage detects and probes tools; it never installs them. For current official download sources and a fresh Windows setup, see [Windows installation](docs/windows-installation.md). Tool version compatibility depends on the installed distribution and extension metadata; preflight does not prove all analysis behavior.

## Quick start

From the project root in Windows PowerShell 5.1:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\Run-MockTests.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\Run-ReliabilityTests.ps1
```

Run a harmless offline demonstration:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Start-IOSResearch.ps1 `
  -Device 'iPhone15,2' `
  -BaselineVersion '17.0' -BaselineBuild '21A329' `
  -TargetVersion '17.1' -TargetBuild '21B74' `
  -Mock
```

Mock mode does not open firmware inputs and marks results as simulated. Inspect `config/pipeline.json` before a local analysis. Its checked-in defaults contain no firmware paths, disable downloads, and do not authorize research or extraction.

## Configure and run local firmware research

Use a copy of `config/pipeline.json` for local settings. Set `inputFirmwarePaths` to the files you already obtained and are authorized to analyze. For a baseline and target, entries can specify `Role`, `Path`, and optionally `ExpectedSHA256`. Configure tool paths, output workspace, builds, and resource limits. Keep credentials and local-only paths out of shared project files.

First inventory inputs without extracting them:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Start-IOSResearch.ps1 `
  -Device 'iPhone15,2' -BaselineBuild '21A329' -TargetBuild '21B74' `
  -Stage inventory -AllowFirmwareAccess -AuthorizedResearch
```

Extraction is a separate, explicitly gated stage:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Start-IOSResearch.ps1 `
  -Device 'iPhone15,2' -BaselineBuild '21A329' -TargetBuild '21B74' `
  -Stage extract -AllowFirmwareAccess -AllowExtraction -AuthorizedResearch
```

Save the run ID and resume only that compatible run for later stages:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Start-IOSResearch.ps1 `
  -Device 'iPhone15,2' -BaselineBuild '21A329' -TargetBuild '21B74' `
  -ResumeRunId '<run-id>' -Stage shared-cache,macho,binary-diff,candidates,report `
  -AllowFirmwareAccess -AllowExtraction -AuthorizedResearch
```

For two existing BinExport artifacts, configure `binExportPairs` and select `binary-diff,candidates,report`; this runs BinDiff and the project parser without creating a new Ghidra analysis. See [execution guide](docs/execution-guide.md) for exact configuration and `-WhatIf` usage.

## Reports and interpretation

Runs are written under `outputWorkspace\runs\<run-id>`. Reports separate stage status, tool versions, observed input hashes, binary/function comparison data, and ranked heuristic candidates. A stage may be completed, failed, interrupted, blocked, skipped, or unverified; report exit status summarizes the run, not proof that every optional stage ran. Candidate ranking is a triage aid. Human review must validate architecture, control flow, call sites, data flow, and possible build or relocation effects.

Function matching is heuristic. Renamed, split, merged, stripped, rebased, or optimized functions may be missed or paired incorrectly. A code difference is not a vulnerability, exploitability assessment, CVE match, or disclosure status.

## Validation evidence and limitations

- **Windows PowerShell 5.1 mock suite:** 121 assertions passed in the current development session.
- **Reliability suite:** 18 assertions passed in the current development session.
- **Real synthetic integration:** Ghidra 12.1.4 imported two locally generated PE fixtures and generated non-empty BinExport files using the installed BinExport 12.1.4 `BinExportHeadless.java`; BinDiff 8 generated a real database, and the pipeline parser produced four function matches including three changed records. The fixtures are not Apple firmware. See the sanitized [integration validation record](docs/integration-validation.md); detailed machine-local logs and projects are excluded from release archives.
- **Not validated:** complete IPSW/OTA extraction, real Apple shared-cache extraction, end-to-end real firmware comparison, clean-machine first install, and all supported external tool/version combinations.

Preflight means required command interfaces were detected and probed. It does not replace a real artifact-producing integration check. See [troubleshooting](docs/troubleshooting.md) and [Windows installation](docs/windows-installation.md).

## Security, responsible use, and dependencies

Use only firmware and binaries you are authorized to possess and analyze. Keep input hashes and provenance with research records. Firmware is never downloaded automatically. Reports do not send data off-device. Review the licenses and terms for every separately installed tool before use or redistribution; iOSpectra does not bundle those tools. See [third-party notices and publication checklist](docs/third-party-notices.md).

Project license: [Apache-2.0](LICENSE). Copyright holder: Rohit Dahiya. The project license covers original iOSpectra contributions; separately installed third-party tools retain their own licenses.

## Current release status

This is a validation-stage project, not a stable release. The tests and synthetic integration support continued development; they do not establish broad production readiness. Remaining publication work includes fresh-machine validation, real authorized firmware workflow validation, and review of third-party tool terms for the exact versions selected.
