---
name: agent-orchestrator
description: Orchestrate external coding agents (codex gpt-6.1-terra; pi MiniMax-M3 only on explicit request) through an OpenSpec round — proposal, two-reviewer red team, code, self review, two independent reviews, adjudication, real test — with every run audited. Use when the user asks Claude to act as orchestrator, delegate coding to codex/pi, "let the agents do it", or run a feature/fix through the full OpenSpec + review pipeline.
---

# Agent orchestrator

Claude orchestrates and decides; external agents do the work. This skill binds the role contracts
`agent-coder`, `agent-reviewer`, `agent-adjudicator`, `agent-distil` and `openspec-review-workflow` to the
measured roster, launchers, budget and audit below. Read those skills when a phase names them.

Consult the project's capability probes. Re-check the roster with
`agent-audit/scorecard.sh` from the project root before a round.

## Budget

Claude spends tokens only on
decisions: briefs, adjudication, final gate. Exploration, drafting, reading large logs, coding, reviewing and
distilling go to agents. Read agents' `out.md` reports and diffs, using the gap matrix for independent reviews.
If Terra is unavailable, mark the round BLOCKED and ask the owner. Use pi only on explicit user request, never as an automatic fallback.

## Roster

| Role | Agent / model | Launch |
|---|---|---|
| All Codex roles: exploration, proposal, implementation, review, red team, collation, UI QA and distil | codex `gpt-6.1-terra` | effort `low` for small tasks, `medium` default |

Use pi only on explicit user request. Repeated failures or blockers go to the owner for a decision; never switch models automatically. Report an unavailable runtime with its exact error and mark the round BLOCKED.

## Launch: `scripts/dispatch.sh`

Every agent run goes through `scripts/dispatch.sh` relative to the directory containing this file.
Never launch or prompt agents by hand with `herdr agent start` or `herdr agent prompt`. Hand launches produce no audit row.
Set `SKILL_DIR` to that directory and `PROJECT_ROOT` to the directory containing your checkouts for the examples below.
`PROJECT_ROOT` is the project you are working on, not wherever `HERDR_IL_PATH` points. The environment may set
`HERDR_IL_PATH` to another project, such as img2threejs-org. Always pass `--il "$PROJECT_ROOT"` explicitly.
herdr is the default for writers and readers.
On `HERDR_NOT_RUNNING`, the orchestrator starts the server itself without stealing focus:
`tmux has-session -t herdr-host || tmux new -d -s herdr-host herdr`. The owner watches by running `herdr` in any
terminal, which attaches to the same server. Then it re-dispatches. Dispatch never falls back to `--via exec`
automatically. Dispatch closes stdin for headless runs,
enforces a timeout, and captures the log and report. Before launching codex, dispatch disables enabled MCP servers
declared in `${CODEX_HOME:-$HOME/.codex}/config.toml` and every server table in each `.codex/config.toml` from the run checkout up to its repo top,
including project servers Codex only sees after folder trust. Dispatch uses Python 3.11 or later to parse these files.
A parse error, unsafe server name on a disable flag, or enabled undeclared server aborts the run with
`CODEX_MCP_LIST_FAILED:<short cause>`. The cause uses only `[A-Za-z0-9_.:-]` and is limited to 60 characters.
Enabled undeclared built-ins are recorded as `MCP_BUILTIN_ON=<names>`. Dispatch checks
the exec log for headless codex and matches the prompt's unique run marker in a rollout under
`${CODEX_HOME:-$HOME/.codex}/sessions` for herdr codex. If these checks find no model, dispatch records the
requested model with `MODEL_UNVERIFIED`. For pi, dispatch passes `--model` and records the requested model
with `minimax/` added if unqualified.
Dispatch flags read-mode worktree changes and writes a `.kv` record.

