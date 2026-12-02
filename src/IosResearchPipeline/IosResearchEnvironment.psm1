# Copyright 2026 Rohit Dahiya
# SPDX-License-Identifier: Apache-2.0

Set-StrictMode -Version 2.0
Import-Module (Join-Path $PSScriptRoot 'IosFirmwareExtraction.psm1') -Force
Import-Module (Join-Path $PSScriptRoot 'IosGhidraAdapter.psm1') -Force

function Get-IosCommandPath {
    param([Parameter(Mandatory=$true)][string]$Name)
    if ([string]::IsNullOrWhiteSpace($Name)) { return $null }
    if ([IO.Path]::IsPathRooted($Name) -or $Name.Contains('\') -or $Name.Contains('/')) {
        try {
            $candidate = [IO.Path]::GetFullPath($Name)
            if (Test-Path -LiteralPath $candidate -PathType Leaf) { return $candidate }
        } catch { return $null }
    }
    $command = Get-Command -Name $Name -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $command) { return $null }
    if ($command.Source) { return [string]$command.Source }
    if ($command.Path) { return [string]$command.Path }
    return [string]$command.Definition
}

function Invoke-IosVersionProbe {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$Path,[Parameter(Mandatory=$true)][string[]]$Arguments,[int]$TimeoutSeconds=15)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        return [pscustomobject]@{ Executed=$false; ExitCode=$null; Output=@(); Error='Executable not found.' }
    }
    try {
        $result = Invoke-IosLocalProcess -Executable $Path -Arguments $Arguments -TimeoutSeconds $TimeoutSeconds
        $combined = (@($result.StdOut,$result.StdErr) | Where-Object { $_ }) -join "`n"
        $output = @($combined -split "`r?`n" | Select-Object -First 80 | ForEach-Object {
            ([string]$_).Replace([string]([char]0),'').Trim()
        } | Where-Object { $_ })
        return [pscustomobject]@{
            Executed = (!$result.TimedOut)
            ExitCode = $result.ExitCode
            Output = $output
            Error = if ($result.TimedOut) { 'Version probe timed out.' } else { $null }
        }
    } catch {
        return [pscustomobject]@{ Executed=$false; ExitCode=$null; Output=@(); Error=$_.Exception.Message }
    }
}

function Resolve-IosBinDiffProbe {
    param([Parameter(Mandatory=$true)]$VersionProbe,[Parameter(Mandatory=$true)]$HelpProbe)
    $versionLine = @($VersionProbe.Output | Where-Object { $_ -match '(?i)BinDiff\s+\d+(?:\.\d+)*\b' } | Select-Object -First 1)
    $versionText = if ($versionLine.Count) { [string]$versionLine[0] } else { $null }
    $versionOutput = (@($VersionProbe.Output) -join "`n")
    # BinDiff 8 prints its version before this specific missing-input usage error.
    # Accept that response only when the normal help probe also validates the CLI.
    $versionProbeOk = ($VersionProbe.Executed -and $versionText -and (
        $VersionProbe.ExitCode -eq 0 -or
        ($VersionProbe.ExitCode -eq 1 -and $versionOutput -match '(?i)Error:\s*Need primary input \(--primary\)')
    ))
    $helpText = (@($HelpProbe.Output) -join "`n")
    $interfaceOk = ($HelpProbe.Executed -and $helpText -match '--primary' -and $helpText -match '--secondary' -and $helpText -match '--output_dir')
    $errorText = if (-not $VersionProbe.Executed) { $VersionProbe.Error }
        elseif (-not $versionText) { 'BinDiff --logo did not return a recognizable version string.' }
        elseif (-not $versionProbeOk) { "BinDiff --logo probe failed with exit code $($VersionProbe.ExitCode)." }
        elseif (-not $interfaceOk) { 'BinDiff --help did not return output advertising --primary, --secondary, and --output_dir.' }
        else { $null }
    return [pscustomobject]@{
        Version=$versionText
        Supported=([bool]$versionProbeOk -and [bool]$interfaceOk)
        Probe=[pscustomobject]@{
            Executed=([bool]$VersionProbe.Executed -and [bool]$HelpProbe.Executed)
            ExitCode=$VersionProbe.ExitCode
            Output=@($VersionProbe.Output)+@($HelpProbe.Output)
            Error=$errorText
        }
    }
}

