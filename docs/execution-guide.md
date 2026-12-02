<!--
Copyright 2026 Rohit Dahiya
SPDX-License-Identifier: Apache-2.0
-->

# iOSpectra execution guide

## Configure

Edit `config/pipeline.json`. Set a device identifier and supplied baseline/target version/build labels. Add local IPSW/OTA paths; object entries can specify `Role`, `Path`, and `ExpectedSHA256`. Configure the source type, output workspace (relative to the config file’s directory, or an absolute path such as `E:\iOSResearch\data` for a separate drive), executable paths, stage list, and resource limits. Set `approvalPolicy.authorizedResearch` only for authorized work. The program does not verify Apple release pairings from labels alone; local IPSW metadata must match where available.


## Environment preflight

The default `environment` stage records each detected tool's path, reported version, probe result, and a useful message in `environment.json`. It never installs software. Operational stages run under Windows PowerShell 5.1. Missing or unverified dependencies block only the stages that use them; the report stage is still attempted so the run records what was skipped and why.

For a normal native-Windows workflow, configure `toolPaths.ipsw`, `toolPaths.ghidra`, `toolPaths.binDiff`, and `toolPaths.python` as needed. Install the BinExport extension into the active Ghidra user's Extensions directory. Python 3 is required for BinDiff SQLite parsing. `toolPaths.java` and `toolPaths.sevenZip` are diagnostics, not independent hard requirements; the Ghidra headless probe confirms whether its own runtime can start. Local inventory can read `BuildManifest.plist` without `ipsw`, but the CLI is used for metadata fallback and by extraction/shared-cache stages.

When `adapters.wsl.enabled` is true, Windows extraction additionally needs the configured WSL2 distribution and `toolPaths.ipswWsl`, an absolute Linux path to the Linux `ipsw` executable. The preflight verifies that it runs and reports the same version as the configured Windows `ipsw` executable. No tool is installed automatically.

## Offline verification and mock

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\Run-MockTests.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Start-IOSResearch.ps1 -Device 'iPhone15,2' -BaselineVersion '17.0' -BaselineBuild '21A329' -TargetVersion '17.1' -TargetBuild '21B74' -Mock
```

`-Mock` does not read firmware paths. `-WhatIf` validates and prints a plan without creating state or outputs. Stage names can be selected using `-Stage inventory,extract`; `-ResumeRunId` continues an existing record.

## Local stages

Inventory only locally supplied files:

```powershell
.\Start-IOSResearch.ps1 -Stage inventory -AllowFirmwareAccess -AuthorizedResearch
```

Run actual extraction only after reviewing local paths and granting both explicit gates:

```powershell
.\Start-IOSResearch.ps1 -Stage extract -AllowFirmwareAccess -AllowExtraction -AuthorizedResearch
```

The pipeline tags completed full-firmware extraction outputs with their baseline/target roles. Save the `RunId` returned by `extract`, then resume that same run so later stages can consume its outputs. To extract selected shared-cache images as Mach-O inputs, configure `sharedCacheArchitectures`, `components`, and a positive `resourceLimits.maxDylibExtractions`; explicitly run the stages with all three gates:

```powershell
.\Start-IOSResearch.ps1 -ResumeRunId '<run-id>' -Stage shared-cache,macho,binary-diff,candidates,report `
  -AllowFirmwareAccess -AllowExtraction -AuthorizedResearch -AnalyzeFunctions
```

The `macho` stage discovers completed per-image outputs automatically. Set `analysisInputPaths` only when you want to use caller-supplied binary files or roots. `-AnalyzeFunctions` runs Ghidra on changed binaries (bounded by `maxGhidraBinaries`), exports function inventories, exports BinExport, and runs BinDiff. The adapter supports the upstream `BinExport.java` headless workflow through a generated `BinExport.properties` file, as well as distributions that ship a dedicated `BinExportHeadless.java` wrapper. Alternatively, `binExportPairs` can name existing exports. The real synthetic Windows integration validated this path on generated PE fixtures; firmware extraction and iOS firmware comparison remain unverified.
