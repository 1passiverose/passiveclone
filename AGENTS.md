# AGENTS.md — passiveclone working guide

This file records the project's layout, conventions, gate rules and release
workflow so future agents can make changes in the same style without
rediscovering them from the README.

## Project layout and tracking

- `passiveclone.sh` — the single standalone Bash script users download and run.
- `README.md` — the full contract, documentation, changelog and historical record.
- `AGENTS.md` — this working guide.
- `.gitignore` — an allowlist that hides everything except the tracked files.
- A checkout also contains `.git`; no other files are tracked.

The `.gitignore` allowlist is deliberate:

```gitignore
/*
!/passiveclone.sh
!/README.md
!/AGENTS.md
!/.gitignore
```

To add another tracked file, add its `!/name` line to `.gitignore` and update
the Development section of `README.md`. Do not use `git add -A` or blanket
`git add .`; stage explicit pathspecs only. `passiveclone-gate.sh` is not
committed — it is a planned enhancement, and any gate harness used now lives
outside the repository (for example under `/tmp`).

No personal identifiers, accounts, personal home directories or machine-specific
paths belong in tracked files.

## Script rules (`passiveclone.sh`)

- Standalone Bash 4+ script, `set -euo pipefail`; it reads nothing from its own
  directory and writes nothing beside itself.
- No code comments except the shebang. The verbose logging is the documentation.
- No version constant or `--version` flag. Versions live in git tags and the
  README changelog.
- Match the existing flat layout: function definitions start at column 0 as
  `name(){`, and function bodies have no leading indentation.
- Functions are called so their exit status can be captured (`fn || v=$?`), not
  via `v=$(fn)`, unless a subshell is intentionally read-only and its state is
  not needed.
- Keep commands and features fail closed: unreadable inventory is `-1`/UNKNOWN,
  never 0; an empty variable in a guard means "unknown, refuse"; a prefix test
  is not a containment check (walk components and refuse `.`/`..`/empty).
- Never lie in labels or verdicts: skipped is SKIPPED, cached is CACHED
  VERIFICATION, environment failure is ENV-FAIL and is worded in one place.
  A label is a promise; if a menu says "saved", it must already be saved or name
  when it will be.
- Save preferences, never decisions. A preference is safe to reuse; consent or a
  destructive action must be taken again. No auto-delete except the explicit
  exceptions documented in the README (user-elected husk delete, stale-binary
  re-materialization, and cleanup of temporary/partial files from a failed
  write or re-smudge).
- Prompts are numbered; `q` always means quit; every submenu offers `[0]` back to
  its real caller. Option lists are vertical and groups are separated by a
  literal `---` line. Emoji never appear inside table cells.
- New menu entries are appended, never inserted; renumbering invalidates `[n]`
  hints elsewhere. One key does one action.
- Two save timings: preferences save when chosen; validated routing paths save
  only at `[Enter]` on directory screens. `finalize_routing` is the single
  apply-and-write point and the only caller of `write_config` (the static gate
  expects `write_config` exactly twice: definition plus one call site). A
  preference save never writes routing, and routing lines are copied verbatim.
- Verdicts and exit codes are part of the contract: 0 clean, 1 BAD/PARTIAL/
  ENV-FAIL, 2 UNKNOWN/NETWORK-SKIP/NOT-ATTEMPTED, 3 environment/usage, 130
  interrupt. A quit carries the accumulated batch verdict.
- New helper functions must be defined once, at column 0, and added to the
  key-function list in README Development. Update the function count everywhere
  in the README and gate expectations when the count changes.
- The file ends at `fi` with no trailing newline. Keep it that way.

### Summary report contract

- Header/top: run id, note, metadata block (`build:` through
  `run-option defaults:`, including optional unsaved-routing line, started,
  ended, runtime duration, settings, after_batch, clone_mode,
  verification_cache), optional `POINTER PROOF ONLY` warning, full pre-flight
  report, full ITEMS list.
- `runtime duration:` immediately follows `ended:`. Format is shortened with no
  commas and all four fields: `<n>d <n>h <n>m <n>s` (for example
  `3d 6h 4m 38s`). Compute it once from the captured start/end epochs and clamp
  negative clock adjustments to zero. `format_runtime` owns this formatting.
- Capture the end stamp, runtime and metadata block once and reuse that exact
  metadata text at the top and bottom; do not recompute timestamps separately
  for the two copies.
- Bottom recap order:
  1. `Dead, broken, or refused links (comment them out yourself; passiveclone
     never edits your lists):` followed by the existing `line N: URL` entries.
  2. `PRE-FLIGHT REPORT:` with the same `LINE  VERDICT  REASON  URL` header and
     only non-OK rows (no OK rows).
  3. `ITEMS (STATUS / ACTION / CATEGORY / URL / COMMITS / SIZE / PATH):` with
     every non-OK item block copied from above, including path, reason,
     `SKIPPED, NOT VERIFIED` and `CACHED VERIFICATION` lines; OK items and
     expanded creators are omitted.
  4. `TOTALS:` including all eight counters, then `EXIT CODE:`.
  5. Exact duplicated metadata block (`build:` through `run-option defaults:`).
  6. Existing `log:` and `summary:` paths.
- The top keeps its full pre-flight and ITEMS blocks; only `TOTALS:` and
  `EXIT CODE:` move down. All URL fields still pass `redact_one`.
- Summary output is mirrored to every log destination; batch 2+ gets its own
  `-batchN` summary filename.

## Documentation rules (`README.md`)

- Start with the single `# passiveclone` heading. Anchored section markers use
  `<a id="name"></a>`; never use spaced anchors.