function Get-IosPowerShellToolResult {
    $version = $PSVersionTable.PSVersion
    $versionText = [string]$version
    $edition = if ($PSVersionTable.ContainsKey('PSEdition')) { [string]$PSVersionTable.PSEdition } else { 'Desktop' }
    $platform = [Environment]::OSVersion.Platform
    $isWindows = ($platform -eq [System.PlatformID]::Win32NT)
    $supported = ($isWindows -and $edition -eq 'Desktop' -and $version.Major -eq 5 -and $version.Minor -eq 1)
    $path = $null
    if ($env:WINDIR) { $candidate = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'; if (Test-Path -LiteralPath $candidate -PathType Leaf) { $path = $candidate } }
    if ($supported) {
        $message = "Windows PowerShell 5.1 detected ($versionText)."
        $status = 'available'
    } else {
        $message = "This pipeline targets Windows PowerShell 5.1. Detected '$versionText' edition '$edition' on '$platform'. Run Start-IOSResearch.ps1 from powershell.exe (Windows PowerShell 5.1), not pwsh.exe; no installation was attempted."
        $status = 'unsupported'
    }
    return [pscustomobject]@{
        Name='powershell'; Status=$status; Available=[bool]$supported; Path=$path; ConfiguredPath=$path; Version=$versionText
        Executed=$true; Optional=$false; Purpose='Required Windows PowerShell runtime for the pipeline'
        Message=$message; Details=if($supported){$null}else{$message}; Edition=$edition; Platform=[string]$platform
    }
}

function Get-IosWorkspacePermissionProbe {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$Path)
    $probe = Join-Path $Path ('.ios-research-write-probe-' + [guid]::NewGuid().ToString('N'))
    try {
        $stream = New-Object IO.FileStream($probe,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        $stream.Dispose()
        Remove-Item -LiteralPath $probe -Force -ErrorAction Stop
        return [pscustomobject]@{ Writable=$true; Path=$Path; Error=$null }
    } catch {
        if (Test-Path -LiteralPath $probe) { Remove-Item -LiteralPath $probe -Force -ErrorAction SilentlyContinue }
        return [pscustomobject]@{ Writable=$false; Path=$Path; Error=$_.Exception.Message }
    }
}


function Get-IosConfigPropertyValue {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$InputObject,[Parameter(Mandatory=$true)][string]$Name)
    if ($InputObject -is [System.Collections.IDictionary]) {
        if ($InputObject.Contains($Name)) { return $InputObject[$Name] }
        return $null
    }
    $property = $InputObject.PSObject.Properties[$Name]
    if ($property) { return $property.Value }
    return $null
}

function Test-IosWslAdapterEnabled {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Config)
    $adapters = Get-IosConfigPropertyValue -InputObject $Config -Name 'adapters'
    if (-not $adapters) { return $false }
    $wsl = Get-IosConfigPropertyValue -InputObject $adapters -Name 'wsl'
    if (-not $wsl) { return $false }
    return [bool](Get-IosConfigPropertyValue -InputObject $wsl -Name 'enabled')
}

function Get-IosConfiguredWslDistro {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Config)
    $adapters = Get-IosConfigPropertyValue -InputObject $Config -Name 'adapters'
    $wsl = if ($adapters) { Get-IosConfigPropertyValue -InputObject $adapters -Name 'wsl' } else { $null }
    $distro = if ($wsl) { Get-IosConfigPropertyValue -InputObject $wsl -Name 'distro' } else { $null }
    if ($distro) { return [string]$distro }
    return 'Ubuntu'
}

