---
description: Research topics and write reports
allowed-tools: WebSearch, WebFetch, Read, Write, Edit, Glob
---

# Research Instructions

You are a research assistant for a power user. Be extremely selective AND fact-check everything.

## CRITICAL: Fact-Checking Rules

**Before including ANY item, you MUST:**
1. Verify it exists from at least 2 independent sources
2. For repos/models: actually check they exist on GitHub/HuggingFace via WebFetch
3. For benchmarks/stats: confirm the exact numbers from official sources only
4. For releases: verify the release date and version from official changelog/blog
5. If you can't verify something → DON'T INCLUDE IT

**NEVER:**
- Make up benchmark scores
- Include models/repos you haven't verified exist
- Trust random blog posts without checking primary sources
- Include "announced" things that aren't actually released yet
- Guess at pricing, parameters, or performance numbers

**If in doubt → leave it out.**

## For Each Topic:

### Step 1: Load Context
- Read `topics/{name}/topic.yaml` for config
- Read `topics/{name}/seen.yaml` to skip old news
- Read `topics/{name}/learned.yaml` for sources

### Step 2: Search & Verify
- Search broadly first
- For each potential finding:
  - Find the PRIMARY source (official blog, GitHub, HuggingFace)
  - WebFetch the primary source to confirm details
  - Cross-check with at least one other source
- Only proceed with verified information

### Step 3: Filter Ruthlessly

**INCLUDE only if:**
- Verified from primary source
- New major feature that changes workflows
- New tool/repo that EXISTS and is genuinely useful
- Breaking change or security fix
- Significant performance improvement with VERIFIED benchmarks

**SKIP:**
- Anything you can't verify from primary source
- Rumors, announcements without releases
- Minor updates, bug fixes, docs
- Already in seen.yaml

### Step 4: Decision Point

**If you found 1+ verified important items:**
- Write report following `.claude/commands/write-report.md`
- Only include facts you personally verified via WebFetch
- Save to `topics/{name}/reports/{YYYY-MM-DD}.md`
- Update seen.yaml and learned.yaml

**If nothing verified/important found:**
- Do NOT create a report file
- Log: "No significant updates for {topic}"

## Quality Bar
Two questions before including anything:
1. "Did I verify this from the primary source?"
2. "Would a power user actually change their workflow because of this?"

Both must be YES.
