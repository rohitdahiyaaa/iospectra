# Copyright 2026 Rohit Dahiya
# SPDX-License-Identifier: Apache-2.0

[CmdletBinding()]
param(
    [string]$GhidraCommand,
    [string]$BinDiffCommand,
    [string]$PythonCommand,
    [string]$CompilerCommand = 'gcc',
    [string]$OutputDirectory
)

$ErrorActionPreference = 'Stop'
if ($PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSEdition -ne 'Desktop') {
    throw 'Run this integration harness under Windows PowerShell 5.1 (powershell.exe).'
}

$projectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$configPath = Join-Path $projectRoot 'config\pipeline.json'
$config = Get-Content -LiteralPath $configPath -Raw | ConvertFrom-Json
if (-not $GhidraCommand) { $GhidraCommand = [string]$config.toolPaths.ghidra }
if (-not $BinDiffCommand) { $BinDiffCommand = [string]$config.toolPaths.binDiff }
if (-not $PythonCommand) { $PythonCommand = [string]$config.toolPaths.python }

foreach ($tool in @(
    [pscustomobject]@{ Name='Ghidra'; Command=$GhidraCommand }
    [pscustomobject]@{ Name='BinDiff'; Command=$BinDiffCommand }
    [pscustomobject]@{ Name='Python'; Command=$PythonCommand }
    [pscustomobject]@{ Name='GCC'; Command=$CompilerCommand }
)) {
    if (-not (Get-Command $tool.Command -ErrorAction SilentlyContinue)) {
        throw "$($tool.Name) executable '$($tool.Command)' was not found. Configure it or pass the corresponding command parameter. No installation was attempted."
    }
}

if (-not $OutputDirectory) {
    $OutputDirectory = Join-Path $PSScriptRoot ('results\' + [DateTime]::UtcNow.ToString('yyyyMMddTHHmmssZ') + '-' + [guid]::NewGuid().ToString('N').Substring(0,8))
}
$resultsRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot 'results'))
$outputFull = [IO.Path]::GetFullPath($OutputDirectory)
if (-not $outputFull.StartsWith($resultsRoot + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
    throw "OutputDirectory must be a new child of '$resultsRoot'."
}
if (Test-Path -LiteralPath $outputFull) { throw "OutputDirectory already exists; refusing to overwrite: $outputFull" }
$null = New-Item -ItemType Directory -Path $outputFull -Force

$modulePath = Join-Path $projectRoot 'src\IosResearchPipeline\IosResearchPipeline.psd1'
Import-Module $modulePath -Force
$sourceDirectory = Join-Path $PSScriptRoot 'fixtures'
$baselineSource = Join-Path $sourceDirectory 'baseline-minimal.c'
$targetSource = Join-Path $sourceDirectory 'target-minimal.c'
$baselineExe = Join-Path $outputFull 'baseline-minimal.exe'
$targetExe = Join-Path $outputFull 'target-minimal.exe'

foreach ($build in @(
    [pscustomobject]@{ Name='baseline'; Source=$baselineSource; Output=$baselineExe }
    [pscustomobject]@{ Name='target'; Source=$targetSource; Output=$targetExe }
)) {
    & $CompilerCommand '-O0' '-fno-inline' '-nostdlib' '-Wl,-e,_entry' '-Wl,--subsystem,console' $build.Source '-o' $build.Output 2>&1 | Out-File -LiteralPath (Join-Path $outputFull ($build.Name + '-compiler.log')) -Encoding UTF8
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $build.Output -PathType Leaf)) {
        throw "GCC failed to compile the $($build.Name) fixture (exit $LASTEXITCODE). See the compiler log in '$outputFull'."
    }
}

