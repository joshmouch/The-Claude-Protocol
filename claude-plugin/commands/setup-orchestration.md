---
name: setup-orchestration
description: Set up beads orchestration for the current project
user-invocable: true
---

# Setup Beads Orchestration

You are setting up beads-based multi-agent orchestration for the current project. Follow these steps exactly in order. Stop and report to the user if any step fails.

## Step 1: Verify bd CLI

Run `bd --version` to check if the beads CLI is installed.

If the command fails or is not found, tell the user:
> The `bd` CLI is required but not installed. Install it with: `pip install beads-cli` or see https://github.com/AvivK5498/The-Claude-Protocol for instructions.

Do not proceed until `bd` is available.

## Step 2: Initialize beads

Check if a `.beads/` directory exists in the current working directory.

- If it does NOT exist, run `bd init`.
- If it already exists, skip this step and inform the user that beads is already initialized.

## Step 3: Configure custom status

Run:
```
bd config set status.custom inreview
```

This adds the `inreview` status used by the orchestrator workflow.

## Step 4: Create memory directory

Create the directory `.beads/memory/` if it does not exist. Then create an empty file `.beads/memory/knowledge.jsonl` if it does not exist.

## Step 5: Install recall script

Copy the file `recall.ps1` from the plugin's resources directory into `.beads/memory/recall.ps1`. The plugin resources directory is located relative to this command file at:
```
../../resources/recall.ps1
```

If the source file does not exist, warn the user but continue setup. The recall script is optional and can be added later.

## Step 6: Update .gitignore

Read the project's `.gitignore` file (create it if it does not exist). Ensure the following entries are present, each on their own line. Only add lines that are missing:

```
.beads/
.mcp.json
```

Do not duplicate entries that already exist.

## Step 7: Create CLAUDE.md

First, auto-detect the project name using this priority order:
1. `name` field from `package.json` if it exists
2. `name` field from `pyproject.toml` (under `[project]`) if it exists
3. `name` from `Cargo.toml` (under `[package]`) if it exists
4. The name of a `.sln` file if one exists in the root
5. The current directory name as a fallback

Create or update `CLAUDE.md` in the project root with the following content (replace `{PROJECT_NAME}` with the detected name):

```markdown
# {PROJECT_NAME} - Agent Orchestration

## Workflow

This project uses beads-based orchestration. All task tracking goes through `bd`.

### Roles

- **Orchestrator** (you): Breaks work into tasks, assigns to supervisors, reviews results.
- **Supervisors**: Spawned via `Task` tool. Each supervisor owns a domain (e.g., backend, frontend, tests).
- **Workers**: Spawned by supervisors for leaf-level implementation tasks.

### Task Lifecycle

1. `bd add "task description"` — create a bead (returns ID)
2. `bd start <id>` — mark in-progress before spawning an agent
3. Agent does the work, commits if needed
4. `bd close <id>` — mark done (orchestrator verifies first)

### Commands

- `/setup-orchestration` — re-run project setup
- `bd ls` — list open beads
- `bd ls --all` — list all beads including closed
- `bd show <id>` — show bead details
- `bd sync --flush-only` — flush pending changes before session end

### Rules

- Always use `bd` for task tracking, never TodoWrite.
- `bd close <id1> <id2> ...` for batch closes.
- Do NOT use `bd edit` (opens $EDITOR, blocks agents).
- Always `bd sync --flush-only` before session end.
- Never close a ticket as "deferred" — if work is not done, leave it open.
```

If `CLAUDE.md` already exists, append the orchestration section under a clear heading rather than overwriting the entire file. Check if an "Agent Orchestration" section already exists to avoid duplication.

## Step 8: Run discovery

After setup is complete, inform the user that the project is ready. Suggest they describe their project's architecture so you can create appropriate supervisor definitions. Ask:

> Orchestration is set up. Would you like me to analyze the codebase and create supervisor agents for your project? I can detect your tech stack and suggest a supervisor layout (e.g., backend, frontend, tests, infra).

If the user agrees, scan the project structure to identify:
- Languages and frameworks in use
- Major directories/modules
- Test infrastructure
- Build/deploy configuration

Then propose a set of supervisors with clear domain boundaries.

## Completion

When all steps are done, summarize what was set up:
- beads initialized (or already existed)
- custom status configured
- memory directory created
- gitignore updated
- CLAUDE.md created/updated
- ready for supervisor creation
