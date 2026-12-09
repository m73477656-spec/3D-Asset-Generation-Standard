#requires -Version 5.1
$ErrorActionPreference = "Stop"

$ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$ConfigFile = Join-Path $ProjectRoot "launcher_config.ini"
$LogDirectory = Join-Path $ProjectRoot "logs"
$LauncherLog = Join-Path $LogDirectory "launcher.log"
$BlenderLog = Join-Path $LogDirectory "blender.log"
$StatusFile = Join-Path $LogDirectory "generation_status.json"

function Write-Log {
    param([string]$Message)

    if (-not (Test-Path -LiteralPath $LogDirectory)) {
        New-Item -ItemType Directory -Force -Path $LogDirectory | Out-Null
    }

    $line = "[{0}] {1}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $Message
    Write-Host $line
    Add-Content -LiteralPath $LauncherLog -Value $line -Encoding UTF8
}

function Read-IniFile {
    param([string]$Path)

    if (-not (Test-Path -LiteralPath $Path)) {
        throw "Configuration file not found: $Path"
    }

    $data = @{}
    $section = ""

    foreach ($rawLine in Get-Content -LiteralPath $Path) {
        $line = $rawLine.Trim()
        if ($line.Length -eq 0 -or $line.StartsWith(";") -or $line.StartsWith("#")) {
            continue
        }

        if ($line -match '^\[(.+)\]$') {
            $section = $Matches[1].Trim().ToUpperInvariant()
            if (-not $data.ContainsKey($section)) {
                $data[$section] = @{}
            }
            continue
        }

        if ($line -match '^([^=]+)=(.*)$' -and $section.Length -gt 0) {
            $key = $Matches[1].Trim().ToUpperInvariant()
            $value = $Matches[2].Trim()
            $data[$section][$key] = $value
        }
    }

    return $data
}

function Get-Setting {
    param($Config, [string]$Section, [string]$Key, [string]$Default = "")
    $s = $Section.ToUpperInvariant()
    $k = $Key.ToUpperInvariant()

    if ($Config.ContainsKey($s) -and $Config[$s].ContainsKey($k)) {
        return [string]$Config[$s][$k]
    }
    return $Default
}

function Resolve-ProjectPath {
    param([string]$PathValue)

    if ([string]::IsNullOrWhiteSpace($PathValue)) {
        return ""
    }
    if ([System.IO.Path]::IsPathRooted($PathValue)) {
        return [System.IO.Path]::GetFullPath($PathValue)
    }
    return [System.IO.Path]::GetFullPath((Join-Path $ProjectRoot $PathValue))
}

function Find-Blender {
    param([string]$ConfiguredPath)

    if (-not [string]::IsNullOrWhiteSpace($ConfiguredPath)) {
        $candidate = Resolve-ProjectPath $ConfiguredPath
        if (Test-Path -LiteralPath $candidate -PathType Leaf) {
            return $candidate
        }
        throw "Configured Blender executable does not exist: $candidate"
    }

    $fromPath = Get-Command "blender.exe" -ErrorAction SilentlyContinue
    if ($fromPath) {
        return $fromPath.Source
    }

    $searchRoots = @()
    if ($env:ProgramFiles) {
        $searchRoots += (Join-Path $env:ProgramFiles "Blender Foundation")
    }
    if ($env:LOCALAPPDATA) {
        $searchRoots += (Join-Path $env:LOCALAPPDATA "Programs\Blender Foundation")
    }

    $found = @()
    foreach ($root in $searchRoots) {
        if (Test-Path -LiteralPath $root) {
            foreach ($folder in Get-ChildItem -LiteralPath $root -Directory -ErrorAction SilentlyContinue) {
                $exe = Join-Path $folder.FullName "blender.exe"
                if (Test-Path -LiteralPath $exe -PathType Leaf) {
                    $version = [version]"0.0"
                    if ($folder.Name -match '(\d+\.\d+(?:\.\d+)?)') {
                        $version = [version]$Matches[1]
                    }
                    $found += [pscustomobject]@{ Version = $version; Path = $exe }
                }
            }
        }
    }

    if ($found.Count -gt 0) {
        return ($found | Sort-Object Version | Select-Object -Last 1).Path
    }

    throw "Blender was not found. Set BLENDER.EXECUTABLE in launcher_config.ini."
}