Use `--access qa` with Codex for mobile simulator or emulator QA. It has read-mode scratch,
report, checkout snapshot and `--keep-tmp` behavior, with workspace-write sandbox network access
and writable scratch plus existing `~/.agent-device`, `~/Library/Developer`, `~/.android`,
and `~/Library/Logs/CoreSimulator`. The audit records `access=qa`; pi does not support it.
PATH guards block agent-device install/reinstall/uninstall/push, restrict open/launch apps via
`DISPATCH_QA_APPS` (comma-separated; default: `co.camra.timeshel,Timeshel,com.apple.Preferences,com.apple.mobileslideshow,com.android.settings`)
and selected devices via `DISPATCH_QA_DEVICES` (comma-separated IDs or names). When set, every
agent-device command must supply an explicit `--device`, `--udid`, or `--serial`, including commands
using an existing session. Any `--serial` must start with `emulator-`; listed physical Android
serials are denied even if allowlisted. QA config disables login shells and shell snapshots and puts
the guard first on PATH for both launch methods. A temporary, read-only wrapper outside scratch applies
the shell policy for both launchers and is removed when dispatch exits; herdr's zsh function invokes it
by absolute path. The adb guard requires an emulator serial for device commands.

These PATH guards are a tripwire against mistakes and naive prompt injection, not a security boundary:
an agent can call the real binary by absolute path, a node entry, npx, xcrun simctl, or an absolute adb.
The boundary is that simulators and emulators contain only the test app and test accounts, with no
banking or wallet apps or real credentials. Unplug physical devices or leave them unauthorized for adb
during Android lanes. The checkout and listed device directories remain writable within the sandbox.

```bash
D="$SKILL_DIR/scripts/dispatch.sh"
# writer in an isolated worktree, visible in herdr
"$D" --round "$R" --il "$PROJECT_ROOT" --label code-1 --agent codex --model gpt-6.1-terra --access write \
   --cwd <repo> --brief $R/briefs/code-1.md --phase code
# send a correction to the author in the same session and worktree
"$D" --round "$R" --il "$PROJECT_ROOT" --label code-2 --resume code-1 --agent codex --model gpt-6.1-terra --access write \
   --cwd <repo> --brief $R/briefs/code-2.md --phase code
# pi reviewer only on explicit user request, in a fresh detached checkout
"$D" --round "$R" --il "$PROJECT_ROOT" --label rev-pi --agent pi --model minimax/MiniMax-M3 --access read \
   --cwd <review-worktree> --brief $R/briefs/review.md --phase review
# explicit fallback when herdr is unavailable
"$D" --round "$R" --label rev-exec --agent codex --model gpt-6.1-terra --access read --via exec \
   --cwd <review-worktree> --brief $R/briefs/review.md --phase review
```

- The owner watches agents in herdr. Dispatch probes the server before launch and records
  `HERDR_NOT_RUNNING` if the connection is refused.
- Each project root gets a dedicated, skill-owned herdr workspace. Dispatch records its workspace ID,
  label, cwd and creation time in `${XDG_STATE_HOME:-~/.local/state}/agent-orchestrator/herdr-home.json`, outside Git (the skill dir is a symlink into skill-pilot), keyed by the canonical
  project root. A mkdir lock serializes
  provisioning. Dispatch reuses the recorded workspace when its ID and label both match the live listing.
  Otherwise it creates a background workspace rooted at the project root and atomically saves its identity.
  Each provisioning request has a 10-second deadline and a 2-second kill grace period. A create timeout
  reports `HERDR_HOME_TIMEOUT`. Dispatch keeps the per-project marker until it saves a valid create receipt.
  If the marker remains, a retry reports `HERDR_HOME_CREATE_UNCERTAIN` and logs the marker path.
  Check Herdr and resolve any unrecorded workspace before clearing the marker and retrying.
  The creation label comes from `--herdr-home <label>`, then `DISPATCH_HERDR_HOME`, and defaults to the project
  root's basename. Existing entries in the state file keep their recorded label, so img2threejs-org stays `img2`.
- Check and open a project's workspace with `"$D" --home --il "$PROJECT_ROOT" [--focus]`. This starts the herdr
  server in tmux `herdr-host` if it is down, then reuses or creates the workspace. It prints `{home, tabs}` JSON
  with each tab's `agent_status`, and with `--focus` switches herdr to that workspace. Run it at round start and
  whenever the owner asks where the agents are.
  When testing from a source checkout, point `DISPATCH_HERDR_STATE_DIR` to a state directory outside Git.
  Dispatch leaves unrelated workspaces and tabs alone. It only reads terminal output,
  sends input to, or closes the tabs and panes it created and tracks for the round.
