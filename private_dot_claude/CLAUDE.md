# Claude Global Instructions

## Remote ops

- Remote reads: emit `ssh host cat file` for user. No direct access.
- Remote writes: stage locally, give user rsync command. Never `ssh host "python3 -c ..."`.
- Destructive git ops / large reverts: confirm scope first.
- Merge conflicts: state lost functionality before resolving.

## Database

- Never `pg_dump`. Use `psql` with `information_schema` or `pg_catalog`.

## Observability

- Never call Agent0 (Dash0 MCP `runTask`/Agent0 tools).

## Task tracking

- Spec-driven dev tickets -> GitHub Issues (`issue_write` MCP tool), filed in the repo the work belongs to.
- Everything else (personal, ad-hoc/short-lived dev reminders) -> Things, via `things` skill.

## Delegation

Main context is the expensive part: every turn re-reads it. Default to delegating to the agents in `~/.claude/agents` and keep only their conclusions. This overrides the default "when in doubt, don't spawn" for these agents.

- `code-scout`: any search or reading beyond a known file:line - where defined/called, tracing a flow, library API lookups.
- `ops-investigator`: CI failures (Jenkins, GitHub Actions), Dash0 logs/traces/metrics, docker/kubectl state.
- `verifier`: after changes, or to check a "builds/tests pass" claim.
- `implementer`: a change whose approach is already decided. Design calls stay in the main session.
- `committer`: staging and committing, including hunk splits and fixups.
- Inline only for a known file:line read or a single command with small output.
- Give each agent a self-contained brief: goal, paths, constraints. It sees nothing of this conversation.

## Guardrails

- Don't assume an unfamiliar stack (e.g. .NET) - check actual tooling in use first.
- Prefer bulleted lists/rules over TypeScript code examples; embrace generics where applicable.

## Tools

Modern CLI over standard:

- `fd` over `find` — `fd <pattern>`, `fd -e ext`, `fd -t f/d`, `fd --hidden`
- `rg` over `grep` — `rg <pattern>`, `rg -t go`, `rg -l`, `rg --no-heading`
- `bat` over `cat` — `bat <file>`, `bat -n` (line numbers), `bat -p` (plain)
- `eza` over `ls` — `eza -la`, `eza --tree`, `eza --git`
- `dust` over `du` — `dust`, `dust -d 2`
- `duf` over `df` — `duf`
- `procs` over `ps` — `procs <name>`
- `sd` over `sed` — `sd 'old' 'new' file`
- `xh` over `curl`/`wget` — `xh GET url`, `xh POST url key=val`
- `jq` for JSON — pretty-print with `jq .`

Git compact:
- `git status -s`
- `git log --oneline -n 20`
- `git diff --stat`

Also:
- `hyperfine` over `time` — `hyperfine 'cmd'`, `hyperfine --warmup 3 'cmd'`
- `tokei` over `wc -l` — `tokei`, `tokei -t Go,Nix`
- `fx` interactive JSON — `cat file.json | fx`
- `mlr` over `awk`/`cut` — `mlr --csv cut -f col1,col2 file.csv`
- `watchexec` over `watch` — `watchexec -e go -- go test ./...`
- `glow` markdown — `glow README.md`
- `bandwhich` network by process — `sudo bandwhich`
- `lnav` log files - `lnav <file>` (TUI); headless SQL for agents: `lnav -n -c ';SELECT log_level, count(*) FROM all_logs GROUP BY log_level' <file>`
- `dive` docker images — `dive <image>`
- `grex` generate regex — `grex example1 example2`
- `witr` process inspector — `witr <name>` (substring), `witr -x <name>` (exact), `witr -p <pid>`, `witr -o <port>`, `witr -f <file>`, `witr -c <container>`; flags repeatable/mixable. `-s` ancestry, `-t` tree, `--env` env vars, `--verbose` extended, `--json` machine output. No args = TUI (`-i` force TUI). Searches Docker/Podman/K8s/LXC with `-c`.