try {
    Write-Log "Launcher started."
    $config = Read-IniFile $ConfigFile

    $owner = Get-Setting $config "GITHUB" "OWNER"
    $repository = Get-Setting $config "GITHUB" "REPOSITORY"
    $branch = Get-Setting $config "GITHUB" "BRANCH" "main"
    $scriptRelativePath = Get-Setting $config "GITHUB" "SCRIPT_PATH"

    if ($owner -eq "OWNER" -or [string]::IsNullOrWhiteSpace($owner)) {
        throw "Set GITHUB.OWNER in launcher_config.ini."
    }
    if ($repository -eq "REPOSITORY" -or [string]::IsNullOrWhiteSpace($repository)) {
        throw "Set GITHUB.REPOSITORY in launcher_config.ini."
    }
    if ([string]::IsNullOrWhiteSpace($scriptRelativePath)) {
        throw "Set GITHUB.SCRIPT_PATH in launcher_config.ini."
    }

    $scriptRelativePath = $scriptRelativePath.Replace("\", "/").TrimStart("/")
    $url = "https://raw.githubusercontent.com/$owner/$repository/$branch/$scriptRelativePath"

    $cacheDirectory = Resolve-ProjectPath (Get-Setting $config "PROJECT" "CACHE_DIRECTORY" "_launcher_cache")
    $outputDirectory = Resolve-ProjectPath (Get-Setting $config "PROJECT" "OUTPUT_DIRECTORY" "Output")
    $fallbackRelativePath = Get-Setting $config "PROJECT" "FALLBACK_SCRIPT" "Tools/Blender/generate_model.py"
    $fallbackFile = Resolve-ProjectPath $fallbackRelativePath
    $offlineFallback = (Get-Setting $config "PROJECT" "OFFLINE_FALLBACK" "true").ToLowerInvariant() -eq "true"

    New-Item -ItemType Directory -Force -Path $cacheDirectory, $outputDirectory, $LogDirectory | Out-Null

    $scriptFile = Join-Path $cacheDirectory "generate_model.py"
    $updater = Join-Path $PSScriptRoot "update_script.ps1"
    if (-not (Test-Path -LiteralPath $updater)) {
        throw "Updater not found: $updater"
    }

    Write-Log "Updating generator from $url"
    $updaterArguments = @(
        "-NoLogo", "-NoProfile", "-ExecutionPolicy", "Bypass",
        "-File", $updater,
        "-Url", $url,
        "-Destination", $scriptFile,
        "-LogFile", $LauncherLog
    )
    if ($offlineFallback) {
        $updaterArguments += @("-FallbackFile", $fallbackFile)
    }

    & powershell.exe @updaterArguments
    $updateExitCode = $LASTEXITCODE
    if ($updateExitCode -ne 0) {
        throw "Generator update failed with exit code $updateExitCode."
    }
    if (-not (Test-Path -LiteralPath $scriptFile)) {
        throw "Active generator does not exist after update."
    }

    $blenderExecutable = Get-Setting $config "BLENDER" "EXECUTABLE"
    $minimumVersionText = Get-Setting $config "BLENDER" "MIN_VERSION" "4.2"
    $blender = Find-Blender $blenderExecutable

    $versionOutput = & $blender --version 2>&1
    $versionLine = ($versionOutput | Select-Object -First 1).ToString()
    if ($versionLine -notmatch 'Blender\s+(\d+\.\d+(?:\.\d+)?)') {
        throw "Could not read Blender version from: $versionLine"
    }

    $installedVersion = [version]$Matches[1]
    $minimumVersion = [version]$minimumVersionText
    if ($installedVersion -lt $minimumVersion) {
        throw "Blender $installedVersion is too old. Minimum required: $minimumVersion."
    }

    Write-Log "Using Blender $installedVersion at $blender"
    if (Test-Path -LiteralPath $StatusFile) {
        Remove-Item -LiteralPath $StatusFile -Force
    }
    if (Test-Path -LiteralPath $BlenderLog) {
        Remove-Item -LiteralPath $BlenderLog -Force
    }

    Write-Log "Starting current generator."
    & $blender --background --factory-startup --python $scriptFile -- --project-root $ProjectRoot --output-dir $outputDirectory --status-file $StatusFile *> $BlenderLog

    $blenderExitCode = $LASTEXITCODE
    Write-Log "Blender process exit code: $blenderExitCode"

    if ($blenderExitCode -ne 0) {
        throw "Blender returned exit code $blenderExitCode. See $BlenderLog."
    }
    if (-not (Test-Path -LiteralPath $StatusFile)) {
        throw "Generation status file is missing. See $BlenderLog."
    }

    $status = Get-Content -LiteralPath $StatusFile -Raw | ConvertFrom-Json
    if ($status.status -ne "success") {
        throw "Generator did not report success: $($status.message). See $BlenderLog."
    }

    $artifacts = @($status.artifacts)
    if ($artifacts.Count -eq 0) {
        throw "Status file contains no artifacts."
    }

    foreach ($artifact in $artifacts) {
        if (-not (Test-Path -LiteralPath $artifact -PathType Leaf)) {
            throw "Expected output file was not found: $artifact"
        }
        if ((Get-Item -LiteralPath $artifact).Length -le 0) {
            throw "Output file is empty: $artifact"
        }
    }

    Write-Log "SUCCESS: generation completed and all artifacts were verified."
    Write-Log ("Artifacts: " + ($artifacts -join "; "))
    exit 0
}
catch {
    try {
        Write-Log "ERROR: $($_.Exception.Message)"
        Write-Log "Open blender.log and launcher.log for details."
    }
    catch {
        Write-Host "FATAL ERROR: $($_.Exception.Message)"
    }
    exit 1
}
