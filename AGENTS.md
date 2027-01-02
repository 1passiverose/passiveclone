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
committed — it is a deferred risky item (#74), and any gate harness used now
lives outside the repository (for example under `/tmp/opencode`). Tracked files
are the four above; `AGENTS.md` was added in v0.2.4.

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
  is not a containment check (walk components and refuse `.`/`..`/empty, then
  resolve physical paths and refuse symlink escapes); mount points are proven
  mounted via `/proc/self/mountinfo` → `findmnt` → `mount` (earlier versions
  inferred mountedness from directory existence — do not regress #26); a
  default branch is discovered without a hardcoded `main` fallback (#83); URL
  authorities pass strict parsing and malformed ports/hosts/credentials are
  refused.
- Never lie in labels or verdicts: skipped is SKIPPED, cached is CACHED
  VERIFICATION, environment failure is ENV-FAIL and is worded in one place.
  A label is a promise; if a menu says "saved", it must already be saved or name
  when it will be. A worktree hash check is never cached; Xet payloads are
  skipped honestly, never called OK; a no-SHA-256-tool stale check must say
  content comparison was impossible instead of claiming all-match.
- Save preferences, never decisions. A preference is safe to reuse; consent or a
  destructive action must be taken again. No auto-delete except the explicit
  exceptions documented in the README (user-elected husk delete, stale-binary
  re-materialization, and cleanup of temporary/partial files from a failed
  write or re-smudge). A stale `.git/index.lock` is never auto-deleted (#61);
  the retry state file is input, not a decision, and holds raw URLs at mode
  0600 (#85).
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
  interrupt. A quit carries the accumulated batch verdict. A completed batch
  where every link was refused/dead/skipped still writes its summary with
  `TOTALS` BAD, `EXIT CODE: 1` and `run_exit=1` (#87); quitting before any
  batch stays 0. Interrupts mark queued targets NOT-ATTEMPTED, never BAD (#98).
- New helper functions must be defined once, at column 0, and added to the
  key-function list in README Development. Update the function count everywhere
  in the README and gate expectations when the count changes.
- The file ends at `fi` with no trailing newline. Keep it that way.

### v0.2.5 invariants and additions

- **Central redaction (#16, #39):** `redact_line` wraps every `log_line`,
  `log_plain` and `log_section`; `redact_secrets`/`redact_one` cover captured
  output, prompt answers, pre-flight rows, item URLs and summary URLs. Long
  signed 5xx lines summarise to
  `HTTP <status> failure: <filename> (signed URL summarised)` without weakening
  redaction. Token logs print source/length only (no token prefix). Python
  helpers run with `python3 -I`.
- **Five checks:** `git fsck` + existing commit-graph/MIDX verify, `git lfs fsck`,
  submodule fsck, live remote HEAD, and worktree hash. `ask_verify` appended
  `[9]` (worktree hash), keeps `[1]`–`[8]`, `[8]` saves all five; label is
  `full (5/5)`/`quick (0/5)`/`custom (n/5)` and all-off warns `ALL FIVE OFF`
  with `POINTER PROOF ONLY` in the summary. `default_worktree_hash` is the
  fourteenth preference (built-in `true`); summary metadata carries the
  nine-flag `settings:` line including `worktree_hash=`.
- **Worktree hash:** regular files via batched `git hash-object --no-filters`
  vs index blob SHA (per-file fallback naming the reason); symlinks vs index
  entry; LFS pointers validated (version, exactly one `oid sha256:` of 64 hex,
  exactly one `size`, optional `ext-*`) then compared via `sha256_file` and
  size; Xet paths skipped honestly and counted (`note_skipped`); unmerged
  entries, malformed pointers, type mismatch, missing file and mismatch are BAD;
  unreadable index/file, malformed entry, unsupported filter/attribute, hash
  failure and no SHA-256 tool are UNKNOWN; never cached.
- **Commit-graph/MIDX:** verify only when the artifact exists via
  `git rev-parse --git-path objects/info/commit-graph` and
  `objects/pack/multi-pack-index`; absent is informational; OK/BAD/UNKNOWN/
  ENV-FAIL; fingerprints fold into the fsck cache key and cache format 2's
  `artifact_fp`; format-1 records are refused.
- **HF:** stale refresh compares pointer size and `oid sha256:`; honest
  no-tool/unreadable/absent/symlink/non-regular/skipped states; only all-zero
  counts claim every file matches; never cached. Crucial-file completeness runs
  only for `url_hf_type=model` and always-on: config/tokenizer/weight files and
  every shard in `*.index.json` `weight_map` must exist in HEAD and be regular,
  readable checkout files; malformed/missing/no-shards BAD; tree/index/python
  unavailability UNKNOWN; crucial symlinks BAD.
- **#61/#62:** stale `index.lock` / another-git-process / unable-to-create-lock
  signatures classify as `RECOVERABLE LOCAL STATE (not corruption)`, ENV-FAIL,
  with the exact manual remedy, never auto-deleted. `unexpectedGitObject` is
  excused as `SKIPPED, NOT VERIFIED` only when fsck is OK **fresh** (not cached),
  `remote_head` is on, a valid default branch and local HEAD resolve, and a
  targeted `ls-remote origin refs/heads/<branch>` on the failure path matches;
  otherwise fail closed.
- **Summary routing (#48):** `summary_mode=follow-log|default|single|perslot`
  (default `follow-log` preserves legacy log coupling), `summary_dir`,
  `slotN_summarydir`; independent of log destinations; summary output mirrors
  to every summary destination (not log destinations). Header metadata includes
  `summary mode:`.
- **Retry failed links:** `$config_dir/retry-urls`, mode 0600, raw URLs,
  atomic same-directory temp + install, refuses symlink/non-regular/unreadable
  existing paths, stores only retryable non-OK source URLs (excludes dead,
  refused, skipped, unsupported, user-skipped, non-repository pages and
  creators); hub `[9]` shows `N saved`, routes through normal preflight/review/
  batch, displays count/redacted only, rewrites/removes after the retry batch.
- **Progress bar (#21):** TTY-only; consumes only the already-redacted stream
  after `tee` writes the output file; bar line goes through `redact_line` to
  fd3; non-TTY output and log file remain identical.
- **Deferred risky items:** committed gate harness (#74), derivation cells
  (#24), conditional `git-xet` capability gate with ordering constraint,
  historical LFS revisions, LFS staging on target filesystem (#45), HF endpoint
  mirror/override, self-hosted GitLab MR refs, broader saved-login discovery,
  tri-state after-batch (#67), UI reorg (#81), README rework/restructure.

### Summary report contract

- Header/top: run id, note, metadata block (`build:` through
  `run-option defaults:`, including optional unsaved-routing line, started,
  ended, runtime duration, settings, summary mode, after_batch, clone_mode,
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
- Summary output is mirrored to every summary destination (independent of log
  destinations since v0.2.5); batch 2+ gets its own `-batchN` summary filename.
  `begin_batch` resets `report_written` so batch 2+/all-refused/interrupt
  summaries never get suppressed (#85, #87).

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
  format, bottom recap order, non-OK-only filters, `summary mode:`, nine flags
  including `worktree_hash=`, and the reworded dead-link heading.
- Keep deferred risky items documented in `README.md` Planned features/Known
  limits rather than silently dropping them; preserve historical changelog
  entries as shipped and add #64-style corrections in the newer entry.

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
grep -c '^redact_line(){' passiveclone.sh              # 1 (v0.2.5+)
grep -c '^verify_worktree_hash(){' passiveclone.sh     # 1 (v0.2.5+)
grep -c '^write_retry_state(){' passiveclone.sh        # 1 (v0.2.5+)
grep -c '^summary_routing_label(){' passiveclone.sh    # 1 (v0.2.5+)
grep -cE '^[A-Za-z_][A-Za-z0-9_]*\(\)\{' passiveclone.sh   # 240 (v0.2.5)
grep -oE '^[A-Za-z_][A-Za-z0-9_]*\(\)\{' passiveclone.sh | sort | uniq -d   # empty
tail -c 3 passiveclone.sh                            # fi, no trailing newline
```

README structure gate:

```bash
grep -c '^# passiveclone$' README.md                 # 1
grep -c '^<!-- CHANGELOG:BEGIN -->$' README.md       # 1
grep -c '^<!-- CHANGELOG:END -->$' README.md         # 1
grep -c '^<a id="v025"></a>$' README.md              # 1
grep -c '^<a id="v024"></a>$' README.md              # 1
grep -c '^<a id="v023"></a>$' README.md              # 1
grep -c '^<a id="v022"></a>$' README.md              # 1
grep -c '^<a id="v021"></a>$' README.md              # 1
grep -c '^### v0\.' README.md                        # 20 with v0.2.5
grep -c '^```' README.md                             # even
```

- Add targeted regression cells for every change; use a scratch harness outside
  the repository (not a tracked file). For summary changes, exercise
  `format_runtime` (zero, seconds, minutes, hours, days, rollover) and
  `write_report` with all statuses: runtime placement, top preservation,
  filtered bottom pre-flight, non-OK-only bottom ITEMS (path/reason/skipped/
  cached), totals/exit-code ordering, exact metadata duplication, independent
  summary routing, all-refused batch summary, `summary mode:`, `worktree_hash=`
  in settings and the reworded dead-link heading.
- v0.2.5's nine scratch suites (727 cells) cover central redaction/readable 5xx,
  paths/mounts/containment/report, retry state/batch/interrupts, worktree hash,
  graph/cache format 2, HF crucial/stale refresh, LFS/#61/#62 policy, API
  pagination/transport parity and TTY progress transport; keep their coverage
  when touching those helpers.
- Re-verify the final assembled file after editing; update README/changelog
  measurements if script bytes change. Confirm table rows, anchors and fences
  still pass.
- Do not tag until the gate passes.

## Update procedure

1. The user drafts the update.
2. Discuss, rework and give feedback in follow-up sessions.
3. Send a recap/draft before execution.
4. After the user agrees, execute the `passiveclone.sh` and/or `README.md`
   updates; do not push.
5. Send the detailed commit message.
6. Update `AGENTS.md` with new knowledge if needed.
7. Check back that the update was implemented correctly: re-check the
   implementation against the agreed scope, rerun the relevant gates and
   targeted tests, and fix and report any defect found.
8. Ask the user whether to continue pushing to the remote.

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

## Current release snapshot (v0.2.5)

- Script: `passiveclone.sh`, **240 functions**, **7,690 lines**, **281,997
  bytes**, sha256 `538bc006b746aee429f31f273222a528a46a3db1cd18aff82e2be883a2ef5cbc`,
  ends at `fi` with no trailing newline. Measured from the assembled copy at
  gate time; if the final script changes, re-measure and update README, the
  v0.2.5 changelog entry and this snapshot.
- Latest changes: audit fixes #83–#100, central redaction + readable 5xx (#16,
  #39), strict authority, default-branch discovery (#83), mountedness proof +
  `/run/media` label (#26), physical containment, independent summary routing
  (#48), worktree hash fifth check (never cached), commit-graph/MIDX cache
  format 2, HF crucial-file completeness, HF stale SHA-256 refresh (#70),
  #61/#62 classifiers, TTY progress bar (#21), retry failed links at hub `[9]`,
  all-refused batch consistency (#85, #87), interrupt NOT-ATTEMPTED (#98),
  Python `-I`/API parity. 14 savable preferences (13 + `default_worktree_hash`);
  `write_config` remains exactly twice.
- Deferred risky items are documented in README Planned features/Known limits
  (committed gate harness, conditional git-xet gate, historical LFS revisions,
  LFS staging, HF mirror override, self-hosted GitLab MR refs, broader saved-login
  discovery, tri-state after-batch, UI reorg, README rework/restructure).
- Changelog: 20 `### v0.` entries; anchors `v025` through `v001`; historical
  v0.1.8/v0.1.9 entries remain as shipped with #64 corrections appended in
  v0.2.5.
- Release state: v0.2.5 is gated, committed, tagged and pushed.
