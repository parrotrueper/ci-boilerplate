#!/usr/bin/env pwsh
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$script:CliArgs = $args

function Write-ErrorAndExit {
    param([string]$Message, [int]$ExitCode = 1)
    Write-Host "ERROR: $Message" -ForegroundColor Red
    exit $ExitCode
}

function Get-IsCi {
    if ($null -ne $env:CI) {
        if ($env:CI -eq 'true') {
            return $true
        }
        return $false
    }
    return $false
}

function Get-RepoRoot {
    $scriptRoot = $PSScriptRoot
    if (-not $scriptRoot) {
        if (-not $MyInvocation.MyCommand.Path) {
            Write-ErrorAndExit 'Unable to determine the script path.'
        }
        $scriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
    }

    $resolvedRoot = Resolve-Path -Path (Join-Path $scriptRoot '..\..') -ErrorAction Stop
    return $resolvedRoot | Select-Object -First 1 -ExpandProperty Path
}

function Show-Usage {
    $repoRoot = Get-RepoRoot
    $exeListPath = Join-Path $repoRoot 'scripts/dotnet/exes_list.json'

    @'
    Build DotNet Application

    Use: build-exes.ps1 [-h] -t <target> -c <platform>

    optional arguments:

        -h display this help and exit
        -c <platform> specify the target platform.
           Options:
            win
            linux

    TARGET:
'@ | Write-Host

    $exeList = Get-Content -Raw -Path $exeListPath | ConvertFrom-Json
    foreach ($key in $exeList.exes.PSObject.Properties.Name) {
        Write-Host "            $key"
    }
    Write-Host
}

function Parse-Args {
    param([string[]]$InputArgs)

    if ($InputArgs.Count -eq 0) {
        Show-Usage
        Write-ErrorAndExit 'Please specify a target'
    }

    $global:Target = $null
    $global:Platform = 'win'
    for ($i = 0; $i -lt $InputArgs.Count; $i++) {
        switch ($InputArgs[$i]) {
            '-t' {
                if ($i + 1 -ge $InputArgs.Count) {
                    Write-ErrorAndExit 'Missing argument for -t'
                }
                $global:Target = $InputArgs[$i + 1]
                $i++
                continue
            }
            '-c' {
                if ($i + 1 -ge $InputArgs.Count) {
                    Write-ErrorAndExit 'Missing argument for -c'
                }
                $global:Platform = $InputArgs[$i + 1]
                $i++
                continue
            }
            '-h' {
                Show-Usage
                exit 0
            }
            default {
                Show-Usage
                Write-ErrorAndExit "Unknown option: $($InputArgs[$i])"
            }
        }
    }

    if (-not $global:Target) {
        Write-ErrorAndExit 'Please specify a target and platform'
    }
    if (-not $global:Platform) {
        Write-ErrorAndExit 'Please specify a target and platform'
    }

    if ($global:Platform -notin @('win', 'linux')) {
        Write-ErrorAndExit "Unknown platform: $global:Platform"
    }
}

function Get-RuntimeIdentifier {
    param([string]$Platform)

    switch ($Platform) {
        'linux' { return 'linux-x64' }
        'win' { return 'win-x64' }
        default { Write-ErrorAndExit "Unknown platform: $Platform" }
    }
}

function Get-BuildNumber {
    param([bool]$OnPipeline)

    if ($OnPipeline) {
        # bitbucket
        #return $env:BITBUCKET_BUILD_NUMBER
        # jenkins
        #return $env:BUILD_NUMBER
        # gitlab
        return $env:CI_PIPELINE_IID
    }
    else{
        Write-Host 'Local dev, use a timestamp as build number'
        return (Get-Date -Format 'yyMMddHHmm')
    }
}

