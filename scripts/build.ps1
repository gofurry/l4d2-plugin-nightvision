[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$SourceMod11,

    [Parameter(Mandatory = $true)]
    [string]$SourceMod12
)

$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$sourceFile = Join-Path $projectRoot 'scripting/l4d2_nightvision.sp'

function Build-Plugin($compilerPath, $versionPattern, $target) {
    $compiler = Get-Item -LiteralPath $compilerPath
    $includeDir = Join-Path $compiler.DirectoryName 'include'
    if (-not (Test-Path -LiteralPath (Join-Path $includeDir 'sourcemod.inc') -PathType Leaf)) {
        throw "SourceMod include directory is missing next to $compilerPath."
    }

    $banner = & $compiler.FullName | Out-String
    $version = [regex]::Match($banner, 'SourcePawn Compiler ([0-9]+\.[0-9]+\.[0-9]+\.[0-9]+)').Groups[1].Value
    if ($version -notmatch $versionPattern) {
        throw "Expected $target compiler (pattern $versionPattern), found '$version' at $compilerPath."
    }

    $outputDir = Join-Path $projectRoot "dist/$target"
    $outputFile = Join-Path $outputDir 'l4d2_nightvision.smx'
    New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
    Write-Host "Building $target with SourcePawn $version"

    & $compiler.FullName -E "-i$includeDir" "-o$outputFile" $sourceFile
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $outputFile -PathType Leaf)) {
        throw "Compilation failed for $target (spcomp exit code $LASTEXITCODE)."
    }

    Write-Host "Built $outputFile"
}

Build-Plugin $SourceMod11 '^1\.11\.0\.6970$' 'sourcemod-1.11'
Build-Plugin $SourceMod12 '^1\.12\.0\.[0-9]+$' 'sourcemod-1.12'
