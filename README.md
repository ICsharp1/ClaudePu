# Claude Researcher

Automated research tool powered by Claude Code that tracks topics you care about and sends you email updates.

## Features

- ✅ **Automated Research** - Runs on schedule (startup, daily, after hibernate resume)
- ✅ **Smart Filtering** - Only reports genuinely important updates
- ✅ **Fact-Checking** - Verifies information from primary sources
- ✅ **Email Notifications** - HTML-formatted reports sent to your inbox
- ✅ **Feedback System** - Improve results over time with simple commands
- ✅ **Duplicate Prevention** - Tracks what's already been reported
- ✅ **Source Learning** - Learns which sources are reliable/unreliable
- ✅ **Offline Resilient** - Waits for internet connection with retry logic
- ✅ **Single-File Installer** - Everything bundled in one PowerShell script

## Quick Start

### Prerequisites
- Windows 10/11
- [Claude Code](https://claude.com/code) installed
- PowerShell 5.1+

### Installation

1. Download `ClaudeResearcher-Installer.ps1` from [Releases](https://github.com/ICsharp1/ClaudePu/releases)

2. **For automatic scheduling (recommended):**
   - Right-click PowerShell → "Run as Administrator"
   - Run: `powershell -ExecutionPolicy Bypass -File "C:\Path\To\ClaudeResearcher-Installer.ps1"`

   **Without admin privileges:**
   - Open PowerShell normally
   - Run: `powershell -ExecutionPolicy Bypass -File "C:\Path\To\ClaudeResearcher-Installer.ps1"`
   - Task Scheduler will be skipped (you can set it up later with the provided script)

3. Follow the prompts to configure:
   - Install location
   - Reports location
   - Email notifications (optional)
   - Automatic startup (requires admin)

### Add Your First Topic

```powershell
powershell -File "C:\Users\<YourName>\AppData\Local\ClaudeResearcher\add-topic.ps1"
```

Example topics:
- Claude Code updates
- New AI models
- Framework releases
- Security vulnerabilities in your stack

### Commands

```powershell
# Add a new topic
powershell -File "<install-path>\add-topic.ps1"

# Run research manually
powershell -File "<install-path>\researcher.ps1" -Topics "topic-name"

# Give feedback to improve results
powershell -File "<install-path>\feedback.ps1"

# Check what's due (runs automatically)
powershell -File "<install-path>\checker.ps1"

# Uninstall
powershell -File "<install-path>\uninstall.ps1"
```

## How It Works

1. **Task Scheduler** triggers on startup, daily at 10am, and after workstation unlock
2. **Checker** reads topic configs and checks what's due based on `frequency_days`
3. **Researcher** calls Claude Code to search the web, verify facts, and write reports
4. **Reports** are saved as markdown files in your reports folder
5. **Email** (optional) sends HTML-formatted notifications

## Files Per Topic

| File | Purpose |
|------|---------|
| `topic.yaml` | Name, description, frequency, email settings |
| `seen.yaml` | Items already reported (avoid duplicates) |
| `learned.yaml` | Good/bad sources Claude discovered |
| `feedback.yaml` | Your preferences (run feedback.ps1 to add) |

## Feedback System

Claude learns from your feedback to improve future reports:

```powershell
powershell -File "feedback.ps1"
```

Options:
1. **Want MORE of** - Types of content to prioritize
2. **Want LESS of** - Types of content to skip
3. **Rate a report** - Give feedback on past reports
4. **General note** - Any other guidance

Claude processes feedback before each research run and reorganizes the feedback file automatically.

## Claude Code Skills

The tool includes slash commands for interactive use:

```
# In Claude Code interactive mode
cd <install-path>
claude

# Then use:
/project:research topic-name
/project:add-topic new-topic
```

## Configuration

### Email Setup (Gmail)

1. Enable 2-Step Verification at https://myaccount.google.com/security
2. Create App Password at https://myaccount.google.com/apppasswords
3. Set environment variable:
```powershell
[Environment]::SetEnvironmentVariable("SMTP_PASSWORD", "your-16-char-password", "User")
```

### Scheduling

The tool creates a Windows Task Scheduler task with 3 triggers:
- **Startup** - 2 minutes after boot
- **Daily** - 10:00 AM every day
- **Unlock** - 1 minute after unlocking workstation (handles hibernate/sleep)

## Architecture

```
ClaudeResearcher/
├── ClaudeResearcher-Installer.ps1  (Single-file installer)
├── checker.ps1                      (Lightweight startup check)
├── researcher.ps1                   (Main research script)
├── add-topic.ps1                    (Interactive topic creation)
├── feedback.ps1                     (Feedback collection)
├── guide.md                         (Quick reference)
├── .claude/commands/                (Claude Code skills)
│   ├── research.md
│   ├── write-report.md
│   └── add-topic.md
└── topics/
    └── <topic-name>/
        ├── topic.yaml
        ├── seen.yaml
        ├── learned.yaml
        └── feedback.yaml
```

## FAQ

**Q: How long does research take?**
A: 3-7 minutes typically, up to 10 minutes for topics with lots of new content.

**Q: Does it work after hibernate/sleep?**
A: Yes, the workstation unlock trigger handles wake-from-hibernate scenarios.

**Q: What if there's no internet on startup?**
A: Checker waits up to 15 minutes (3 retries × 5 minutes) before giving up.

**Q: Can I run it manually?**
A: Yes: `powershell -File "researcher.ps1" -Topics "topic-name"`

**Q: How do I improve results?**
A: Run `feedback.ps1` after reading reports to tell Claude what you want more/less of.

**Q: Where are logs stored?**
A: `checker.log` and `researcher.log` in the install directory.

**Q: I installed without admin. How do I enable automatic scheduling?**
A: Run PowerShell as Administrator and execute the setup script that was created during installation:
```powershell
powershell -ExecutionPolicy Bypass -File "C:\Users\<YourName>\AppData\Local\ClaudeResearcher\setup-scheduler.ps1"
```

## License

MIT

## Credits

Built with [Claude Code](https://claude.com/code) by Anthropic.

Co-Authored-By: Claude Sonnet 4.5
