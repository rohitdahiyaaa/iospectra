# Copyright 2026 Rohit Dahiya
# SPDX-License-Identifier: Apache-2.0

@{
    RootModule = 'IosResearchPipeline.psm1'
    ModuleVersion = '2.0.0'
    GUID = '74007df3-807c-438d-b9f9-b1edb1ff30a5'
    Author = 'Rohit Dahiya'
    Description = 'iOSpectra — Open-Source iOS Firmware Research & Binary Analysis Framework.'
    PowerShellVersion = '5.1'
    FunctionsToExport = @('Test-IosResearchConfig','Get-IosResearchPlan','Invoke-IosResearchPipeline','Assert-IosDownloadApproval','Invoke-IosApprovedDownload','Invoke-IosApprovedExtraction','Get-IosEnvironmentPreflight','Get-IosEnvironmentInventory','Resolve-IosBinDiffProbe','Get-IosStageToolRequirements','Assert-IosStageToolsAvailable','Get-IosFirmwareInventory','Get-IosFirmwareMetadata','Save-IosFirmwareManifest','Get-IosIpswCapabilities','New-IosIpswExtractArguments','Invoke-IosFirmwareExtraction','Find-IosDyldSharedCaches','Get-IosSharedCacheInventory','Get-IosDylibRecords','Select-IosDylibImages','Get-IosIpswDyldCapabilities','New-IosIpswDylibExtractArguments','Invoke-IosDylibExtraction','Get-IosMachOInventory','Compare-IosBinaryInventories','Compare-IosFunctionInventories','Read-IosBinDiffDatabase','Invoke-IosBinDiff','Assert-IosBinDiffCompleted','Invoke-IosGhidraFunctionInventory','Get-IosGhidraExtensionRoots','Find-IosGhidraBinExportExtension','Get-IosSecurityCandidates','New-IosResearchReports','Get-IosRunSummary','Save-IosRunState')
    CmdletsToExport = @()
    VariablesToExport = @()
    AliasesToExport = @()
}