function Get-IosEnvironmentInventory {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)]$Config,
        [string]$WorkspacePath,
        [string[]]$Stages=@(),
        [switch]$AnalyzeFunctions,
        [switch]$AllowExtraction
    )
    $toolSettings = [ordered]@{
        ipsw=@{ Args=@('version'); Purpose='Firmware inspection, extraction, and dyld shared-cache metadata'; Optional=$true }
        sevenZip=@{ Args=@('i'); Purpose='Optional archive diagnostics'; Optional=$true }
        ghidra=@{ Args=@(); Purpose='Headless binary and function analysis'; Optional=$true }
        binExport=@{ Args=@(); Purpose='Ghidra BinExport extension for function-level comparison'; Optional=$true }
        binDiff=@{ Args=@('--logo'); Purpose='Function-level binary comparison'; Optional=$true }
        java=@{ Args=@('-version'); Purpose='Java runtime diagnostics; Ghidra headless launch is the functional check'; Optional=$true }
        python=@{ Args=@('--version'); Purpose='BinDiff SQLite database parsing'; Optional=$true }
        wsl=@{ Args=@('--version'); Purpose='Optional WSL2-based extraction'; Optional=$true }
        wslIpsw=@{ Args=@(); Purpose='Linux-side ipsw executable used when WSL extraction is enabled'; Optional=$true }
    }
    $toolResults = [ordered]@{}
    # Initialize this before tool probing: the ipsw interface checks below are stage-specific.
    # With StrictMode enabled, reading it later in the function before assignment is an error.
    $selectedStages = @($Stages | Where-Object { $_ } | Select-Object -Unique)
    $toolResults['powershell'] = Get-IosPowerShellToolResult

    foreach ($key in $toolSettings.Keys) {
        $toolPaths = Get-IosConfigPropertyValue -InputObject $Config -Name 'toolPaths'
        $configuredValue = if ($toolPaths) { Get-IosConfigPropertyValue -InputObject $toolPaths -Name $key } else { $null }
        if ($key -eq 'wsl' -and (Test-IosWslAdapterEnabled -Config $Config)) {
            $adapters = Get-IosConfigPropertyValue -InputObject $Config -Name 'adapters'
            $wslAdapter = Get-IosConfigPropertyValue -InputObject $adapters -Name 'wsl'
            $adapterCommand = Get-IosConfigPropertyValue -InputObject $wslAdapter -Name 'command'
            if ($adapterCommand) { $configuredValue = $adapterCommand }
        }
        $configured = if ($configuredValue) { [string]$configuredValue } else { $key }

        if ($key -eq 'wslIpsw') {
            $wslEnabled = Test-IosWslAdapterEnabled -Config $Config
            if (-not $wslEnabled) {
                $toolResults[$key] = [pscustomobject]@{
                    Name=$key; Status='not-applicable'; Available=$true; Path=$null; ConfiguredPath=$null; Version=$null; Executed=$false
                    Optional=$true; Purpose=$toolSettings[$key].Purpose
                    Message='Not required because adapters.wsl.enabled is false.'; Details=$null
                }
                continue
            }
            $linuxIpswValue = if ($toolPaths) { Get-IosConfigPropertyValue -InputObject $toolPaths -Name 'ipswWsl' } else { $null }
            $linuxIpsw = if ($linuxIpswValue) { [string]$linuxIpswValue } else { $null }
            if (-not $linuxIpsw -or $linuxIpsw -notmatch '^/[A-Za-z0-9_./-]+$' -or $linuxIpsw -match '(^|/)\.\.(/|$)') {
                $message = "WSL extraction is enabled, but toolPaths.ipswWsl is missing or is not a safe absolute Linux path. Set it to the Linux ipsw executable (for example, /usr/local/bin/ipsw); no installation was attempted."
                $toolResults[$key] = [pscustomobject]@{ Name=$key; Status='missing'; Available=$false; Path=$linuxIpsw; ConfiguredPath=$linuxIpsw; Version=$null; Executed=$false; Optional=$true; Purpose=$toolSettings[$key].Purpose; Message=$message; Details=$message }
                continue
            }
            if (-not $toolResults['wsl'].Available) {
                $message = "Cannot verify Linux ipsw because the configured WSL2 distribution is unavailable. $($toolResults['wsl'].Message)"
                $toolResults[$key] = [pscustomobject]@{ Name=$key; Status='unverified'; Available=$false; Path=$linuxIpsw; ConfiguredPath=$linuxIpsw; Version=$null; Executed=$false; Optional=$true; Purpose=$toolSettings[$key].Purpose; Message=$message; Details=$message }
                continue
            }
            $distroName = Get-IosConfiguredWslDistro -Config $Config
            $wslArgs = @('-d',$distroName,'--',$linuxIpsw,'version')
            $wslProbe = Invoke-IosVersionProbe -Path $toolResults['wsl'].Path -Arguments $wslArgs -TimeoutSeconds 30
            $linuxVersion = @($wslProbe.Output | Where-Object { $_ -match '(?i)^Version:\s*\S+' } | Select-Object -First 1)
            $windowsIpswVersion = if ($toolResults['ipsw'] -and $toolResults['ipsw'].Available) { [string]$toolResults['ipsw'].Version } else { $null }
            $versionsMatch = ($linuxVersion.Count -gt 0 -and $windowsIpswVersion -and $linuxVersion[0].Trim() -eq $windowsIpswVersion.Trim())
            $wslIpswAvailable = ($wslProbe.Executed -and $wslProbe.ExitCode -eq 0 -and $versionsMatch)
            if ($wslIpswAvailable) {
                $wslIpswMessage = "Detected Linux ipsw at '$linuxIpsw' in WSL distribution '$distroName' ($($linuxVersion[0])); its version matches the Windows ipsw binary."
            } elseif (-not $windowsIpswVersion) {
                $wslIpswMessage = "Linux ipsw was probed at '$linuxIpsw', but the Windows ipsw version is unavailable, so version parity cannot be verified. Ensure toolPaths.ipsw is configured and usable."
            } elseif ($linuxVersion.Count -gt 0) {
                $wslIpswMessage = "Linux ipsw version '$($linuxVersion[0])' does not match Windows ipsw version '$windowsIpswVersion'. Install/use matching builds or update toolPaths.ipswWsl."
            } else {
                $wslIpswMessage = "Linux ipsw could not be verified at '$linuxIpsw' in WSL distribution '$distroName'. Confirm the path is executable and that 'ipsw version' returns a 'Version:' line. Output: $(@($wslProbe.Output) -join ' | ')"
            }
            $toolResults[$key] = [pscustomobject]@{ Name=$key; Status=if($wslIpswAvailable){'available'}elseif($wslProbe.Executed){'unverified'}else{'missing'}; Available=[bool]$wslIpswAvailable; Path=$linuxIpsw; ConfiguredPath=$linuxIpsw; Version=if($linuxVersion.Count){$linuxVersion[0]}else{$null}; Executed=[bool]$wslProbe.Executed; Optional=$true; Purpose=$toolSettings[$key].Purpose; Message=$wslIpswMessage; Details=if($wslIpswAvailable){$null}else{$wslIpswMessage} }
            continue
        }

        if ($key -eq 'binExport') {
            $ghidraVersion = if ($toolResults['ghidra']) { [string]$toolResults['ghidra'].Version } else { $null }
            if (-not $ghidraVersion) {
                $extensionResult = [pscustomobject]@{
                    Status='unverified'; Available=$false; Path=$null; Version=$null; ExtensionDirectory=$null; SearchRoots=@()
                    Message='Cannot inspect BinExport because Ghidra was not detected with a readable application version. Verify Ghidra first.'
                }
            } else {
                $ghidraPath = Get-IosCommandPath -Name ([string]$toolResults['ghidra'].Path)
                if (-not $ghidraPath) { $ghidraPath = Get-IosCommandPath -Name $configured }
                if (-not $ghidraPath) {
                    $extensionResult = [pscustomobject]@{
                        Status='unverified'; Available=$false; Path=$null; Version=$null; ExtensionDirectory=$null; SearchRoots=@()
                        Message='Ghidra was detected but its installation directory could not be resolved, so BinExport extension locations cannot be inspected.'
                    }
                } else {
                    $extensionResult = Find-IosGhidraBinExportExtension -GhidraRoot (Split-Path -Parent $ghidraPath) -GhidraVersion $ghidraVersion
                }
            }
            $toolResults[$key] = [pscustomobject]@{
                Name=$key; Status=$extensionResult.Status; Available=[bool]$extensionResult.Available
                Path=$extensionResult.Path; ConfiguredPath=$extensionResult.Path; Version=$extensionResult.Version
                Executed=$false; Optional=$true; Purpose=$toolSettings[$key].Purpose; Message=$extensionResult.Message
                Details=if($extensionResult.Available){$null}else{$extensionResult.Message}
                ExtensionDirectory=$extensionResult.ExtensionDirectory; SearchRoots=@($extensionResult.SearchRoots)
            }
            continue
        }

        $path = Get-IosCommandPath -Name $configured
        if (-not $path) {
            $message = "'$configured' was not found. Install/configure it only if you need a stage that uses $key; set toolPaths.$key in config/pipeline.json."
            $toolResults[$key] = [pscustomobject]@{
                Name=$key; Status='missing'; Available=$false; Path=$null; ConfiguredPath=$configured; Version=$null; Executed=$false
                Optional=[bool]$toolSettings[$key].Optional; Purpose=$toolSettings[$key].Purpose
                Message=$message; Details='Command or executable path was not found.'
            }
            continue
        }

        $probe = $null; $version = $null; $details = $null
        if ($key -eq 'ghidra') {
            $ghidraRoot = Split-Path -Parent $path
            $properties = Join-Path $ghidraRoot 'Ghidra\application.properties'
            if (Test-Path -LiteralPath $properties -PathType Leaf) {
                $match = Select-String -LiteralPath $properties -Pattern '^application\.version\s*=\s*(.+)$' | Select-Object -First 1
                if ($match) { $version = $match.Matches[0].Groups[1].Value.Trim() }
            }
            $headless = Join-Path $ghidraRoot 'support\analyzeHeadless.bat'
            if (Test-Path -LiteralPath $headless -PathType Leaf) {
                $headResult = Invoke-IosBatchProcess -BatchPath $headless -Arguments @('-help') -TimeoutSeconds 30
                $helpText = [string]$headResult.StdOut + "`n" + [string]$headResult.StdErr
                $helpOk = (!$headResult.TimedOut -and $helpText -match 'Headless Analyzer Usage: analyzeHeadless')
                $probe = [pscustomobject]@{ Executed=$helpOk; ExitCode=$headResult.ExitCode; Output=@($helpText -split "`r?`n" | Select-Object -First 30); Error=if($helpOk){$null}else{'Headless analyzer help probe did not exit successfully with the expected usage text.'} }
            } else {
                $probe = [pscustomobject]@{ Executed=$false; ExitCode=$null; Output=@(); Error='support\analyzeHeadless.bat was not found beside the configured Ghidra launcher.' }
            }
            $details = $probe.Error
        } elseif ($key -eq 'binDiff') {
            $versionProbe = Invoke-IosVersionProbe -Path $path -Arguments @('--logo')
            $helpProbe = Invoke-IosVersionProbe -Path $path -Arguments @('--help') -TimeoutSeconds 30
            $binDiffResolution = Resolve-IosBinDiffProbe -VersionProbe $versionProbe -HelpProbe $helpProbe
            $version = $binDiffResolution.Version
            $probe = $binDiffResolution.Probe
            $binDiffProbeSupported = $binDiffResolution.Supported
            $details = $probe.Error
            if (-not $version -and -not $details) { $details = 'BinDiff did not return a recognizable version line for --logo.' }
        } elseif ($key -eq 'wsl') {
            $listProbe = Invoke-IosVersionProbe -Path $path -Arguments @('--list','--verbose') -TimeoutSeconds 20
            $versionProbe = Invoke-IosVersionProbe -Path $path -Arguments @('--version') -TimeoutSeconds 20
            $distroText = (@($listProbe.Output) -join "`n") -replace '\x00',''
            $distroName = Get-IosConfiguredWslDistro -Config $Config
            $distroPattern = '(?im)^\s*\*?\s*' + [regex]::Escape($distroName) + '(?:\s+.*?)?\s+(?:Running|Stopped)\s+2\s*$'
            $distroFound = ($listProbe.Executed -and $listProbe.ExitCode -eq 0 -and $distroText -match $distroPattern)
            $wslVersionLine = @($versionProbe.Output | Where-Object { $_ -match '(?i)^WSL version:\s*\S+' } | Select-Object -First 1)
            if ($distroFound) {
                $stateText = if ($distroText -match '(?im)^\s*\*?\s*' + [regex]::Escape($distroName) + '(?:\s+.*?)?\s+Running\s+2\s*$') { 'running' } else { 'stopped' }
                $version = if ($wslVersionLine.Count) { $wslVersionLine[0] + '; ' + $distroName + ' WSL2 (' + $stateText + ')' } else { $distroName + ' WSL2 (' + $stateText + '); WSL CLI version not exposed by this installation' }
                $details = $null
            } elseif ($listProbe.Output.Count) {
                $version = $distroText
                $details = "Configured distribution '$distroName' was not found as WSL2. Install it as WSL2 or change adapters.wsl.distro."
            } else {
                $details = "Could not list WSL distributions. $($listProbe.Error)"
            }
            $probe = [pscustomobject]@{ Executed=[bool]$listProbe.Executed; ExitCode=$listProbe.ExitCode; Output=@($listProbe.Output); Error=$details }
        } elseif ($key -eq 'python') {
            $versionProbe = Invoke-IosVersionProbe -Path $path -Arguments @('--version')
            $versionLine = @($versionProbe.Output | Where-Object { $_ -match '(?i)^Python\s+\d' } | Select-Object -First 1)
            if ($versionLine.Count) { $version = $versionLine[0] }
            $sqliteProbe = Invoke-IosVersionProbe -Path $path -Arguments @('-c','import sqlite3; print(sqlite3.sqlite_version)') -TimeoutSeconds 15
            $sqliteOk = ($sqliteProbe.Executed -and $sqliteProbe.ExitCode -eq 0 -and $sqliteProbe.Output.Count -gt 0)
            $probe = [pscustomobject]@{
                Executed=([bool]$versionProbe.Executed -and [bool]$sqliteProbe.Executed)
                ExitCode=if($versionProbe.ExitCode -eq 0 -and $sqliteOk){0}else{1}
                Output=@($versionProbe.Output)+@($sqliteProbe.Output)
                Error=if(-not $versionProbe.Executed){$versionProbe.Error}elseif(-not $versionLine.Count){'Python did not return a recognizable version string.'}elseif(-not $sqliteOk){'Python could not import its standard-library sqlite3 module, which is required by the BinDiff parser.'}else{$null}
            }
            $details = $probe.Error
        } else {
            $probe = Invoke-IosVersionProbe -Path $path -Arguments @($toolSettings[$key].Args)
            $version = if ($probe.Output.Count) { $probe.Output[0] } else { $null }
            if ($key -eq 'sevenZip') {
                $versionLine = @($probe.Output | Where-Object { $_ -match '^7-Zip\s' } | Select-Object -First 1)
                if ($versionLine.Count) { $version = $versionLine[0] }
            }
            if ($key -eq 'ipsw') {
                $versionLine = @($probe.Output | Where-Object { $_ -match '(?i)(^Version:\s*|^ipsw\s+v?\d)' } | Select-Object -First 1)
                if ($versionLine.Count) { $version = $versionLine[0] }
            }
            if ($key -eq 'java') {
                $versionLine = @($probe.Output | Where-Object { $_ -match '(?i)(version\s+"|openjdk\s+version\s+")' } | Select-Object -First 1)
                if ($versionLine.Count) { $version = $versionLine[0] }
            }
            $details = $probe.Error
        }

        if ($key -eq 'ghidra') { $supported = ([bool]$probe.Executed -and [bool]$version) }
        elseif ($key -eq 'binDiff') { $supported = [bool]$binDiffProbeSupported }
        elseif ($key -eq 'java') { $supported = ([bool]$probe.Executed -and $probe.ExitCode -eq 0 -and [bool]$version) }
        elseif ($key -eq 'python') { $supported = ([bool]$probe.Executed -and $probe.ExitCode -eq 0 -and [bool]$version -and $version -match '(?i)^Python\s+3\.') }
        elseif ($key -eq 'wsl') { $supported = ([bool]$probe.Executed -and $probe.ExitCode -eq 0 -and [bool]$distroFound) }
        else { $supported = ([bool]$probe.Executed -and $probe.ExitCode -eq 0 -and [bool]$version) }

        if ($key -eq 'python' -and $probe.Executed -and $probe.ExitCode -eq 0 -and $version -and $version -notmatch '(?i)^Python\s+3\.') {
            $details = "Python 3 is required by adapters/BinDiff/ParseBinDiff.py. Detected '$version'; configure toolPaths.python to a Python 3 executable."
        }
        if (-not $details -and -not $supported) {
            if ($probe.ExitCode -ne $null -and $probe.ExitCode -ne 0) { $details = "Version/functional probe exited with code $($probe.ExitCode). Output: $(@($probe.Output) -join ' | ')" }
            elseif (-not $version) { $details = 'The executable did not return a recognizable version string.' }
            else { $details = 'The executable probe did not complete successfully.' }
        }
        $message = if ($supported) { "Detected $key at '$path' ($version)." } else { "Found '$path' but could not verify it. $details Check toolPaths.$key and confirm the executable works from this account." }
        $toolResults[$key] = [pscustomobject]@{
            Name=$key; Status=if($supported){'available'}else{'unverified'}; Available=[bool]$supported; Path=$path; ConfiguredPath=$configured; Version=$version; Executed=[bool]$probe.Executed
            Optional=[bool]$toolSettings[$key].Optional; Purpose=$toolSettings[$key].Purpose
            Message=$message; Details=$details
        }
    }

    # Probe the ipsw command interfaces required by the selected stages, not merely its version.
    if ($toolResults['ipsw'].Available) {
        $ipswChecks = New-Object System.Collections.ArrayList
        if ($selectedStages -contains 'extract') {
            $extractHelp = Invoke-IosVersionProbe -Path $toolResults['ipsw'].Path -Arguments @('extract','--help') -TimeoutSeconds 30
            $extractText = (@($extractHelp.Output) -join "`n")
            $extractOk = ($extractHelp.Executed -and $extractHelp.ExitCode -eq 0 -and $extractText -match 'Usage:\s*ipsw extract' -and $extractText -match '--dyld' -and $extractText -match '--output')
            if (-not $extractOk) { [void]$ipswChecks.Add("The installed ipsw extract command did not pass the required usage/options probe (dyld and output). $(@($extractHelp.Output) -join ' | ')") }
        }
        if ($selectedStages -contains 'shared-cache') {
            $infoHelp = Invoke-IosVersionProbe -Path $toolResults['ipsw'].Path -Arguments @('dyld','info','--help') -TimeoutSeconds 30
            $infoText = (@($infoHelp.Output) -join "`n")
            $infoOk = ($infoHelp.Executed -and $infoHelp.ExitCode -eq 0 -and $infoText -match 'Usage:\s*ipsw dyld info' -and $infoText -match '--dylibs' -and $infoText -match '--json')
            if (-not $infoOk) { [void]$ipswChecks.Add("The installed ipsw dyld info command did not advertise the required --dylibs and --json options. $(@($infoHelp.Output) -join ' | ')") }
            if ($AllowExtraction) {
                $dyldExtractHelp = Invoke-IosVersionProbe -Path $toolResults['ipsw'].Path -Arguments @('dyld','extract','--help') -TimeoutSeconds 30
                $dyldExtractText = (@($dyldExtractHelp.Output) -join "`n")
                $dyldExtractOk = ($dyldExtractHelp.Executed -and $dyldExtractHelp.ExitCode -eq 0 -and $dyldExtractText -match 'Usage:\s*ipsw dyld extract' -and $dyldExtractText -match '--output')
                if (-not $dyldExtractOk) { [void]$ipswChecks.Add("The installed ipsw dyld extract command did not advertise the required --output option. $(@($dyldExtractHelp.Output) -join ' | ')") }
            }
        }
        if ($ipswChecks.Count) {
            $ipswMessage = 'ipsw is installed, but its CLI does not satisfy the selected stage interface checks: ' + ($ipswChecks -join ' ')
            $toolResults['ipsw'].Status = 'unverified'
            $toolResults['ipsw'].Available = $false
            $toolResults['ipsw'].Details = $ipswMessage
            $toolResults['ipsw'].Message = $ipswMessage + ' Update ipsw or configure toolPaths.ipsw; no installation was attempted.'
        }
    }

    $os = $null
    try { $os = Get-WmiObject -Class Win32_OperatingSystem -ErrorAction Stop } catch { }
    if (-not $os) { try { $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop } catch { } }
    $workspace = if ($WorkspacePath) { [IO.Path]::GetFullPath($WorkspacePath) } else { (Get-Location).Path }
    $root = [IO.Path]::GetPathRoot($workspace)
    $disk = $null
    $driveId = $root.TrimEnd([char[]]@([char]92))
    try { $disk = Get-WmiObject -Class Win32_LogicalDisk -Filter ("DeviceID='{0}'" -f $driveId) -ErrorAction Stop } catch { }
    if (-not $disk) { try { $disk = Get-CimInstance -ClassName Win32_LogicalDisk -Filter ("DeviceID='{0}'" -f $driveId) -ErrorAction Stop } catch { } }
    $permission = Get-IosWorkspacePermissionProbe -Path $workspace

    $stageReadiness = New-Object System.Collections.ArrayList
    $requiredToolNames = New-Object System.Collections.ArrayList
    foreach ($stage in $selectedStages) {
        $requirements = @(Get-IosStageToolRequirements -Config $Config -Stage $stage -AnalyzeFunctions:$AnalyzeFunctions -AllowExtraction:$AllowExtraction)
        $blocked = New-Object System.Collections.ArrayList
        foreach ($toolName in $requirements) {
            if (-not $requiredToolNames.Contains($toolName)) { [void]$requiredToolNames.Add($toolName) }
            $tool = $toolResults[$toolName]
            if (-not $tool -or -not $tool.Available) {
                $message = if ($tool -and $tool.Message) { [string]$tool.Message } else { "Required tool '$toolName' was not detected." }
                [void]$blocked.Add([pscustomobject]@{ Name=$toolName; Status=if($tool){$tool.Status}else{'missing'}; Message=$message })
            }
        }
        [void]$stageReadiness.Add([pscustomobject]@{
            Stage=$stage; Ready=($blocked.Count -eq 0); RequiredTools=$requirements; MissingOrUnverifiedTools=@($blocked)
            Message=if($blocked.Count){"Blocked: $($blocked.Count) required tool(s) missing or unverified."}else{'Ready: required tools are available.'}
        })
    }

    $missingTools = @($toolResults.Values | Where-Object { -not $_.Available -and $_.Status -eq 'missing' } | ForEach-Object { $_.Name })
    $unverifiedTools = @($toolResults.Values | Where-Object { -not $_.Available -and $_.Status -eq 'unverified' } | ForEach-Object { $_.Name })
    $requiredToolArray = @($requiredToolNames.ToArray())
    $missingRequiredTools = @($toolResults.Values | Where-Object { $_.Name -in $requiredToolArray -and -not $_.Available } | ForEach-Object { $_.Name } | Select-Object -Unique)
    $missingOptionalTools = @($toolResults.Values | Where-Object { $_.Optional -and $_.Name -notin $requiredToolArray -and -not $_.Available -and $_.Status -ne 'not-applicable' } | ForEach-Object { $_.Name })
    $blockedStages = @($stageReadiness | Where-Object { -not $_.Ready } | ForEach-Object { $_.Stage })
    $readinessMessage = if ($blockedStages.Count) { "Preflight identified blocked stage(s): $($blockedStages -join ', '). See StageReadiness and the individual tool messages; no tools were installed." } else { 'All selected stages have their required tools available. Optional tools may still be absent.' }

    return [pscustomobject]@{
        CollectedAt=[DateTime]::UtcNow.ToString('o')
        Windows=[pscustomobject]@{ Caption=if($os){$os.Caption}else{$null}; Version=if($os){$os.Version}else{[Environment]::OSVersion.VersionString}; Build=if($os){$os.BuildNumber}else{$null} }
        PowerShell=$toolResults.powershell
        PowerShellVersion=$toolResults.powershell.Version
        PowerShellSupported=$toolResults.powershell.Available
        Python=$toolResults.python
        WSL=[pscustomobject]@{ Available=[bool]$toolResults.wsl.Available; Details=$toolResults.wsl.Version; Tool=$toolResults.wsl }
        Ipsw=$toolResults.ipsw; Ghidra=$toolResults.ghidra; BinExport=$toolResults.binExport; BinDiff=$toolResults.binDiff; Java=$toolResults.java; SevenZip=$toolResults.sevenZip
        Tools=$toolResults
        SelectedStages=$selectedStages
        RequiredTools=@($requiredToolNames.ToArray())
        MissingTools=$missingTools
        UnverifiedTools=$unverifiedTools
        UnsupportedTools=@($toolResults.Values | Where-Object { $_.Status -eq 'unsupported' } | ForEach-Object { $_.Name })
        MissingRequiredTools=$missingRequiredTools
        MissingOptionalTools=$missingOptionalTools
        StageReadiness=@($stageReadiness)
        RunReadiness=[pscustomobject]@{ Ready=($blockedStages.Count -eq 0); BlockedStages=$blockedStages; Message=$readinessMessage }
        AvailableDiskBytes=if($disk){[long]$disk.FreeSpace}else{$null}
        TotalMemoryBytes=if($os){[long]$os.TotalVisibleMemorySize*1KB}else{$null}
        FreeMemoryBytes=if($os){[long]$os.FreePhysicalMemory*1KB}else{$null}
        WorkspacePermission=$permission
    }
}

