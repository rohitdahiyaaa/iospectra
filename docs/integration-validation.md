<!--
Copyright 2026 Rohit Dahiya
SPDX-License-Identifier: Apache-2.0
-->

# Synthetic Ghidra/BinExport/BinDiff integration evidence

This validation used two locally generated Windows PE executables under the ignored integration workspace. It did not use Apple firmware. The detailed host logs and Ghidra projects remain local because they contain machine-specific paths; this summary preserves reproducible facts without those paths.

## Versions

- Windows PowerShell: 5.1.26100.9818
- Ghidra: 12.1.4
- BinExport Ghidra extension: 12.1.4; `BinExportHeadless.java` selected
- BinDiff: 8 (`@568181968`, Sep 25 2023)
- Python: 3.13.14; Java: 21.0.12.1; MinGW GCC: 6.3.0

## Run and artifacts

The reusable harness compiles fixtures from `integration-tests/fixtures`, runs Ghidra/BinExport on both, and invokes the pipeline stages. Replace the example tool paths with your own local installations:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\integration-tests\Run-SyntheticIntegration.ps1 `
  -GhidraCommand 'C:\tools\ghidra\ghidraRun.bat' `
  -BinDiffCommand 'C:\tools\BinDiff\bin\bindiff.exe' `
  -PythonCommand 'C:\tools\Python\python.exe' `
  -CompilerCommand 'gcc.exe'
```

Ghidra imported and analyzed both executable fixtures (exit code 0; four functions each). Its logs record execution of the actual `BinExportHeadless.java` from the installed extension and successful non-empty exports:

| Artifact | Size | SHA-256 |
| --- | ---: | --- |
| Baseline `.BinExport` | 1,513 bytes | `04F89AD3C98EDF60CC9991335652CE899B12EB0BE5723FA81414976D6C5D2707` |
| Target `.BinExport` | 1,781 bytes | `C24C191F0D2D4EC4C4BCF3F665AC7DDDC2E8D147E5A284B1804469C4718675FE` |
| BinDiff `.BinDiff` | 53,248 bytes | `55A8028AEA40A10DDA56CB57906AA1A2DC9C69F5FE382E41390187DF762CD944` |
| BinDiff `.results` | 6,146 bytes | `567D7E919581754702597D8E34C28CFC0AA5271A2E6925374F18DCCF860F55E3` |
| Generated research report | 3,642 bytes | `F4C28E6679B971C0A81A9712246E11145E141EB843044E826BA927CFB8F84D45` |

The actual BinDiff CLI was invoked with `--primary`, `--secondary`, and `--output_dir` (plus `--output_format=bin,log`) and exited 0. The project parser read the generated database and produced **4 matched, 3 changed, 0 added, 0 removed** records. The changed list has three entries; all four matches are included in the matched count. BinDiff paired fixture functions with renamed symbols as low-similarity changes, so the fixture did not produce separate added/removed rows.

The reusable harness run `20261202T200806Z-161b4359` and pipeline run `20261202T200910Z-c243b929` completed Ghidra imports/exports and `binary-diff`, `candidates`, and `report`, each with exit code 0. The generated report and candidate results distinguish observations from vulnerability findings. This caller-supplied export workflow did not run Mach-O inventory comparison. Harness outputs are retained beneath the ignored `integration-tests/results` directory.

## Interpretation

This is genuine integration evidence for Ghidra import/headless analysis, BinExport generation, actual BinDiff database generation, the project parser, and report generation on synthetic executables. It does not validate IPSW/OTA extraction, shared-cache extraction, iOS Mach-O function matching, Apple firmware comparison, or clean-machine installation. Keep the local integration logs and projects out of shared archives because they contain machine-specific data.
