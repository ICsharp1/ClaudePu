# Claude Researcher - Checker Script
$root = $PSScriptRoot
$stateFile = "$root\state.txt"
$topicsDir = "$root\topics"
$logFile = "$root\checker.log"

function Write-Log {
    param([string]$Message)
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    "$timestamp - $Message" | Add-Content $logFile
    Write-Host $Message
}

function Test-InternetConnection {
    try {
        $response = Invoke-WebRequest -Uri "https://www.google.com" -UseBasicParsing -TimeoutSec 10 -ErrorAction Stop
        return $response.StatusCode -eq 200
    } catch {
        return $false
    }
}

function Wait-ForInternet {
    param(
        [int]$MaxRetries = 3,
        [int]$WaitSeconds = 300  # 5 minutes
    )

    for ($i = 1; $i -le $MaxRetries; $i++) {
        if (Test-InternetConnection) {
            Write-Log "Internet connection available"
            return $true
        }

        if ($i -lt $MaxRetries) {
            Write-Log "No internet connection (attempt $i/$MaxRetries). Waiting $($WaitSeconds/60) minutes..."
            Start-Sleep -Seconds $WaitSeconds
        }
    }

    Write-Log "No internet connection after $MaxRetries attempts. Giving up."
    return $false
}

Write-Log "Checker started"

# Wait for internet before proceeding
if (-not (Wait-ForInternet)) {
    Write-Log "Checker finished (no internet)"
    exit 0
}

$state = @{}
if (Test-Path $stateFile) {
    Get-Content $stateFile | Where-Object { $_ -match "=" } | ForEach-Object {
        $parts = $_ -split "="
        if ($parts.Count -eq 2) {
            try { $state[$parts[0].Trim()] = [datetime]$parts[1].Trim() } catch {}
        }
    }
}

$needsRun = @()
if (Test-Path $topicsDir) {
    Get-ChildItem $topicsDir -Directory | ForEach-Object {
        $topicName = $_.Name
        $configPath = "$($_.FullName)\topic.yaml"
        if (Test-Path $configPath) {
            $config = Get-Content $configPath -Raw
            $enabled = -not ($config -match "enabled:\s*(false|no)")
            if ($enabled -and $config -match "frequency_days:\s*(\d+)") {
                $freq = [int]$matches[1]
                $lastRun = $state[$topicName]
                $daysSince = if ($lastRun) { ((Get-Date) - $lastRun).Days } else { 999 }
                Write-Log "Topic '$topicName': last run $daysSince days ago, frequency $freq days"
                if ($daysSince -ge $freq) { $needsRun += $topicName }
            }
        }
    }
}

if ($needsRun.Count -gt 0) {
    Write-Log "Topics due: $($needsRun -join ', ')"
    & "$root\researcher.ps1" -Topics $needsRun
} else {
    Write-Log "Nothing due today"
}
Write-Log "Checker finished"