- Keep Table of contents, Changelog jump list, current-release paragraph,
  Versioning, Feature table, gate-harness notes, Development measurements and
  changelog in sync with every release.
- Table rows stay on single lines. Do not introduce real `<strong>` tags.
  Fenced blocks must keep an even number of fences.
- Changelog lives between `<!-- CHANGELOG:BEGIN -->` and
  `<!-- CHANGELOG:END -->`. Each version has an anchor and heading of the form
  `### vX.Y.Z — YYYY-MM-DD · summary`, and sections such as Added, Changed,
  Kept, Docs, Gate, Measured from the assembled copy, Status.
- Historical changelog entries are preserved as shipped. If a later version
  corrects one, append a correction note in the newer entry rather than
  silently rewriting history.
- Pin measured facts, never guesses: sha256, bytes, lines and function count
  must be measured from the final script before publication and recorded in
  both the changelog entry and Development. Keep older versions as historical
  base hashes.
- Update the README structure gate expectations with each new version anchor
  and changelog count. Keep the line count growing rather than shrinking.
- Summary documentation must match the script exactly: header fields, runtime
  format, bottom recap order, non-OK-only filters and the reworded dead-link
  heading.

## Gate checklist

Run the automatable checks against the final bytes before tagging:

```bash
bash -n passiveclone.sh                              # silent
grep -c '#!/usr/bin/env bash' passiveclone.sh        # 1 (anywhere)
grep -c 'main "\$@"' passiveclone.sh                 # 1
grep -c 'fi#!' passiveclone.sh                       # 0
grep -c 'set -x' passiveclone.sh                     # 0
grep -c 'write_config' passiveclone.sh               # 2
grep -c 'kind=\$url_kind' passiveclone.sh            # 0
grep -c 'type=\$url_kind' passiveclone.sh            # 2
grep -c 'auth_url_for_host' passiveclone.sh          # 0
grep -c 'local root=\$1 fd=' passiveclone.sh         # 0
grep -c '^format_runtime(){' passiveclone.sh          # 1 (v0.2.4+)
grep -cE '^[A-Za-z_][A-Za-z0-9_]*\(\)\{' passiveclone.sh
grep -oE '^[A-Za-z_][A-Za-z0-9_]*\(\)\{' passiveclone.sh | sort | uniq -d   # empty
tail -c 3 passiveclone.sh                            # fi, no trailing newline
```

README structure gate:

```bash
grep -c '^# passiveclone$' README.md                 # 1
grep -c '^<!-- CHANGELOG:BEGIN -->$' README.md       # 1
grep -c '^<!-- CHANGELOG:END -->$' README.md         # 1
grep -c '^<a id="v024"></a>$' README.md              # 1
grep -c '^<a id="v023"></a>$' README.md              # 1
grep -c '^<a id="v022"></a>$' README.md              # 1
grep -c '^<a id="v021"></a>$' README.md              # 1
grep -c '^### v0\.' README.md                        # 19 with v0.2.4
grep -c '^```' README.md                             # even
```

- Add targeted regression cells for every change; use a scratch harness outside
  the repository (not a tracked file). For summary changes, exercise
  `format_runtime` (zero, seconds, minutes, hours, days, rollover) and
  `write_report` with all statuses: runtime placement, top preservation,
  filtered bottom pre-flight, non-OK-only bottom ITEMS (path/reason/skipped/
  cached), totals/exit-code ordering, exact metadata duplication and the
  reworded dead-link heading.
- Re-verify the final assembled file after editing; update README/changelog
  measurements if script bytes change. Confirm table rows, anchors and fences
  still pass.
- Do not tag until the gate passes.

## Release workflow

1. Make the script/docs changes and keep the scope honest; do not silently
   remove unrelated behavior.
2. Run the static and targeted gates, then measure the final script:
   `sha256sum`, `wc -c`, `wc -l`, function count.
3. Update README changelog, measurements, gate notes, version anchors and jump
   lists with the measured values.
4. Stage explicit paths only (for example
   `git add -- passiveclone.sh README.md AGENTS.md .gitignore`), create one
   commit, and tag only a gated milestone.

Commit message style follows v0.2.2's detailed format:

```text
vX.Y.Z - short lowercase release summary

Drafted-by: opencode: <model name> (max), YYYY-MM-DD
Reviewed-by: <what was actually run/checked>

Builds on vA.B.C (...) and describes the change. No menu, prompt, config key,
routing rule or clone-mode semantics change: the diff is confined to ...
(+N / -M lines). PreviousCount -> NewCount functions (N new, N removed).

Added
- ...

Changed
- ...

Kept
- ...

Docs
- ...

Gate
- Static: ...
- Targeted: ...
- Manual (still required on real hardware): ...

Measured from the assembled copy at gate time:
  sha256 <hash>
  bytes  <n>
  lines  <n>
  funcs  <n>
```

- The first line is the version title.
- The tag is annotated with a one-line message identical to the commit's first
  line, e.g. `v0.2.2 - security and reliability audit hardening`.
- Push only the gated commit and tag atomically:
  `git push --atomic origin main vX.Y.Z`.

## Current release snapshot (v0.2.4)

- Script: `passiveclone.sh`, 221 functions, ends at `fi` with no trailing
  newline.
- Latest feature: summary `runtime duration:` line, bottom recap of metadata +
  non-OK pre-flight rows + non-OK item blocks, reworded dead-link heading,
  totals/exit code moved down, and `AGENTS.md` added to the allowlist.
- Changelog: 19 `### v0.` entries; anchors `v024` through `v001`.
