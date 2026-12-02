<!--
Copyright 2026 Rohit Dahiya
SPDX-License-Identifier: Apache-2.0
-->

# iOSpectra on Windows 11 (Windows PowerShell 5.1)

This guide configures locally installed tools. iOSpectra detects and validates tools but does not download or install them. The versions below are the versions exercised for the synthetic integration in this validation project; they are evidence, not a required newest-version matrix.

## Requirements and official sources

| Tool | Purpose | Official source |
| --- | --- | --- |
| Windows PowerShell 5.1 | Pipeline host (included with supported Windows) | [Microsoft PowerShell documentation](https://learn.microsoft.com/powershell/scripting/overview) |
| Python 3 with `sqlite3` | Parse BinDiff database | [python.org downloads](https://www.python.org/downloads/windows/) |
| Java runtime supported by Ghidra | Run Ghidra headless | [Eclipse Temurin](https://adoptium.net/temurin/releases/) or the JDK vendor specified by Ghidra |
| Ghidra | Disassembly and analysis | [NSA Ghidra releases](https://github.com/NationalSecurityAgency/ghidra/releases) |
| BinExport Ghidra extension | Export analysis to BinExport | [Google BinExport releases](https://github.com/google/binexport/releases) |
| BinDiff | Compare BinExport databases | [Google BinDiff releases](https://github.com/google/bindiff/releases) |
| `ipsw` | Inspect/extract local Apple firmware and shared caches | [blacktop/ipsw releases](https://github.com/blacktop/ipsw/releases) |
| 7-Zip (optional) | Archive operations where configured | [7-Zip downloads](https://www.7-zip.org/download.html) |

For the validated integration, the observed tools were Windows PowerShell `5.1.26100.9818`, Python `3.13.14`, Java `21.0.12.1`, Ghidra `12.1.4`, BinExport extension `12.1.4`, BinDiff `8 (@568181968, Sep 25 2023)`, `ipsw 3.1.746`, and 7-Zip `26.06`. A different Ghidra build may require a different Java runtime. Follow that release's own install guide and verify Ghidra can start before configuring iOSpectra.

## Install tools manually

1. Install or enable the Windows PowerShell 5.1 included with Windows 11. Run `powershell.exe`, not `pwsh.exe`, for project commands.
2. Install Python 3 from python.org. Ensure `python.exe` is discoverable, or set `toolPaths.python` to its full path. Verify `python --version` and `python -c "import sqlite3; print(sqlite3.sqlite_version)"`.
3. Install a Java runtime supported by the selected Ghidra release. Verify `java -version`.
4. Download a Ghidra binary release from NSA's release page and extract it to a stable local directory. Do not extract over an existing installation. Set `toolPaths.ghidra` to the installation's `ghidraRun.bat` (or another Ghidra launcher found on `PATH`); the adapter locates `support\analyzeHeadless.bat` beside that launcher and validates the actual headless help output.
5. Install the Google BinExport extension release compatible with the Ghidra application. Follow the extension's instructions to place it in the Ghidra installation or user extension directory. Ensure the extension metadata version matches the Ghidra application version. iOSpectra searches all eligible extension directories and globally prefers a valid `BinExportHeadless.java` script.
6. Install BinDiff from its official release. Set `toolPaths.binDiff` to `bindiff.exe`. Confirm the executable accepts `--primary`, `--secondary`, and `--output_dir`.
7. Install `ipsw` only if you plan inventory fallback, extraction, or shared-cache work. Set `toolPaths.ipsw` to the executable path if it is not on `PATH`.
8. Install 7-Zip only for configured archive workflows that require it. WSL is optional and only needed when the WSL adapter is explicitly enabled.

The project does not automatically install, update, or replace these tools. Check upstream documentation and license terms for your selected versions.

## Configure a local copy

Copy `config/pipeline.json` to a private configuration file outside version control, or make a local-only copy within your workspace that is excluded from sharing. Set:

- `toolPaths.*` to installed executables when they are not on `PATH`.
- `outputWorkspace` to a writable directory with sufficient disk space. Prefer a research-data drive outside the source checkout.
- `inputFirmwarePaths` to explicit local firmware file entries, with `Role` (`baseline` or `target`), `Path`, and optional `ExpectedSHA256`.
- Baseline/target build and version labels from known provenance. These are user labels; iOSpectra does not independently certify Apple release pairings.
- `approvalPolicy.authorizedResearch` only after confirming authorization. Keep `downloadsEnabled` false; iOSpectra does not download firmware.

The checked-in configuration deliberately has no input firmware paths and does not authorize research or extraction. Inspect the configuration schema and defaults in `config/pipeline.json` before changing it.

## Preflight and first run

From the repository root:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Start-IOSResearch.ps1 `
  -Device 'iPhone15,2' -BaselineBuild '21A329' -TargetBuild '21B74' `
  -Stage validate,environment,report -WhatIf
```

Then run the mock/reliability suites as described in the README. For a first local input check, use inventory only and pass the explicit authorization flags:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Start-IOSResearch.ps1 `
  -Device 'iPhone15,2' -BaselineBuild '21A329' -TargetBuild '21B74' `
  -Stage inventory -AllowFirmwareAccess -AuthorizedResearch
```

Review the environment report and stage readiness before extraction. Extraction requires its separate `-AllowExtraction` flag. Save the printed run ID. Use `-ResumeRunId` for subsequent stages; the project checks whether recorded input/configuration hashes still permit safe reuse.

## Example: compare two existing BinExport files

After Ghidra has exported baseline and target function data, configure a private copy with a `binExportPairs` item containing `BaselineBinExport` and `TargetBinExport`, set `stages` to `binary-diff`, `candidates`, and `report`, and set `outputWorkspace`. Then run:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Start-IOSResearch.ps1 `
  -ConfigPath .\config\my-local-pipeline.json `
  -Device 'iPhone15,2' -BaselineBuild '21A329' -TargetBuild '21B74' `
  -Stage binary-diff,candidates,report -AllowFirmwareAccess -AuthorizedResearch
```

This path invokes actual BinDiff and parses its SQLite database. It does not prove firmware extraction or Ghidra export for those inputs unless those stages were separately run and their outputs validated.

## Validation boundaries

This checkout has mock and reliability test suites and a real synthetic Windows integration for Ghidra, BinExport, BinDiff, parser, and report stages. No clean Windows installation was performed, and no Apple IPSW/OTA was extracted or analyzed in the recorded integration. Preflight success verifies detectable command interfaces and compatibility metadata; it does not guarantee that every stage succeeds on a given firmware.