$config.approvalPolicy.authorizedResearch = $true
$config.toolPaths.ghidra = $GhidraCommand
$config.toolPaths.binDiff = $BinDiffCommand
$config.toolPaths.python = $PythonCommand
$config.outputWorkspace = Join-Path $outputFull 'pipeline-output'
$config.stages = @('binary-diff', 'candidates', 'report')
$config.binExportPairs = @()
$analysis = @()
foreach ($binary in @(
    [pscustomobject]@{ Name='baseline'; Path=$baselineExe }
    [pscustomobject]@{ Name='target'; Path=$targetExe }
)) {
    $analysisDirectory = Join-Path $outputFull ('ghidra-' + $binary.Name)
    $exportPath = Join-Path $analysisDirectory ($binary.Name + '-minimal.BinExport')
    $result = Invoke-IosGhidraFunctionInventory -Config $config -BinaryPath $binary.Path -OutputDirectory $analysisDirectory -GhidraCommand $GhidraCommand -BinExportPath $exportPath -ExportBinDiff -AllowFirmwareAccess -AuthorizedResearch -TimeoutSeconds 600
    if ($result.Status -ne 'completed' -or -not $result.FunctionCount -or -not $result.BinExportSHA256) {
        throw "Ghidra/BinExport did not produce a validated result for $($binary.Name)."
    }
    $analysis += [pscustomobject]@{ Name=$binary.Name; InputPath=$binary.Path; InputSHA256=$result.InputSHA256; FunctionCount=$result.FunctionCount; BinExportPath=$result.BinExportPath; BinExportBytes=(Get-Item -LiteralPath $result.BinExportPath).Length; BinExportSHA256=$result.BinExportSHA256; GhidraVersion=$result.ToolVersion; BinExportVersion=$result.BinExportVersion }
}
$config.binExportPairs = @([pscustomobject]@{ BaselineBinExport=$analysis[0].BinExportPath; TargetBinExport=$analysis[1].BinExportPath })
$privateConfig = Join-Path $outputFull 'integration-config.json'
$config | ConvertTo-Json -Depth 15 | Set-Content -LiteralPath $privateConfig -Encoding UTF8

$pipeline = Invoke-IosResearchPipeline -ConfigPath $privateConfig -Product 'SyntheticTest' -Build 'FIXTURE-TARGET' -BaselineBuild 'FIXTURE-BASE' -BaselineVersion 'fixture-base' -TargetVersion 'fixture-target' -Stage @('binary-diff', 'candidates', 'report') -AllowFirmwareAccess -AuthorizedResearch
$runDirectory = Join-Path (Join-Path $config.outputWorkspace 'runs') $pipeline.RunId
$run = Get-Content -LiteralPath (Join-Path $runDirectory 'run.json') -Raw | ConvertFrom-Json
$diffStage = $run.Stages | Where-Object { $_.Name -eq 'binary-diff' } | Select-Object -First 1
if ($pipeline.Status -ne 'completed' -or $diffStage.Status -ne 'completed' -or $diffStage.ExitCode -ne 0) {
    throw "Pipeline failed; inspect '$runDirectory\pipeline.log' and run.json."
}
$stageResult = Get-Content -LiteralPath (Join-Path $runDirectory 'binary-diff-stage-result.json') -Raw | ConvertFrom-Json
$comparison = $stageResult.FunctionComparison
$database = Get-ChildItem -LiteralPath $runDirectory -Recurse -Filter '*.BinDiff' -File | Select-Object -First 1
if (-not $database -or $database.Length -le 0 -or [int]$comparison.MatchedFunctionCount -le 0) {
    throw "BinDiff database or meaningful parsed function records are missing under '$runDirectory'."
}

$summary = [pscustomobject]@{
    Status = 'completed'
    PowerShellVersion = $PSVersionTable.PSVersion.ToString()
    GhidraVersion = $analysis[0].GhidraVersion
    BinExportVersion = $analysis[0].BinExportVersion
    BinDiffVersion = (Get-IosEnvironmentInventory -Config $config).Tools.binDiff.Version
    PythonVersion = (Get-IosEnvironmentInventory -Config $config).Tools.python.Version
    Analysis = $analysis
    PipelineRunId = $pipeline.RunId
    PipelineRunDirectory = $runDirectory
    StageStatuses = @($run.Stages | Select-Object Name, Status, ExitCode)
    BinDiffDatabase = [pscustomobject]@{ Path=$database.FullName; Bytes=$database.Length; SHA256=(Get-FileHash -LiteralPath $database.FullName -Algorithm SHA256).Hash }
    FunctionCounts = [pscustomobject]@{ Matched=[int]$comparison.MatchedFunctionCount; Changed=@($comparison.ChangedFunctions).Count; Added=@($comparison.AddedFunctions).Count; Removed=@($comparison.RemovedFunctions).Count }
    ResearchReport = Join-Path $runDirectory 'research-report.md'
}
$summaryPath = Join-Path $outputFull 'integration-summary.json'
$summary | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $summaryPath -Encoding UTF8
$summary
