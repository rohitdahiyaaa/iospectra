# Copyright 2026 Rohit Dahiya
# SPDX-License-Identifier: Apache-2.0

Set-StrictMode -Version 2.0
Import-Module (Join-Path $PSScriptRoot 'IosResearchConfig.psm1') -Force
Import-Module (Join-Path $PSScriptRoot 'IosFirmwareExtraction.psm1') -Force
Import-Module (Join-Path $PSScriptRoot 'IosResearchState.psm1') -Force

function Invoke-IosBatchProcess {
    param([Parameter(Mandatory=$true)][string]$BatchPath,[Parameter(Mandatory=$true)][string[]]$Arguments,[int]$TimeoutSeconds=3600)
    $quote={param([string]$x) '"'+($x -replace '(\\*)"','$1$1\"' -replace '(\\+)$','$1$1')+'"'}
    $command='call '+(& $quote $BatchPath)+' '+(@($Arguments|ForEach-Object {& $quote ([string]$_)}) -join ' ')
    $psi=New-Object Diagnostics.ProcessStartInfo
    $psi.FileName=$env:ComSpec;$psi.Arguments='/d /s /c "'+$command+'"';$psi.UseShellExecute=$false;$psi.CreateNoWindow=$true;$psi.RedirectStandardOutput=$true;$psi.RedirectStandardError=$true
    $p=New-Object Diagnostics.Process;$p.StartInfo=$psi
    try{$null=$p.Start();$out=$p.StandardOutput.ReadToEndAsync();$err=$p.StandardError.ReadToEndAsync();$ok=$p.WaitForExit($TimeoutSeconds*1000);if(-not $ok){$p.Kill();$p.WaitForExit();return [pscustomobject]@{ExitCode=124;TimedOut=$true;StdOut=$out.Result;StdErr=$err.Result}};$p.WaitForExit();return [pscustomobject]@{ExitCode=$p.ExitCode;TimedOut=$false;StdOut=$out.Result;StdErr=$err.Result}}finally{$p.Dispose()}
}


function Get-IosGhidraExtensionRoots {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$GhidraRoot,[Parameter(Mandatory=$true)][string]$GhidraVersion)
    $roots=New-Object System.Collections.ArrayList
    $versionDirectories=New-Object System.Collections.ArrayList
    [void]$versionDirectories.Add(('.ghidra_{0}_PUBLIC' -f $GhidraVersion))
    [void]$versionDirectories.Add(('ghidra_{0}_PUBLIC' -f $GhidraVersion))
    $baseDirectories=New-Object System.Collections.ArrayList
    if($env:GHIDRA_USER_HOME){[void]$baseDirectories.Add([string]$env:GHIDRA_USER_HOME)}
    if($env:USERPROFILE){[void]$baseDirectories.Add((Join-Path $env:USERPROFILE '.ghidra'))}
    if($env:APPDATA){[void]$baseDirectories.Add((Join-Path $env:APPDATA 'ghidra'))}
    foreach($base in @($baseDirectories|Select-Object -Unique)){
        if([string]::IsNullOrWhiteSpace([string]$base)){continue}
        [void]$roots.Add((Join-Path $base 'Extensions'))
        foreach($versionDirectory in $versionDirectories){
            [void]$roots.Add((Join-Path $base (Join-Path $versionDirectory 'Extensions')))
            [void]$roots.Add((Join-Path $base (Join-Path '.ghidra' (Join-Path $versionDirectory 'Extensions'))))
        }
    }
    [void]$roots.Add((Join-Path $GhidraRoot 'Ghidra\Extensions'))
    $unique=New-Object System.Collections.ArrayList
    foreach($root in $roots){
        try{$full=[IO.Path]::GetFullPath([string]$root)}catch{continue}
        $alreadyPresent = @($unique | Where-Object { [string]::Equals([string]$_,$full,[StringComparison]::OrdinalIgnoreCase) })
        if($alreadyPresent.Count -eq 0){[void]$unique.Add($full)}
    }
    return ,@($unique.ToArray())
}