function Get-TargetVariables {
    param(
        [string]$RepoRoot,
        [string]$Target
    )

    $exeListPath = Join-Path $RepoRoot 'scripts/dotnet/exes_list.json'
    $exeList = Get-Content -Raw -Path $exeListPath | ConvertFrom-Json

    if (-not $exeList.exes.PSObject.Properties.Name.Contains($Target)) {
        Write-ErrorAndExit "Unknown target: $Target"
    }

    $targetInfo = $exeList.exes.$Target
    $result = [ordered]@{
        VersionVariable = $targetInfo.version_variable
        VersionSuffix = $targetInfo.version_suffix
        BuildPath = $targetInfo.build_path
        Name = $targetInfo.name
    }

    if ($Platform -eq 'win') {
        $runtimeIdentifier = 'win-x64'
        $result.Binary = $targetInfo.win_binary
        $result.Output = $targetInfo.win_output
    }
    elseif ($Platform -eq 'linux') {
        $runtimeIdentifier = 'linux-x64'
        $result.Binary = $targetInfo.linux_binary
        $result.Output = $targetInfo.linux_output
    }
    else {
        Write-ErrorAndExit "Unknown platform: $Platform"
    }

    $result.RuntimeIdentifier = $runtimeIdentifier
    return [PSCustomObject]$result
}

function Get-VersionVariables {
    param(
        [string]$RepoRoot,
        [bool]$OnPipeline
    )

    $repoVarsPath = Join-Path $RepoRoot 'ci/version/version_vars.json'

    return Get-Content -Raw -Path $repoVarsPath | ConvertFrom-Json

}

function Get-NewVersionValue {
    param(
        [bool]$OnPipeline,
        [string]$BranchName,
        [string]$VersionValue,
        [string]$BuildNumber,
        [string]$Suffix
    )

    if ($OnPipeline) {
        if ($BranchName -eq 'main') {
            return "${VersionValue}.${BuildNumber}_${Suffix}"
        }
        return "DEV:${VersionValue}.${BuildNumber}_FEATURE"
    }

    return "LOCAL:${VersionValue}.${BuildNumber}"
}

function Build-DotNetTarget {
    param(
        [string]$RepoRoot,
        [string]$Target,
        [string]$NewVersionValue,
        [string]$BuildPath,
        [string]$Name,
        [string]$Binary,
        [string]$Output,
        [string]$RuntimeIdentifier
    )

    $dotnetDir = Join-Path $RepoRoot $BuildPath
    $projectPath = Join-Path $dotnetDir $Name
    Write-Host "Building DotNet target $Target in directory $dotnetDir"

    try {
        $cmd = "dotnet publish $projectPath -p:InformationalVersion=$NewVersionValue --runtime $RuntimeIdentifier"
        Write-Host "Executing: $cmd"
        & dotnet publish $projectPath "-p:InformationalVersion=$NewVersionValue" "--runtime" $RuntimeIdentifier
    }
    catch {
        Write-Error "Failed to build DotNet target $Target"
        throw
    }

    $binaryPath = Join-Path $RepoRoot $Binary
    $outputPath = Join-Path $RepoRoot $Output
    Move-Item -Path $binaryPath -Destination $outputPath -Force
    Write-Host "DotNet target $Target built successfully. Output: $outputPath"
    Write-Host "Cleaning up build artifacts"
    & dotnet clean $projectPath "--runtime" $RuntimeIdentifier
}

function Main {
    param([string[]]$ScriptArgs)

    $repoRoot = Get-RepoRoot
    $repoDataPath = Join-Path $repoRoot 'ci/version/version_vars.json'
    $repoData = Get-Content -Raw -Path $repoDataPath | ConvertFrom-Json
    $onPipeline = Get-IsCi
    $branchName = (& git rev-parse --abbrev-ref HEAD).Trim()

    Parse-Args -InputArgs $ScriptArgs
    $buildNumber = Get-BuildNumber -OnPipeline:$onPipeline

    $targetVars = Get-TargetVariables -RepoRoot $repoRoot -Target $Target
    $versionValue = $repoData.$($targetVars.VersionVariable)


    $newVersionValue = Get-NewVersionValue -OnPipeline:$onPipeline -BranchName $branchName -VersionValue $versionValue -BuildNumber $buildNumber -Suffix $targetVars.VersionSuffix
    Write-Host $newVersionValue

    # for debug just print this command, but don't execute it
    Write-Host "dotnet publish $($targetVars.Name) -p:InformationalVersion=$newVersionValue"
    # execute the command to build the target
    Build-DotNetTarget -RepoRoot $repoRoot -Target $Target -NewVersionValue $newVersionValue -BuildPath $targetVars.BuildPath -Name $targetVars.Name -Binary $targetVars.Binary -Output $targetVars.Output -RuntimeIdentifier $targetVars.RuntimeIdentifier
}

Main -ScriptArgs $script:CliArgs
