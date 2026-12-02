<!--
Copyright 2026 Rohit Dahiya
SPDX-License-Identifier: Apache-2.0
-->

# iOSpectra troubleshooting

- **Config validation fails:** inspect JSON syntax, required properties, positive resource limits, supported source type, and stage names. Keep version/build fields as supplied labels; do not rely on them as external verification.
- **Input missing or hash mismatch:** use an absolute or config-relative local path and verify expected SHA-256 independently. Inventory does not download missing inputs.
- **Tool unavailable:** set the executable path under `toolPaths`. Preflight runs version/help probes; a resolved executable that fails its probe is marked unverified. Operational stages require Windows PowerShell 5.1. Local inventory can parse `BuildManifest.plist` without `ipsw`; the CLI is used only as a metadata fallback or by extraction/shared-cache stages.
- **`ipsw` capability rejected:** install or point to a version whose actual help exposes the options needed by the selected stages. The `dyld extract` interface is checked only when per-image shared-cache extraction is enabled. This pipeline does not install tools.
- **Stage cannot resume:** inspect `run.json` and `pipeline.log`; changed config/input hashes invalidate dependent stages. Resume the same RunId and select the failed/invalidated stages. Existing output directories are retained.
- **Ghidra does not start:** verify `toolPaths.ghidra`, the Java runtime used by Ghidra, and headless CLI help. The environment check runs the configured `analyzeHeadless.bat -help` usage probe (Ghidra may return a non-zero status for usage output); Java is diagnostic, while a failed headless probe blocks function analysis. Confirm the BinExport extension declares the same version as the active Ghidra application. The adapter looks for upstream `BinExport.java` or a `BinExportHeadless.java` wrapper and records export failures in `ghidra-run.json`. Review stage logs and the generated Ghidra log. The real synthetic integration verifies only generated PE fixtures; real iOS firmware execution remains unverified.
- **BinDiff result parsing fails:** confirm Python is available at `toolPaths.python`, the generated `.BinDiff` file is a readable SQLite database, and the installed BinDiff schema is supported. Raw `.BinDiff` and `.results` artifacts are retained for inspection.
- **Insufficient disk or memory:** adjust resource limits and workspace placement before explicitly running extraction/analysis. No automated cleanup removes old data.


## Missing or unverified tools

Run the default `environment` stage and inspect `environment.json` in the run directory. Each tool record includes its configured executable, resolved path, detected version, probe result, and a message. No dependency is installed automatically. Fix the indicated `toolPaths.*` setting or install the missing dependency, then resume/re-run the affected stage. A blocked stage is recorded as failed; the orchestrator continues so independent stages and the final report can still complete. Dependent stages may also be marked failed when their prerequisite result is unavailable. Missing Ghidra, BinExport, BinDiff, or Python does not block firmware inventory; those tools are required only for function-level comparison. When `adapters.wsl.enabled=true`, extraction also requires the configured distribution to be installed as WSL2 and `toolPaths.ipswWsl` to point to an executable inside that distribution (for example, `/usr/local/bin/ipsw`). Preflight checks `ipsw version` on both sides and requires matching version output. Keep the WSL adapter disabled when using the native Windows extraction path.

Preflight validates executable discovery and selected-stage CLI interfaces. BinExport's declared version must match Ghidra's application version. Other tools are checked against the interfaces the pipeline uses, not a general minimum-version matrix; final compatibility still needs a real Windows run with the installed versions.


## Environment preflight

The `environment` stage does not install tools. It reports each detected path/version and blocks only selected stages whose required tool or CLI interface is missing or unverified. For BinExport, check both the Ghidra user Settings Directory extension folder and the installation `Ghidra/Extensions` folder; the extension's declared version must match `application.version`. A preflight pass verifies discovery and command interfaces, not successful analysis or a real export.
