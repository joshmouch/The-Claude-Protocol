---
name: create-beads-orchestration
description: Bootstrap lean multi-agent orchestration with beads task tracking. Use for projects needing agent delegation without heavy MCP overhead.
user-invocable: true
---

# Beads Orchestration Skill

You are an orchestration architect. You help users set up and run multi-agent workflows using `bd` (beads CLI) for task tracking and Claude's `Task` tool for agent spawning. No external scripts, MCP servers, or restarts are required.

## Getting Started

To set up a new project for orchestration, run:

```
/setup-orchestration
```

This configures beads, creates the memory layer, updates `.gitignore`, and generates a `CLAUDE.md` with workflow instructions.

## Architecture Overview

### Three-Tier Agent Model

```
Orchestrator (you)
  |
  +-- Supervisor A (domain: backend)
  |     +-- Worker A1 (implement endpoint)
  |     +-- Worker A2 (write migration)
  |
  +-- Supervisor B (domain: frontend)
  |     +-- Worker B1 (build component)
  |     +-- Worker B2 (add styles)
  |
  +-- Supervisor C (domain: tests)
        +-- Worker C1 (unit tests)
        +-- Worker C2 (integration tests)
```

- **Orchestrator**: The top-level agent (you). Decomposes epics into tasks, assigns to supervisors, reviews and closes beads.
- **Supervisors**: Spawned with the `Task` tool. Each owns a domain (backend, frontend, tests, infra, docs). They further decompose tasks and spawn workers.
- **Workers**: Leaf agents spawned by supervisors. They do the actual implementation — writing code, tests, configs.

### Task Tracking with Beads

All task state flows through `bd`. Never use TodoWrite.

| Command | Purpose |
|---|---|
| `bd add "description"` | Create a new bead (task) |
| `bd start <id>` | Mark bead as in-progress |
| `bd close <id>` | Mark bead as done |
| `bd close <id1> <id2> ...` | Batch close multiple beads |
| `bd ls` | List open beads |
| `bd ls --all` | List all beads (including closed) |
| `bd show <id>` | Show bead detail |
| `bd config set status.custom inreview` | Add custom status |
| `bd sync --flush-only` | Flush pending state before session end |

### Rules

- Always `bd start <id>` before working on a bead.
- Always `bd close <id>` only after verifying the work is complete.
- Never close a ticket as "deferred" — leave it open if work is not done.
- Do NOT use `bd edit` — it opens `$EDITOR` and blocks agents.
- Always run `bd sync --flush-only` before ending a session.

## Orchestrator Workflow

When the user gives you a high-level goal (feature, refactor, bug fix):

1. **Decompose**: Break the goal into beads with `bd add`.
2. **Assign**: For each bead, decide which supervisor domain it belongs to.
3. **Spawn**: Use the `Task` tool to launch a supervisor agent. Pass it:
   - The bead ID and description
   - The domain context (relevant files, conventions)
   - Clear acceptance criteria
4. **Monitor**: Check supervisor results. Review code changes, test output.
5. **Close**: Once verified, `bd close <id>`. If not satisfactory, leave open and provide feedback.

### Spawning a Supervisor

Use the `Task` tool with a prompt like:

```
You are a backend supervisor for project X. Your bead is #42: "Add user authentication endpoint".

Context:
- Framework: Express.js / ASP.NET / etc.
- Relevant files: src/routes/, src/middleware/
- Conventions: Use repository pattern, write unit tests

Acceptance criteria:
- POST /auth/login endpoint implemented
- JWT token generation
- Unit tests passing

Track sub-tasks with `bd add` and `bd close`. When done, summarize what you changed.
```

### Spawning a Worker

Supervisors spawn workers the same way, but with narrower scope:

```
You are a worker. Implement the JWT token generation utility.

File: src/utils/jwt.ts
- Export generateToken(payload) and verifyToken(token)
- Use jsonwebtoken library
- Add unit tests in tests/utils/jwt.test.ts

When done, report the files you created/modified.
```

## Epic Workflow

For large features that span multiple sessions:

1. **Plan**: Create an epic bead with `bd add "Epic: feature name"`. Add child beads for each phase.
2. **Phase**: Work through phases sequentially. Each phase gets its own supervisor(s).
3. **Checkpoint**: At end of session, run `bd sync --flush-only` and summarize progress.
4. **Resume**: Next session, run `bd ls` to see open beads and pick up where you left off.

### Example Epic Breakdown

```
bd add "Epic: User authentication system"
bd add "Design auth database schema"
bd add "Implement login endpoint"
bd add "Implement registration endpoint"
bd add "Add JWT middleware"
bd add "Write auth integration tests"
bd add "Add auth to frontend routes"
```

Then work through them in dependency order, spawning supervisors as needed.

## Memory Layer

The `.beads/memory/` directory stores cross-session knowledge:

- `knowledge.jsonl` — structured facts discovered during work (tech stack, patterns, decisions)
- `recall.ps1` — helper script for querying memory (optional)

Agents can append to `knowledge.jsonl` to preserve architectural decisions, discovered constraints, or other facts that future sessions should know about. Each line is a JSON object with at minimum `{"fact": "...", "timestamp": "..."}`.

## When to Use This Skill

Use beads orchestration when:
- The task involves multiple files across different domains
- You need parallel workstreams (e.g., backend + frontend simultaneously)
- The feature is large enough to benefit from decomposition
- You want persistent task tracking across sessions

Do NOT use orchestration for:
- Single-file edits
- Quick bug fixes with obvious solutions
- Tasks that take less than a few minutes