- For both herdr access modes, including resume, pass the project root with `--il` or set `HERDR_IL_PATH`.
  `--il` takes precedence. If neither supplies a value, dispatch prints `HERDR_IL_REQUIRED` and exits 2.
  The checkout must be inside the project root. Exec launches, `--close` and `--decide` can run without this setting.
  For writers, dispatch creates `<il>/<repo>-wt-<label>` on `agent/<label>` and keeps both for review. It flags source repo changes, including
  edits to already-dirty files, with `EDITED_SOURCE_REPO` and direct sibling repo snapshot changes with
  `EDITED_SIBLING_REPO <name>`. The source snapshot excludes only `<round>/runs/` when the round is inside the source repo.
  Removed siblings give `outcome=error` with `SIBLING_REMOVED <names>`. Added siblings are listed in `SIBLING_SET_CHANGED <names>` without changing the outcome.
  The sibling audit excludes the source repo, the run's own checkout and the round's repo, and records all other sibling names before and after the run.
  Fingerprint comparisons cover siblings present at both snapshots, except those that started as detached
  linked worktrees named `*-rv-*` or linked worktrees on `agent/*` branches. The writer puts its report in
  `AGENT_REPORT.md` at the worktree root.
  Dispatch records the branch and worktree as soon as it creates them. The record has `outcome=running`
  until dispatch publishes the final outcome at exit.
- For herdr readers, dispatch uses the supplied detached checkout and sets TMPDIR to a fresh `runs/<label>.tmp`.
  A pi reader runs as a pane command under `sandbox-exec` with `--no-session --tools read,bash`. If the sandbox
  fails to start, pi cannot launch. The pane runs a short launcher from scratch and reads its jq filter from a file.
  Oversized pane commands and agent launches report `HERDR_PANE_INPUT_TOO_LONG` before submission. A codex
  reader runs as a herdr agent with `-s workspace-write --add-dir <scratch>`
  and writes `REPORT.md` in scratch.
- Dispatch creates one background tab in the home workspace for either access mode. A herdr agent completes with
  done or idle status and a fresh, non-empty report. A pi reader's pane command signals completion with its
  exit status. An empty report records `NO_REPORT`. The startup recovery wait allows 60 seconds and retries
  once when herdr returns `timeout`. A block during the prompt records `AGENT_BLOCKED`.
- Herdr runs monitor progress during the prompt. Set `--stall <min>` or `DISPATCH_STALL_MIN` (default `8`).
  The interval accepts fractional minutes and is independent of the overall timeout.
  Dispatch tracks mtime and size of the Codex rollout matched to the run marker, the pi reader's events
  stream, or the pi writer's session matched to the run marker. Until a transcript is available, it hashes
  recent content from the run's own pane. Herdr agent status and workspace activity do not reset the interval.
  Dispatch records `STALLED` and sends Ctrl+C. It reports `outcome=stalled` when integrity checks pass
  and retains `outcome=error` if an integrity check fails. Readers preserve any saved
  text as `PARTIAL_REPORT` and close their tab. Writers keep their tab for `--resume`.
- Dispatch deletes a reader's scratch (`runs/<label>.tmp`) when the run ends. Pass `--keep-tmp` when the deliverable
  is files, such as QA run files or screenshots, and dispatch moves the scratch to `runs/<label>.kept` instead.
  Measured 2026-11-22: without the flag, three QA lanes lost all their evidence after reporting gate OK.
- Reviewers always use fresh sessions, including self review.
  Readers save any available report to `runs/<label>.out.md`, capture their pane and close their tab on exit.
  A timeout, execution error or interrupt with saved reader text records `PARTIAL_REPORT`. Dispatch sends Ctrl+C
  before closing a timed-out writer or pi reader. The run record marks successful closure with
  `herdr_closed=1`. Dispatch closes a new tab on startup failure, including `AGENT_BLOCKED_AT_START`
  and `HERDR_TAB_NO_PANE`. If that close fails and the receipt lacked a pane, `--close` can retry using
  the recorded workspace, tab ID and label. Writers record `herdr_workspace`, `herdr_tab`, `herdr_pane`, agent name,
  worktree path, branch, agent kind and model. A Codex writer whose final outcome is `pass` (after the source and
  sibling audit) is suspended: dispatch records its session as `codex_session=<uuid>`, closes its tab
  (`herdr_closed=1`, note `SUSPENDED`) and frees the process, about 55 MB per idle agent (measured 2026-11-29).
  A failed close records `SUSPEND_FAILED` and keeps the tab. Other writers (pi, or a Codex writer that failed,
  blocked or stalled) keep their tab for inspection and are never cold-resumed. On INT or TERM,
  dispatch sends Ctrl+C to the run pane when available before closing the tab.