function Find-IosGhidraBinExportExtension {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$GhidraRoot,[Parameter(Mandatory=$true)][string]$GhidraVersion)
    $roots=Get-IosGhidraExtensionRoots -GhidraRoot $GhidraRoot -GhidraVersion $GhidraVersion
    $found=New-Object System.Collections.ArrayList
    $validScripts=New-Object System.Collections.ArrayList
    $installExtensionsRoot=[IO.Path]::GetFullPath((Join-Path $GhidraRoot 'Ghidra\Extensions')).TrimEnd('\')
    foreach($extensionsRoot in $roots){
        if(-not(Test-Path -LiteralPath $extensionsRoot -PathType Container)){continue}
        foreach($extension in (Get-ChildItem -LiteralPath $extensionsRoot -Directory -ErrorAction SilentlyContinue | Sort-Object -Property FullName)){
            $properties=$null
            foreach($propertiesName in @('extension.properties','extensions.properties')){
                $candidateProperties=Join-Path $extension.FullName $propertiesName
                if(Test-Path -LiteralPath $candidateProperties -PathType Leaf){$properties=$candidateProperties;break}
            }
            if(-not $properties){continue}
            $extensionText=Get-Content -LiteralPath $properties -Raw
            if($extensionText -notmatch '(?im)^\s*name\s*=\s*BinExport\s*$'){continue}
            $extensionVersion=$null
            if($extensionText -match '(?im)^\s*version\s*=\s*(.+)$'){$extensionVersion=$matches[1].Trim()}
            $headlessPath=Join-Path $extension.FullName 'ghidra_scripts\BinExportHeadless.java'
            $interactivePath=Join-Path $extension.FullName 'ghidra_scripts\BinExport.java'
            $headlessValid=(Test-Path -LiteralPath $headlessPath -PathType Leaf) -and (Get-Item -LiteralPath $headlessPath -ErrorAction SilentlyContinue).Length -gt 0
            $interactiveValid=(Test-Path -LiteralPath $interactivePath -PathType Leaf) -and (Get-Item -LiteralPath $interactivePath -ErrorAction SilentlyContinue).Length -gt 0
            $isCompatible=([bool]$extensionVersion -and $extensionVersion -eq $GhidraVersion)
            $isInstallationExtension=[string]::Equals([IO.Path]::GetFullPath($extension.FullName).TrimEnd('\'),$installExtensionsRoot,[StringComparison]::OrdinalIgnoreCase) -or [IO.Path]::GetFullPath($extension.FullName).StartsWith($installExtensionsRoot+'\',[StringComparison]::OrdinalIgnoreCase)
            [void]$found.Add([pscustomobject]@{
                ExtensionDirectory=$extension.FullName;ExtensionsRoot=$extensionsRoot;Version=$extensionVersion
                ScriptPath=if($headlessValid){$headlessPath}elseif($interactiveValid){$interactivePath}else{$null}
                HasHeadlessScript=[bool]$headlessValid;HasInteractiveScript=[bool]$interactiveValid;VersionMatches=$isCompatible
            })
            if($isCompatible -and $headlessValid){[void]$validScripts.Add([pscustomobject]@{ExtensionDirectory=$extension.FullName;Version=$extensionVersion;Path=$headlessPath;ScriptType='headless';InstallationPriority=if($isInstallationExtension){0}else{1}})}
            if($isCompatible -and $interactiveValid){[void]$validScripts.Add([pscustomobject]@{ExtensionDirectory=$extension.FullName;Version=$extensionVersion;Path=$interactivePath;ScriptType='interactive';InstallationPriority=if($isInstallationExtension){0}else{1}})}
        }
    }
    $headlessCandidates=@($validScripts|Where-Object {$_.ScriptType -eq 'headless'}|Sort-Object -Property @{Expression={$_.InstallationPriority}},@{Expression={$_.ExtensionDirectory.ToUpperInvariant()}})
    $interactiveCandidates=@($validScripts|Where-Object {$_.ScriptType -eq 'interactive'}|Sort-Object -Property @{Expression={$_.InstallationPriority}},@{Expression={$_.ExtensionDirectory.ToUpperInvariant()}})
    $selected=if($headlessCandidates.Count){$headlessCandidates[0]}elseif($interactiveCandidates.Count){$interactiveCandidates[0]}else{$null}
    if($selected){
        return [pscustomobject]@{Status='available';Available=$true;Path=$selected.Path;Version=$selected.Version;ExtensionDirectory=$selected.ExtensionDirectory;ScriptType=$selected.ScriptType;SearchRoots=$roots;Message="Detected BinExport $($selected.Version), matching Ghidra $GhidraVersion; selected the $($selected.ScriptType) script at '$($selected.Path)'."}
    }
    if($found.Count){
        $withScript=@($found|Where-Object {$_.HasHeadlessScript -or $_.HasInteractiveScript}|Sort-Object -Property ExtensionDirectory|Select-Object -First 1)
        if(-not $withScript.Count){
            return [pscustomobject]@{Status='unverified';Available=$false;Path=$null;Version=$found[0].Version;ExtensionDirectory=$found[0].ExtensionDirectory;SearchRoots=$roots;Message="BinExport extension was found at '$($found[0].ExtensionDirectory)', but no non-empty BinExportHeadless.java or BinExport.java script exists. Repair or reinstall the extension matching Ghidra $GhidraVersion."}
        }
        $candidate=$withScript[0]
        if(-not $candidate.Version){$reason='its extension.properties file does not declare a version'}else{$reason="its declared version '$($candidate.Version)' does not match Ghidra '$GhidraVersion'"}
        return [pscustomobject]@{Status='unverified';Available=$false;Path=$candidate.ScriptPath;Version=$candidate.Version;ExtensionDirectory=$candidate.ExtensionDirectory;SearchRoots=$roots;Message="BinExport was found at '$($candidate.ExtensionDirectory)', but $reason. Install/build the extension for Ghidra $GhidraVersion; no installation was attempted."}
    }
    return [pscustomobject]@{Status='missing';Available=$false;Path=$null;Version=$null;ExtensionDirectory=$null;SearchRoots=$roots;Message="BinExport extension was not found under: $($roots -join '; '). Install/build the extension for Ghidra $GhidraVersion; no installation was attempted."}
}

function Invoke-IosGhidraFunctionInventory {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)]$Config,[Parameter(Mandatory=$true)][string]$BinaryPath,[Parameter(Mandatory=$true)][string]$OutputDirectory,[string]$GhidraCommand='ghidraRun.bat',[string]$ScriptPath,[string]$BinExportPath,[switch]$ExportBinDiff,[switch]$AllowFirmwareAccess,[switch]$AuthorizedResearch,[int]$TimeoutSeconds=3600)
    $null=Assert-IosResearchAuthorization -Config $Config -AuthorizedResearch:$AuthorizedResearch -AllowFirmwareAccess:$AllowFirmwareAccess
    $binary=[IO.Path]::GetFullPath($BinaryPath);if(-not(Test-Path -LiteralPath $binary -PathType Leaf)){throw "Binary does not exist: $binary"}
    $output=[IO.Path]::GetFullPath($OutputDirectory)
    if(Test-Path -LiteralPath $output){throw 'Ghidra output directory already exists; refusing to overwrite.'}
    $ghidra=Get-Command $GhidraCommand -ErrorAction Stop | Select-Object -First 1
    $root=Split-Path -Parent $ghidra.Source;$headless=Join-Path $root 'support\analyzeHeadless.bat'
    if(-not(Test-Path -LiteralPath $headless -PathType Leaf)){throw 'Ghidra analyzeHeadless.bat was not found beside the configured launcher.'}
    $headlessHelp=Invoke-IosBatchProcess -BatchPath $headless -Arguments @('-help') -TimeoutSeconds 30
    if($headlessHelp.TimedOut -or (($headlessHelp.StdOut+"`n"+$headlessHelp.StdErr) -notmatch 'Headless Analyzer Usage: analyzeHeadless')){throw 'Ghidra headless command interface could not be verified from its actual help output.'}
    $projectRoot=Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    $scriptFile=if($ScriptPath){[IO.Path]::GetFullPath($ScriptPath)}else{Join-Path $projectRoot 'adapters\Ghidra\ExportFunctionInventory.java'}
    if(-not(Test-Path -LiteralPath $scriptFile -PathType Leaf)){throw "Ghidra function export script was not found: $scriptFile"}
    $binExportScript=$null;$extensionVersion=$null;$ghidraVersion=$null
    $ghidraProperties=Join-Path (Split-Path -Parent $ghidra.Source) 'Ghidra\application.properties'
    if(Test-Path -LiteralPath $ghidraProperties -PathType Leaf){$versionMatch=Select-String -LiteralPath $ghidraProperties -Pattern '^application\.version\s*=\s*(.+)$'|Select-Object -First 1;if($versionMatch){$ghidraVersion=$versionMatch.Matches[0].Groups[1].Value.Trim()}}
    if($ExportBinDiff){
        if(-not $BinExportPath){$BinExportPath=Join-Path $output 'binary.BinExport'}
        if([string]::IsNullOrWhiteSpace([string]$ghidraVersion)){throw "Cannot verify BinExport compatibility because Ghidra application.properties did not expose application.version under '$root'."}
        $binExportExtension=Find-IosGhidraBinExportExtension -GhidraRoot $root -GhidraVersion $ghidraVersion
        if(-not $binExportExtension.Available){throw $binExportExtension.Message}
        $binExportScript=$binExportExtension.Path
        $extensionVersion=$binExportExtension.Version
    }
    $parent=Split-Path -Parent $output;if(-not(Test-Path -LiteralPath $parent -PathType Container)){throw "Ghidra output parent does not exist: $parent"}
    $inputHash=(Get-FileHash -LiteralPath $binary -Algorithm SHA256).Hash.ToLowerInvariant()
    New-Item -ItemType Directory -Path $output -ErrorAction Stop | Out-Null
    $projectPath=Join-Path $output 'project';New-Item -ItemType Directory -Path $projectPath | Out-Null
    $functionPath=Join-Path $output 'function-inventory.json';$logPath=Join-Path $output 'ghidra.log';$statePath=Join-Path $output 'ghidra-run.json'
    $state=[pscustomobject]@{SchemaVersion=1;RunId=[guid]::NewGuid().ToString('N');InputPath=$binary;InputSHA256=$inputHash;ToolVersion=$null;StartedAt=[DateTime]::UtcNow.ToString('o');CompletedAt=$null;Status='running';ExitCode=$null;OutputPath=$functionPath;LogPath=$logPath}
    $state.ToolVersion=$ghidraVersion
    $state|ConvertTo-Json -Depth 10|Set-Content -LiteralPath $statePath -Encoding UTF8
    $cpuProperty=$Config.resourceLimits.PSObject.Properties['maxCpuThreads'];$cpu=if($cpuProperty){[int]$cpuProperty.Value}else{1}
    $scriptPaths=@((Split-Path -Parent $scriptFile));if($ExportBinDiff){$scriptPaths+=@(Split-Path -Parent $binExportScript)}
    $args=@($projectPath,('IosResearch_'+$state.RunId),'-import',$binary,'-scriptPath',($scriptPaths -join ';'),'-log',$logPath,'-max-cpu',[string]([Math]::Max(1,$cpu)),'-postScript',[IO.Path]::GetFileName($scriptFile),$functionPath)
    try{$result=Invoke-IosBatchProcess -BatchPath $headless -Arguments $args -TimeoutSeconds $TimeoutSeconds}catch{$result=[pscustomobject]@{ExitCode=1;TimedOut=$false;StdOut='';StdErr=$_.Exception.Message}}
    if($result.StdOut){Add-Content -LiteralPath $logPath -Value $result.StdOut -Encoding UTF8};if($result.StdErr){Add-Content -LiteralPath $logPath -Value $result.StdErr -Encoding UTF8}
    $state.CompletedAt=[DateTime]::UtcNow.ToString('o');$state.ExitCode=$result.ExitCode;$state.Status=if($result.ExitCode -eq 0 -and (Test-Path -LiteralPath $functionPath -PathType Leaf)){'completed'}elseif($result.TimedOut){'interrupted'}else{'failed'}
    $state|ConvertTo-Json -Depth 10|Set-Content -LiteralPath $statePath -Encoding UTF8
    if($state.Status -ne 'completed'){throw "Ghidra headless analysis $($state.Status), exit $($state.ExitCode). See $logPath"}
    if($ExportBinDiff){
        # Upstream BinExport.java uses Ghidra script properties in headless mode.
        # Dedicated BinExportHeadless.java forks accept the output path as an argument.
        $binExportParent=Split-Path -Parent ([IO.Path]::GetFullPath($BinExportPath))
        if(-not(Test-Path -LiteralPath $binExportParent -PathType Container)){New-Item -ItemType Directory -Path $binExportParent -Force -ErrorAction Stop|Out-Null}
        if([IO.Path]::GetFileName($binExportScript) -ieq 'BinExport.java'){
            $propertiesPath=Join-Path $output 'ghidra-script-properties'
            if(-not(Test-Path -LiteralPath $propertiesPath -PathType Container)){New-Item -ItemType Directory -Path $propertiesPath -Force -ErrorAction Stop|Out-Null}
            $propertiesFile=Join-Path $propertiesPath 'BinExport.properties'
            # Java .properties treats backslashes as escapes. Use forward slashes so Windows
            # paths (including paths with spaces) survive Properties.load() unchanged.
            $exportPath=[IO.Path]::GetFullPath($BinExportPath).Replace('\','/')
            $propertiesText='Choose export file Export = '+$exportPath+[Environment]::NewLine
            [IO.File]::WriteAllText($propertiesFile,$propertiesText,(New-Object System.Text.UTF8Encoding($false)))
            $exportArgs=@($projectPath,('IosResearch_'+$state.RunId),'-process',[IO.Path]::GetFileName($binary),'-scriptPath',(Split-Path -Parent $binExportScript),'-propertiesPath',$propertiesPath,'-preScript',[IO.Path]::GetFileName($binExportScript),'-noanalysis')
        } else {
            $exportArgs=@($projectPath,('IosResearch_'+$state.RunId),'-process',[IO.Path]::GetFileName($binary),'-scriptPath',(Split-Path -Parent $binExportScript),'-postScript',[IO.Path]::GetFileName($binExportScript),[IO.Path]::GetFullPath($BinExportPath),'-noanalysis')
        }
        try{$exportResult=Invoke-IosBatchProcess -BatchPath $headless -Arguments $exportArgs -TimeoutSeconds $TimeoutSeconds}catch{$exportResult=[pscustomobject]@{ExitCode=1;TimedOut=$false;StdOut='';StdErr=$_.Exception.Message}}
        if($exportResult.StdOut){Add-Content -LiteralPath $logPath -Value $exportResult.StdOut -Encoding UTF8};if($exportResult.StdErr){Add-Content -LiteralPath $logPath -Value $exportResult.StdErr -Encoding UTF8}
        if($exportResult.ExitCode -ne 0 -or -not(Test-Path -LiteralPath $BinExportPath -PathType Leaf) -or (Get-Item -LiteralPath $BinExportPath).Length -eq 0){
            $state.Status=if($exportResult.TimedOut){'interrupted'}else{'failed'};$state.ExitCode=$exportResult.ExitCode;$state.CompletedAt=[DateTime]::UtcNow.ToString('o');$state.Error='BinExport export did not produce a non-empty output file.'
            $state|ConvertTo-Json -Depth 10|Set-Content -LiteralPath $statePath -Encoding UTF8
            throw "Ghidra function inventory completed, but BinExport export failed (exit $($exportResult.ExitCode)). See $logPath"
        }
    }
    $inventory=Get-Content -LiteralPath $functionPath -Raw|ConvertFrom-Json
    [pscustomobject]@{Status='completed';BinaryPath=$binary;InputSHA256=$inputHash;ToolVersion=$state.ToolVersion;BinExportVersion=$extensionVersion;BinExportPath=if($ExportBinDiff){[IO.Path]::GetFullPath($BinExportPath)}else{$null};BinExportSHA256=if($ExportBinDiff){Get-IosStateFileHash -Path $BinExportPath}else{$null};FunctionCount=@($inventory.functions).Count;InventoryPath=$functionPath;RunState=$statePath;LogPath=$logPath;NetworkAccess=$false;Inventory=$inventory}
}

Export-ModuleMember -Function Invoke-IosGhidraFunctionInventory,Invoke-IosBatchProcess,Get-IosGhidraExtensionRoots,Find-IosGhidraBinExportExtension
