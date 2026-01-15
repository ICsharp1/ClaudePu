---
description: Add a new research topic interactively
allowed-tools: Read, Write, Bash(mkdir:*)
---

Help the user create a new research topic. Ask questions one at a time.

## Step 1: Read config to get reports path
Read `config.yaml` to get the `reports_path`.

## Step 2: Ask for topic details (one at a time)

1. **Topic name** - folder name, use kebab-case (e.g., `ai-models`, `web-dev-tools`)
2. **Description** - what to track and why (be detailed, this guides the search)
3. **Seed queries** - 2-4 starting search queries
4. **Keywords** - what makes something relevant to this topic
5. **Frequency** - how often to check in days (default: 3)

## Step 3: Ask about email notifications

Ask: "Do you want email notifications for this topic? (yes/no)"

If yes:
- Ask: "Enter email addresses (one per line, empty line when done):"
- Collect ALL email addresses they provide
- Can be 1 or many

## Step 4: Create the files

1. Create folder: `topics/{name}/`
2. Create reports folder at: `{reports_path}/{name}/`

3. Create `topics/{name}/topic.yaml`:
```yaml
name: {Friendly Name}
enabled: true
frequency_days: {frequency}

description: |
  {Their description}

seed_queries:
  - "{query1}"
  - "{query2}"

keywords:
  - {keyword1}
  - {keyword2}

email:
  enabled: {true/false}
  recipients:
    - {email1}
    - {email2}
    - {etc...}
```

4. Create `topics/{name}/learned.yaml`:
```yaml
reliable: []
avoid: []
good_search_terms: []
```

5. Create `topics/{name}/seen.yaml`:
```yaml
items: []
```

## Step 5: Confirm

Tell the user:
- Topic "{name}" created successfully
- Reports will be saved to: {reports_path}/{name}/
- Email notifications: {enabled/disabled} {list recipients if enabled}
- To run now: `.\researcher.ps1 -Topics "{name}"`
- Or wait for automatic check on next startup
