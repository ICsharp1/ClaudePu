# Claude Researcher - Installer
# Run this once to set up the tool

$root = $PSScriptRoot

Write-Host ""
Write-Host "=== Claude Researcher Setup ===" -ForegroundColor Cyan
Write-Host ""

# 1. Reports Path
Write-Host "Where do you want reports saved?" -ForegroundColor Yellow
Write-Host "(This is where .md report files will be stored)"
Write-Host ""
$defaultReportsPath = "$env:USERPROFILE\Documents\ClaudeResearcherReports"
$reportsPath = Read-Host "Reports path [$defaultReportsPath]"
if ([string]::IsNullOrWhiteSpace($reportsPath)) {
    $reportsPath = $defaultReportsPath
}

# Create reports folder
if (-not (Test-Path $reportsPath)) {
    New-Item -ItemType Directory -Path $reportsPath -Force | Out-Null
    Write-Host "Created: $reportsPath" -ForegroundColor Green
}

# 2. SMTP Setup (Optional)
Write-Host ""
Write-Host "Do you want to set up email notifications? (y/n)" -ForegroundColor Yellow
$setupEmail = Read-Host
if ($setupEmail -eq 'y' -or $setupEmail -eq 'Y') {
    Write-Host ""
    $smtpEmail = Read-Host "SMTP Email (e.g., yourname@gmail.com)"
    $smtpPassword = Read-Host "App Password (16 chars, no spaces)" -AsSecureString
    $smtpPasswordPlain = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($smtpPassword))

    # Save password to environment variable
    [Environment]::SetEnvironmentVariable("SMTP_PASSWORD", $smtpPasswordPlain, "User")
    Write-Host "SMTP password saved to environment variable" -ForegroundColor Green

    $smtpEnabled = $true
} else {
    $smtpEmail = ""
    $smtpEnabled = $false
}

# 3. Write config.yaml
$configContent = @"
reports_path: $reportsPath

defaults:
  frequency_days: 3
  max_report_age_days: 30

smtp:
  enabled: $($smtpEnabled.ToString().ToLower())
  server: smtp.gmail.com
  port: 587
  user: $smtpEmail
  password_env: SMTP_PASSWORD
"@

$configContent | Set-Content "$root\config.yaml" -Encoding UTF8
Write-Host "Config saved: $root\config.yaml" -ForegroundColor Green

# 4. Task Scheduler Setup
Write-Host ""
Write-Host "Do you want to run automatically on startup? (y/n)" -ForegroundColor Yellow
$setupScheduler = Read-Host
if ($setupScheduler -eq 'y' -or $setupScheduler -eq 'Y') {
    try {
        # Remove existing task if present
        Unregister-ScheduledTask -TaskName "ClaudeResearcherCheck" -Confirm:$false -ErrorAction SilentlyContinue

        $action = New-ScheduledTaskAction -Execute "powershell.exe" `
            -Argument "-WindowStyle Hidden -ExecutionPolicy Bypass -File `"$root\checker.ps1`""

        $trigger = New-ScheduledTaskTrigger -AtStartup
        $trigger.Delay = "PT2M"

        $settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -DontStopOnIdleEnd

        Register-ScheduledTask -TaskName "ClaudeResearcherCheck" `
            -Action $action -Trigger $trigger -Settings $settings `
            -Description "Claude Researcher - checks for due topics on startup" `
            -RunLevel Highest -Force | Out-Null

        Write-Host "Task Scheduler configured - will run on startup" -ForegroundColor Green
    } catch {
        Write-Host "Failed to set up Task Scheduler: $_" -ForegroundColor Red
        Write-Host "You may need to run this as Administrator" -ForegroundColor Yellow
    }
}

# 5. Create topics folder if needed
if (-not (Test-Path "$root\topics")) {
    New-Item -ItemType Directory -Path "$root\topics" -Force | Out-Null
}

# Done
Write-Host ""
Write-Host "=== Setup Complete ===" -ForegroundColor Cyan
Write-Host ""
Write-Host "Tool location: $root" -ForegroundColor White
Write-Host "Reports path:  $reportsPath" -ForegroundColor White
Write-Host ""
Write-Host "Next steps:" -ForegroundColor Yellow
Write-Host "  1. Add a topic:  claude -p 'Run /project:add-topic'"
Write-Host "  2. Manual run:   .\researcher.ps1 -Topics 'topic-name'"
Write-Host "  3. Test checker: .\checker.ps1"
Write-Host ""
