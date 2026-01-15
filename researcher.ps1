# Claude Researcher - Main Script
param(
    [Parameter(Mandatory=$true)]
    [string[]]$Topics
)

$root = $PSScriptRoot
$stateFile = "$root\state.txt"
$configFile = "$root\config.yaml"
$logFile = "$root\researcher.log"

function Write-Log {
    param([string]$Message)
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    "$timestamp - $Message" | Add-Content $logFile
    Write-Host $Message
}

function Get-YamlValue {
    param([string]$Content, [string]$Key)
    if ($Content -match "(?m)^\s*${Key}\s*:\s*(.+)$") {
        return $matches[1].Trim().Trim('"').Trim("'")
    }
    return $null
}

function Get-YamlList {
    param([string]$Content, [string]$Key)
    $list = @()
    if ($Content -match "(?s)${Key}\s*:\s*\n((?:\s*-\s*.+\n?)+)") {
        $matches[1] -split "`n" | ForEach-Object {
            if ($_ -match "^\s*-\s*(.+)$") {
                $list += $matches[1].Trim()
            }
        }
    }
    return $list
}

function Get-Config {
    if (-not (Test-Path $configFile)) { return $null }
    $config = Get-Content $configFile -Raw
    return @{
        reports_path = Get-YamlValue $config "reports_path"
        smtp_enabled = (Get-YamlValue $config "enabled") -eq "true"
        smtp_server = Get-YamlValue $config "server"
        smtp_port = [int](Get-YamlValue $config "port")
        smtp_user = Get-YamlValue $config "user"
        smtp_password_env = Get-YamlValue $config "password_env"
    }
}

function Convert-MarkdownToHtml {
    param([string]$Markdown)

    $html = $Markdown
    $html = $html -replace "(?m)^### (.+)$", '<h3>$1</h3>'
    $html = $html -replace "(?m)^## (.+)$", '<h2>$1</h2>'
    $html = $html -replace "(?m)^# (.+)$", '<h1>$1</h1>'
    $html = $html -replace "\*\*([^\*]+)\*\*", '<strong>$1</strong>'
    $html = $html -replace "``([^``]+)``", '<code style="background:#f4f4f4;padding:2px 6px;border-radius:3px;">$1</code>'
    $html = $html -replace "\[([^\]]+)\]\(([^\)]+)\)", '<a href="$2" style="color:#007acc;">$1</a>'

    $lines = $html -split "`n"
    $result = @()
    $inList = $false

    foreach ($line in $lines) {
        if ($line -match "^\s*- (.+)$") {
            if (-not $inList) {
                $result += '<ul style="padding-left:20px;margin:10px 0;">'
                $inList = $true
            }
            $result += "<li style='margin:5px 0;'>$($matches[1])</li>"
        } else {
            if ($inList) {
                $result += '</ul>'
                $inList = $false
            }
            $result += $line
        }
    }
    if ($inList) { $result += '</ul>' }

    $html = $result -join "`n"
    $html = $html -replace "(?m)^---+$", '<hr style="border:none;border-top:1px solid #ddd;margin:20px 0;">'

    return $html
}

