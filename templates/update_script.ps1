param(
    [Parameter(Mandatory = $true)]
    [ValidatePattern('^https://')]
    [string]$Url,

    [Parameter(Mandatory = $true)]
    [string]$Destination,

    [string]$FallbackFile = "",
    [string]$LogFile = ""
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

function Write-Log {
    param([string]$Message)

    $line = "[{0}] {1}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $Message
    Write-Host $line

    if (-not [string]::IsNullOrWhiteSpace($LogFile)) {
        $logDirectory = Split-Path -Parent $LogFile
        if ($logDirectory -and -not (Test-Path -LiteralPath $logDirectory)) {
            New-Item -ItemType Directory -Force -Path $logDirectory | Out-Null
        }
        Add-Content -LiteralPath $LogFile -Value $line -Encoding UTF8
    }
}

$tempFile = "$Destination.download.tmp"
$previousFile = "$Destination.previous"

try {
    $destinationDirectory = Split-Path -Parent $Destination
    if (-not (Test-Path -LiteralPath $destinationDirectory)) {
        New-Item -ItemType Directory -Force -Path $destinationDirectory | Out-Null
    }

    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $downloaded = $false

    for ($attempt = 1; $attempt -le 3; $attempt++) {
        try {
            if (Test-Path -LiteralPath $tempFile) {
                Remove-Item -LiteralPath $tempFile -Force
            }

            Write-Log "Downloading generator (attempt $attempt of 3)."
            Invoke-WebRequest -Uri $Url -OutFile $tempFile -UseBasicParsing -TimeoutSec 30

            if (-not (Test-Path -LiteralPath $tempFile)) {
                throw "Download did not create a file."
            }

            $fileInfo = Get-Item -LiteralPath $tempFile
            if ($fileInfo.Length -lt 100) {
                throw "Downloaded file is empty or unexpectedly small."
            }

            $content = [System.IO.File]::ReadAllText($tempFile)
            if ($content -match '(?is)^\s*(<!doctype\s+html|<html[\s>])') {
                throw "The server returned HTML instead of a Python script."
            }

            if ($content -match '(?i)version not found|404: not found') {
                throw "The downloaded response looks like an error page."
            }

            $downloaded = $true
            break
        }
        catch {
            Write-Log "Attempt $attempt failed: $($_.Exception.Message)"
            if ($attempt -lt 3) {
                Start-Sleep -Seconds 2
            }
        }
    }

    if (-not $downloaded) {
        throw "Could not download a valid generator from GitHub."
    }

    $sha256 = (Get-FileHash -LiteralPath $tempFile -Algorithm SHA256).Hash

    if (Test-Path -LiteralPath $Destination) {
        if (Test-Path -LiteralPath $previousFile) {
            Remove-Item -LiteralPath $previousFile -Force
        }

        # Replace on the same volume; preserve the previous file as a rollback copy.
        [System.IO.File]::Replace($tempFile, $Destination, $previousFile, $true)
    }
    else {
        Move-Item -LiteralPath $tempFile -Destination $Destination
    }

    Write-Log "Update successful. SHA256: $sha256"
    Write-Log "Active generator: $Destination"
    exit 0
}
catch {
    Write-Log "Online update failed: $($_.Exception.Message)"

    if (Test-Path -LiteralPath $tempFile) {
        Remove-Item -LiteralPath $tempFile -Force -ErrorAction SilentlyContinue
    }

    # Prefer the last successfully cached version.
    if ((Test-Path -LiteralPath $Destination) -and (Get-Item -LiteralPath $Destination).Length -gt 0) {
        Write-Log "OFFLINE MODE: using the existing cached generator."
        exit 0
    }

    # Use the bundled fallback only when explicitly supplied and present.
    if (-not [string]::IsNullOrWhiteSpace($FallbackFile) -and (Test-Path -LiteralPath $FallbackFile)) {
        Copy-Item -LiteralPath $FallbackFile -Destination $Destination -Force
        Write-Log "OFFLINE MODE: installed bundled fallback generator."
        exit 0
    }

    Write-Log "FATAL: no cached or fallback generator is available."
    exit 2
}