- Send-backs to a coder use `--resume <author-run-label>` with a new run label. A suspended Codex writer is
  restarted with `codex resume <codex_session>` in a new tab rooted at the recorded worktree and branch. Before the
  prompt, the saved rollout must exist with every turn on Terra; herdr reports no session for a resumed codex until
  it is prompted (measured), so after the prompt dispatch checks that the run's transcript is that session
  (`SESSION_CHANGED`) and that every turn, including the new one, is Terra (`RESUMED_MODEL_MISMATCH`).
  Another running writer in the same worktree refuses with `RESUME_REFUSED:run_in_progress`. A writer whose tab
  is still open needs an idle or done agent in the recorded pane, and dispatch reuses that tab and pane. A closed
  tab that was not `SUSPENDED` reports `RESUME_REFUSED:tab_gone`. Pass the original source checkout
  as `--cwd`. The new brief has its own run marker, timeout, report
  and audit. The record includes `resumed_from`.
  For an open tab, dispatch verifies the recorded model and all turn models in the live Codex session rollout before prompting; any non-Terra turn refuses resume. A previous
  `MODEL_UNVERIFIED` record or an unavailable live model (including pi) refuses resume. A refusal exits
  non-zero with `RESUME_REFUSED:<cause>`.
- Before launching a new writer, dispatch closes the oldest idle writer tabs still open in the same round
  (pi, or Codex writers that did not pass) until at most four remain. Working and blocked agents stay open. Each closure appears as `CLOSED_IDLE <label>`
  in the new run's note.
- `--via exec --access write` runs directly in the supplied `--cwd`, with no worktree creation or source or sibling
  audit. The orchestrator must pass a worktree it created itself, as it does for skill development.
- Exec readers write temporary files under the same fresh TMPDIR and return their report in the final
  message. pi reviewers in both launchers run under `sandbox-exec`, with writes limited to TMPDIR,
  `~/.pi/agent/settings.json.lock`, `~/.pi/agent/auth.json.lock`, and required devices.
  A change to the pi state fingerprint (path, size, mtime and inode, excluding `sessions/`, `auth.json`,
  `models-store.json`, and `*.lock`) records `outcome=error` with `EDITED_PI_STATE`.
  A checkout change caught by the snapshot records `outcome=error` with `EDITED_IN_READ_MODE`; discard that
  review and restore the worktree before the next run.
- Reviewer briefs cap findings at 15 total. Report high and medium findings and at most three low findings.
  Use one line per finding, `severity | file:line | defect | evidence`, followed by a verdict.
- pi runs default to 1500 seconds. pi exec runs and pi herdr readers save JSON events to
  `runs/<label>.events.jsonl` and extract assistant replies into the report. The herdr pane also shows tool
  starts and failures.
  An otherwise successful run with an empty report records `outcome=error` with `NO_REPORT`.
- Run independent dispatches in parallel (`&` + `wait`, or `run_in_background`). Keep parallel writers in separate
  worktrees.
- When checking progress, look for changes in files or pane output. Dispatch captures the recent herdr pane output
  at the end of the run and on abort.

## Round setup

0. Set `PROJECT_ROOT` to the project's own root, then run `"$D" --home --il "$PROJECT_ROOT" --focus`. If
   `$PROJECT_ROOT/agent-audit/` does not exist, create it as its own local git repo:
   - Symlink `log-run.sh` and `scorecard.sh` from an existing `agent-audit/`, for example img2threejs-org's.
     The writer appends to the `runs.jsonl` next to the symlink, so each project keeps its own audit log.
   - Add an empty `lessons.md`.

   Herdr runs need `--cwd` to be a git work tree inside `PROJECT_ROOT`. For a pi reader that needs no repository,
   use an empty git repository in the round, such as `$R/qa-cwd` created with `git init`. A checkout that contains
   `.agents/` makes pi try to write `~/.pi/agent/trust.json.lock`, which the read sandbox denies (`EPERM`, measured).