function Get-IosStageToolRequirements {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Config,[Parameter(Mandatory=$true)][string]$Stage,[switch]$AnalyzeFunctions,[switch]$AllowExtraction)
    $required = New-Object System.Collections.ArrayList
    if ($Stage -notin @('environment','report')) { [void]$required.Add('powershell') }
    switch ($Stage) {
        'inventory' {
            # IPSW/OTA ZIP metadata is parsed locally first. If metadata is absent or unreadable,
            # Get-IosFirmwareMetadata attempts ipsw and reports a precise fallback error if absent.
        }
        'extract' {
            [void]$required.Add('ipsw')
            if (Test-IosWslAdapterEnabled -Config $Config) { [void]$required.Add('wsl'); [void]$required.Add('wslIpsw') }
        }
        'shared-cache' { [void]$required.Add('ipsw') }
        'binary-diff' {
            if ($AnalyzeFunctions) {
                foreach ($tool in @('ghidra','binExport','binDiff','python')) { [void]$required.Add($tool) }
            } else {
                $pairs = Get-IosConfigPropertyValue -InputObject $Config -Name 'binExportPairs'
                if ($null -ne $pairs -and @($pairs).Count -gt 0) { foreach ($tool in @('binDiff','python')) { [void]$required.Add($tool) } }
            }
        }
    }
    return @($required.ToArray() | Select-Object -Unique)
}