function Send-ResearchEmail {
    param(
        [string]$Topic,
        [string]$ReportPath,
        [string[]]$Recipients,
        [hashtable]$Config
    )

    try {
        $reportContent = Get-Content $ReportPath -Raw -Encoding UTF8
        $reportDate = (Get-Item $ReportPath).BaseName

        $subject = "[$Topic] Research Update - $reportDate"
        if ($reportContent -match "## TL;DR\s*\n(.+)") {
            $tldr = $matches[1].Trim()
            if ($tldr.Length -gt 60) { $tldr = $tldr.Substring(0, 57) + "..." }
            $subject = "[$Topic] $tldr"
        }

        $htmlContent = Convert-MarkdownToHtml $reportContent

        $htmlBody = @"
<!DOCTYPE html>
<html>
<head><meta charset="utf-8"></head>
<body style="font-family: -apple-system, BlinkMacSystemFont, Segoe UI, Roboto, sans-serif; line-height: 1.6; max-width: 600px; margin: 0 auto; padding: 20px; color: #333;">
$htmlContent
</body>
</html>
"@

        $password = [Environment]::GetEnvironmentVariable($Config.smtp_password_env, "User")
        if (-not $password) {
            $password = [Environment]::GetEnvironmentVariable($Config.smtp_password_env, "Machine")
        }
        if (-not $password) {
            Write-Log "ERROR: SMTP password not found"
            return $false
        }

        $securePassword = ConvertTo-SecureString $password -AsPlainText -Force
        $credential = New-Object System.Management.Automation.PSCredential($Config.smtp_user, $securePassword)

        Send-MailMessage -From $Config.smtp_user -To $Recipients -Subject $subject -Body $htmlBody -BodyAsHtml -SmtpServer $Config.smtp_server -Port $Config.smtp_port -UseSsl -Credential $credential -Encoding UTF8

        Write-Log "Email sent to $($Recipients -join ', ')"
        return $true
    } catch {
        Write-Log "ERROR sending email: $_"
        return $false
    }
}

# ============ MAIN ============

Write-Log "Researcher started for topics: $($Topics -join ', ')"

$config = Get-Config
if (-not $config) {
    Write-Log "ERROR: config.yaml not found. Run install.ps1 first."
    exit 1
}

$reportsPath = $config.reports_path
$today = (Get-Date).ToString("yyyy-MM-dd")
$topicList = $Topics -join ", "

# Create reports path in prompt so Claude knows where to save
$prompt = @"
Read the file .claude/commands/research.md and follow those instructions exactly.

Research these topics: $topicList

IMPORTANT - Report paths:
- Save reports to: $reportsPath\{topic-name}\{date}.md
- Topic configs are in: topics\{topic-name}\

Remember:
- Only create a report if there is something genuinely important
- If nothing significant found, do NOT create a report file
- Follow the short format in .claude/commands/write-report.md
- Update seen.yaml only if you wrote a report
"@

Write-Log "Calling Claude..."
Set-Location $root

try {
    claude -p $prompt --allowedTools "WebSearch,WebFetch,Read,Write,Edit,Glob,Bash(mkdir:*)"
    Write-Log "Claude completed"
} catch {
    Write-Log "Claude failed: $_"
    exit 1
}

# Check which topics got reports
$state = @{}
if (Test-Path $stateFile) {
    Get-Content $stateFile | Where-Object { $_ -match "=" } | ForEach-Object {
        $parts = $_ -split "="
        if ($parts.Count -eq 2) {
            $state[$parts[0].Trim()] = $parts[1].Trim()
        }
    }
}

foreach ($topic in $Topics) {
    $reportDir = Join-Path $reportsPath $topic
    $reportPath = Join-Path $reportDir "$today.md"

    if (Test-Path $reportPath) {
        $state[$topic] = $today
        Write-Log "Report created for '$topic'"

        # Check if email enabled for this topic
        $topicConfigPath = "$root\topics\$topic\topic.yaml"
        if ((Test-Path $topicConfigPath) -and $config.smtp_enabled) {
            $topicConfig = Get-Content $topicConfigPath -Raw
            $emailEnabled = $topicConfig -match "email:" -and $topicConfig -match "enabled:\s*true"

            if ($emailEnabled) {
                $recipients = Get-YamlList $topicConfig "recipients"
                if ($recipients.Count -gt 0) {
                    Write-Log "Sending email to: $($recipients -join ', ')"
                    Send-ResearchEmail -Topic $topic -ReportPath $reportPath -Recipients $recipients -Config $config
                }
            }
        }
    } else {
        Write-Log "No report for '$topic' - nothing significant found"
    }
}

$state.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" } | Set-Content $stateFile
Write-Log "Researcher finished"