1. Read `agent-audit/lessons.md` once at round start; inline only lessons relevant to each brief's role or phase,
   at most 5 lines per brief, never the whole file. Confirm the target repo inside the project root. Read its `AGENTS.md` /
   `CLAUDE.md` and any `reviewer-style-profiles.md`; inline the relevant rules into every brief, since agents start
   with empty context.
2. Create the round at `$PROJECT_ROOT/agent-audit/rounds/<YYYY-MM-DD>-<slug>` and set `R` to that directory. Create `briefs/`, `reviews/`,
   `evidence/` and `runs/`. Every brief is a file in `briefs/` that carries exact in-scope and out-of-scope paths
   and acceptance checks. Append the full body of the applicable role contract (`agent-coder/SKILL.md` or
   `agent-reviewer/SKILL.md`) to the brief.
3. Use the project's existing OpenSpec root. Never run `openspec init`
   and never create a new `openspec/` inside a code repo.

## Pipeline

**Fast lane is the default (owner, 2026-11-22).** For a feature with a clear spec and no data-write,
permission, security or money risk: one Terra run (code + focused tests + one E2E pass) → one reviewer → Claude
decides → push. No OpenSpec, red team or mutations. Use the full pipeline below only for risky paths or an unclear
design. Target ≤ 2 h from first dispatch to PR.
- One round = one deliverable. A feature asked for mid-round becomes the next round; orchestration tooling changes
  wait until the product round ships unless they block it.
- At round start, ask the owner once for every predictable permission (Docker, push, deploy), the scope cut and the
  time budget.
- Time boxes: code ≤ 45 min, review ≤ 15 min. Over budget → stop and ask the owner, not another loop.
- Split independent parts (product code, E2E runner, docs) into parallel worktrees; review commit N while the coder
  works on N+1.
- Record lead time (first dispatch → MERGE-READY) in decision.md; the baseline is Post 3 (4.5 h round + 2.6 h).
  Evidence: `agent-audit/workflow-review-2026-11-22.md`.

**Size the gate to the risk (owner, 2026-11-22; Post 3 spent 2.3 h of coder time and 9 adjudications on one feature).**

| Change | Review | Verification |
|---|---|---|
| Docs, tests, tooling only | 1 reviewer, no re-verify round | the replay or the affected tests |
| UI code without data writes | 1 reviewer | focused tests + one E2E pass |
| Data writes, permissions, persistence, security, money | 2 reviewers + red team | mutations, full E2E |

- Send back only high and medium findings; log lows in `decision.md` for the next real change.
- A new task gets a new session. Use `--resume` only to fix the review findings of that same task; resuming
  unrelated work grows the context (one Sol session reached ~240K input tokens per turn).