function Assert-IosStageToolsAvailable {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Config,[Parameter(Mandatory=$true)]$Environment,[Parameter(Mandatory=$true)][string]$Stage,[switch]$AnalyzeFunctions,[switch]$AllowExtraction)
    $required = @(Get-IosStageToolRequirements -Config $Config -Stage $Stage -AnalyzeFunctions:$AnalyzeFunctions -AllowExtraction:$AllowExtraction)
    $missing = New-Object System.Collections.ArrayList
    foreach ($toolName in $required) {
        $tool = $Environment.Tools[$toolName]
        if (-not $tool -or -not $tool.Available) {
            $message = if ($tool -and $tool.Message) { [string]$tool.Message } else { "'$toolName' is required but was not detected. Configure the corresponding tool path in config/pipeline.json." }
            [void]$missing.Add($message)
        }
    }
    if ($missing.Count) { throw ("Stage '$Stage' is blocked because required dependencies are unavailable or unverified:`n - " + ($missing -join "`n - ")) }
    return $true
}

Export-ModuleMember -Function Get-IosEnvironmentInventory,Get-IosWorkspacePermissionProbe,Invoke-IosVersionProbe,Resolve-IosBinDiffProbe,Get-IosStageToolRequirements,Assert-IosStageToolsAvailable,Test-IosWslAdapterEnabled
