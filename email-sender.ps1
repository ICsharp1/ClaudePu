# Claude Researcher - Email Sender Module
# Sends research reports via SMTP

function Send-ResearchEmail {
    param(
        [Parameter(Mandatory=$true)]
        [string]$Topic,

        [Parameter(Mandatory=$true)]
        [string]$ReportPath,

        [Parameter(Mandatory=$true)]
        [string[]]$Recipients,

        [Parameter(Mandatory=$true)]
        [hashtable]$SmtpConfig
    )

    $logFile = "$PSScriptRoot\email.log"

    function Write-EmailLog {
        param([string]$Message)
        $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
        "$timestamp - $Message" | Add-Content $logFile
        Write-Host $Message
    }

    try {
        # Read report content
        $reportContent = Get-Content $ReportPath -Raw
        $reportDate = (Get-Item $ReportPath).BaseName

        # Extract TL;DR for email subject
        $subject = "[$Topic] Research Update - $reportDate"
        if ($reportContent -match "## TL;DR\s*\n(.+)") {
            $tldr = $matches[1].Trim()
            $subject = "[$Topic] $tldr"
        }

        # Convert markdown to simple HTML
        $htmlBody = @"
<html>
<head>
<style>
    body { font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif; line-height: 1.6; max-width: 600px; margin: 0 auto; padding: 20px; }
    h1 { color: #333; border-bottom: 2px solid #007acc; padding-bottom: 10px; }
    h2 { color: #007acc; margin-top: 20px; }
    a { color: #007acc; }
    code { background: #f4f4f4; padding: 2px 6px; border-radius: 3px; }
    ul { padding-left: 20px; }
    li { margin: 8px 0; }
</style>
</head>
<body>
<pre style="white-space: pre-wrap; font-family: inherit;">
$reportContent
</pre>
</body>
</html>
"@

        # Get password from environment variable
        $password = [Environment]::GetEnvironmentVariable($SmtpConfig.password_env, "User")
        if (-not $password) {
            $password = [Environment]::GetEnvironmentVariable($SmtpConfig.password_env, "Machine")
        }

        if (-not $password) {
            Write-EmailLog "ERROR: SMTP password not found in env var '$($SmtpConfig.password_env)'"
            return $false
        }

        # Create credential
        $securePassword = ConvertTo-SecureString $password -AsPlainText -Force
        $credential = New-Object System.Management.Automation.PSCredential($SmtpConfig.user, $securePassword)

        # Send email
        $mailParams = @{
            From = $SmtpConfig.user
            To = $Recipients
            Subject = $subject
            Body = $htmlBody
            BodyAsHtml = $true
            SmtpServer = $SmtpConfig.server
            Port = $SmtpConfig.port
            UseSsl = $true
            Credential = $credential
        }

        Send-MailMessage @mailParams

        Write-EmailLog "Email sent to $($Recipients -join ', ') for topic '$Topic'"
        return $true

    } catch {
        Write-EmailLog "ERROR sending email: $_"
        return $false
    }
}

# Export function
Export-ModuleMember -Function Send-ResearchEmail