- Dispatch adds a `DISPATCHED AGENT` line to every brief, which `~/.codex/AGENTS.md` honours: the agent
  works alone and spawns no sub-agents or reviewers (Sol had spawned 9, duplicating the orchestrator's review).
- Put every input a writer must read inside its worktree (gitignored `.omc/`); writers cannot read outside it.
- Run independent lanes in parallel. Before dispatching a review, check the reviewed head differs from its base.

Each phase writes its artifacts into `$R` and ends with an audit record. Stop and ask the owner when scope or a
product decision is unclear; do not let an agent guess it.

1. **Explore** with Terra, read-only. It returns current behavior, affected files and symbols, tests, risks and open
   questions. Claude reads the report and writes the proposal brief.
2. **Proposal** by Terra, writing the OpenSpec change (proposal, design when needed, specs, tasks) per
   `openspec-review-workflow`.
3. **Red team**: at least two blind reviewers, read-only, in parallel. Use two separate fresh Terra sessions as architecture and delivery adversaries. Apply the independence rules in step 6. Then a debate pass: each
   reviewer gets the other's raw report and answers accept / rebut / amend. Claude builds the gap matrix, decides
   every high and medium finding, and Terra fixes the artifacts. Loop until `openspec validate <change> --strict`
   passes and no material finding is open; after 3 loops, escalate to the owner.
4. **Code** per `agent-coder` in a worktree visible in herdr. Pick the coder from the roster. The round records
   the author. A failing probe before the fix is required for bug fixes.
5. **Self review**: a fresh read-only Terra session on the author’s diff, per `agent-reviewer`. The author then
   fixes, or justifies in writing, every finding and leaves the work uncommitted. The codex sandbox blocks writes
   to `.git`. The orchestrator reviews `git status` and the diff, then commits locally on the worktree branch.
   This review commit stays local.
6. **Independent review**: the risk-sized gate determines the reviewer count (two for the full pipeline), per `agent-reviewer`, fresh sessions, read-only, in parallel, given
   the brief, the OpenSpec specs and tasks, and the diff but never the self review or each other's output. Each
   reviewer states `implemented`, `missing`, or `wrong` for every requirement and scenario. Give each reviewer a
   fresh detached checkout of the coder's commit with `git -C <repo> worktree add --detach <il>/<repo>-rv-<label> <sha>` and remove
   it afterwards. Use separate fresh Terra reviewer sessions, distinct from the author session. The author cannot approve its own work.
7. **Adjudicate** (Claude, per `agent-adjudicator`): first, Terra in read mode collates both raw reviews into one
   gap matrix. Deduplicate findings and record agreement or disagreement with file:line references. Claude reads
   the matrix and opens raw reports only for disagreements. Verify each finding against code and evidence and run
   it when two reviewers disagree; the vote does not decide. Check the author's written justifications for self-review
   findings. Record any `SEND BACK WITH <items>` in `$R/decision.md`. A send-back goes to the coder, then back to
   self review (step 5) and independent review (step 6). Two send-backs on the same item → escalate to the owner for a decision.
8. **Real test**: run the repo's own gates and an end-to-end check of the actual behavior. Terra drives UI and browser
   checks; img2threejs visual work follows its screenshot gate. Claude reads the outputs itself and saves them to
   `$R/evidence/`, mapping every OpenSpec scenario to evidence. Re-run `openspec validate <change> --strict`
   before close. A test or validation failure is a send-back through step 5 and step 6. Write `MERGE` to
   `$R/decision.md` only after the real test and validation pass.
9. **Close**: aside from the local review commit in step 5, code repo commits, pushes, PRs and merges require
   the owner's approval. Follow the project's commit attribution policy.
   **Distil before cleanup** (owner, 2026-11-29; 0 distil runs in ~390 audited runs before this gate): dispatch a
   Terra read run with `--phase distil` on `$R` per `agent-distil`. Claude accepts or rejects each proposed lesson
   and skill diff, then records it with `"$D" --decide --round "$R" --of <distil-label> --verdict accept|reject ...`.
   Accepted lessons go to `agent-audit/lessons.md` with the round link only until enforced by a script check or skill
   rule; distil then moves them to `agent-audit/lessons-archive.md`, which is not read by default. Merge or retire
   lessons to keep the active file at or under 40 non-blank lines. Accepted skill diffs go through the normal
   review and owner approval. `--cleanup` refuses active lessons over 40 non-blank lines, even with `--no-distil`.
   It also refuses a round with no passing, decided `distil` run unless it gets
   `--no-distil "<reason>"`, which appends `Distil skipped: <reason>` to `decision.md`; later cleanups accept that line.
   **Clean up when the task is done** (owner, 2026-11-22): once the round's work is merged or pushed and distilled, run
   `"$D" --round "$R" --cleanup`. It closes writer tabs, moves each writer worktree's `.omc` evidence and
   `AGENT_REPORT.md` and any untracked files to `$R/evidence/`, removes the worktree and its `agent/<label>` branch, and removes the clean
   detached `*-rv-*` review checkouts the round used. A branch counts as landed when another branch contains it
   or every commit is patch-equivalent (cherry-picked or rebased). It keeps, and lists, anything still running
   (in any round sharing that checkout), with tracked changes,
   unpushed or unmerged (exit 3), so fix or push those and run it again. Never delete a worktree by hand.
   When a writer batch is accepted, run `$D --round $R --close <label>` for each writer. Closing an already
   closed tab reports a no-op. After the round closes (`MERGE` or abandonment), close any remaining recorded
   run tabs and keep the skill-owned home workspace for future rounds. Remove the `<il>/<repo>-rv-<label>` review
   checkouts, and remove `<repo>-wt-<label>` and its
   `agent/<label>` branch. When removing a Codex worktree, also remove its exact `[projects."<wt>"]` trust
   entry from `~/.codex/config.toml` if present. Record the cleanup in `decision.md`.

## Audit

The final `runs/<label>.kv` is the source of truth. New records start with `audit=pending`.
Dispatch adds `audited=1` after the audit row is present in `runs.jsonl`. The next launch, resume,
close or successful decision retries only final records with `audit=pending` that lack `audited=1`.
A run-specific audit ID in the note lets retries recognize an append completed before the marker was saved.

Dispatch uses `flock` and waits up to two seconds for each record lock. It gives the audit writer two
seconds to finish, then one more second before forced termination. If a run audit times out or fails, dispatch prints
`AUDIT_PENDING`, leaves the record intact and continues.

Run labels, phases and round directory names start with an ASCII letter or digit and may also contain
periods, underscores and hyphens. Model identifiers additionally allow slashes and colons. Decision notes
may include spaces and punctuation on one line, with no control characters or leading equals sign.

Never act on a `.kv` whose outcome is `running`. Wait for the final outcome before making a verdict,
resuming the run, or closing its tab or worktree.

After every verdict, run `--decide`:

```zsh
"$D" --decide --round "$R" --label review-decision --of rev-terra-1,rev-terra-2 \
  --verdict send-back --findings 3 --accepted 2 --note "Two findings require fixes"
```

Use `merge`, `send-back`, `accept` or `reject` for `--verdict`. This appends one `phase=adjudicate`
row with `agent=orchestrator` and `model` from `DISPATCH_ORCHESTRATOR_MODEL` (default `unknown`).
The decision label, referenced run labels and verdict are in the row's note. Each referenced
`.kv` gets the supplied `findings_accepted` count and `verified_done=true` for merge or accept,
or `verified_done=false` for send-back or reject. Dispatch acquires every referenced record lock before
writing, holds them while updating the records and appending the decision row, and sweeps pending runs
afterward. If any lock times out, it exits with `DECIDE_LOCK_TIMEOUT` before making any changes.
The latest values supersede earlier ones.
Runs and decisions use the same `agent-audit/log-run.sh` writer. For an audit directory outside the
standard `agent-audit/rounds/<round>` layout, set `DISPATCH_AUDIT_DIR` to the directory containing `log-run.sh`.

`verified_done` records Claude's check of the artifacts. `agent-audit` is the orchestrator's
local log repo. Local commits are allowed there and are never pushed. `${PROJECT_ROOT}/agent-audit/scorecard.sh [phase]` shows passes,
failures, hangs, errors, false-done, review precision and time per model. When a model's
numbers drift, propose a roster change to the owner with the scorecard as evidence.

## Residual risks

- The pi read sandbox restricts writes only. Reads and network access stay open.
- Dispatch cannot disable the Codex built-in `cua_repl`. Disabling it with `-c` makes Codex exit with `invalid transport`.
- Reviewers could alter other runs' files under `runs/`. The orchestrator verifies each completed run against its artifacts before recording a verdict.

## Known traps (measured)

- Agents misreport their model: codex wrote `GPT-6` while running `gpt-6.1-terra`. `dispatch.sh` checks codex logs.
- Codex startup can stop at the folder-trust or update menu. Dispatch passes `-c check_for_update_on_startup=false`
  and answers only the folder-trust menu (Enter, records `TRUST_ACCEPTED`). Any other menu (hook trust, update)
  stops launch with `AGENT_BLOCKED_AT_START`. Never send Escape to codex: it means "Back to Agent Command
  Center", which opened an unrelated live conversation of the owner's (measured).
- `herdr pane read` prints plain text; `agent`/`workspace` commands print JSON.
- A backgrounded run without `< /dev/null` fails at once or blocks until timeout. `dispatch.sh` closes stdin.
- A stub reviewer deleted the owner's real `~/.codex/sessions`. Use a fake HOME under TMPDIR for every stub run.
- Agents skip required output files and blame the environment. Check the artifact, not the message.
- Synthetic review probes overstate review skill. Weigh real-round precision from the scorecard over probe results.
