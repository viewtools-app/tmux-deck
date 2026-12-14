# Run: 004 UI redesign

Status: Phase 1 done and reviewed (T1-T5), checkpoint green. Phase 2 planned (T6-T11), waiting for the owner's go.
Branch: `release/bora/004-ui-redesign` (already contains `release/bora/main` `70c39e3`, no rebase needed); tasks
commit directly on it, one at a time.

## Tasks (Phase 1)
| Task | Title | Deps | Agent model | Status |
|---|---|---|---|---|
| T1 | Poll: window_activity and host clock | - | sonnet | done 2fc150f (327 tests, 0 failures, 10 skipped; tests written before running but not seen red; not checked against real tmux) |
| T2 | Status, threshold, row text, time wording | T1 | sonnet | done 1a1d3c5 (343 tests, 0 failures, 10 skipped; red seen as compile failure; GUI not launched) |
| T3 | List model | T2 | sonnet | done 5b5ca53 + efaa758 (search, separate commit) (362 tests, 0 failures, 10 skipped; red seen) |
| T4 | Phase 1 review fixes (M1, M3, L1, L3, nits) | T3 | sonnet | done d3145af + 73ac8a0 (368 tests, 0 failures, 10 skipped; red seen; Stale rows keep the group row id, doc comment for Phase 2) |
| T5 | Owner calls: row title only for Claude, counts ignore search | T4 | sonnet | done 416892f (370 tests, 0 failures, 10 skipped; red seen for counts only, as compile failure) |

## Tasks (Phase 2)
| Task | Title | Deps | Agent model | Status |
|---|---|---|---|---|
| T6 | Split the main window, General settings tab | T5 | sonnet | done 1adbc01 (370 tests, 0 failures, 10 skipped; GUI not launched) |
| T7 | Three columns, sidebar views, Overview removed | T6 | sonnet | done 5e13c43 (365 tests, 0 failures, 10 skipped; Overview tests removed as listed in the commit; GUI not launched) |
| T7b | Cmd+A keeps the anchor host (normalize select-all) | T7 | sonnet | done 120b36d (369 tests, 0 failures, 10 skipped; red seen) |
| T8 | List rows, live tick, hover, Stale and Saved groups | T7b | sonnet | done d4f5b3a (372 tests, 0 failures, 10 skipped; GUI not launched; saved rows keep the window count) |
| T9 | Right panel, action bar, menus | T8 | sonnet | done 5872bc3 (378 tests, 0 failures, 10 skipped; red not seen; GUI not launched; icon-only fallback via ViewThatFits for narrow panel, check in review) |
| T10 | Screenshot hooks and script | T9 | sonnet | done 449b54e (378 tests, 0 failures, 10 skipped; script rc=0 before the demo root change; shots not judged yet) |
| T10b | Fixes from the screenshot check (focus/accent in shots, labelled action bar, empty host view layout, saved rows, summary line, pane path) | T10 | sonnet | done fc9b006 (378 tests, 0 failures, 10 skipped; recheck: 5 of 6 pass, shots still captured with an inactive window) |
| T10c | Hover actions overlay the row instead of squeezing it | T10b | sonnet | done 63158c5 (378 tests, 0 failures, 10 skipped; not seen in a shot yet) |
| T11 | Docs | T10c | sonnet | done 02fee89 (docs only; README uses all-light, session, multi-light, config; overview.png deleted) |
| T12 | Phase 2 review fixes (H1, M1, M2, L1-L6, N1-N3) | T11 | sonnet | done 67b0bb3 + da72c30 + f0cca75 (380 tests, 0 failures, 10 skipped; red seen as compile errors for L1, L2; no M1 test; Edit menu Select All by mouse not detected as select-all) |

## Decisions
- 2026-11-13: window activity is stored as `Session.windowActivity` (newest of the windows), not on `Window`, so
  `Window` equality, the existing parser test and the snapshot JSON stay unchanged.
- 2026-11-13: the host clock is a fourth poll section (`echo ---TD--- && date +%s` appended), so older fixtures
  without it still parse; the offset lives in `HostMonitor.clockOffsets`, not in `HostState`, to avoid touching every
  `.online` call site.
- 2026-11-13: `SelectionRules.order(sections:)`, `.overview` and the Overview-only `DashboardSummary` parts stay in
  Phase 1 (the current UI uses them); Phase 2 removes them with the Overview page.
- 2026-11-13: search today matches the session name only; the approved spec lists name, host and command, so Phase 1
  extends the match to the host display name and pane commands (small visible change in the current sidebar search).
- 2026-11-13 | coordinator | build options from the profile: parallel 1, per-task review off, executor agent (implementer, sonnet); tasks commit directly on the feature branch, as in 003 | AGENTS.md Workflow options | -
- 2026-11-13 | coordinator | T1 note for the feature review: the clock offset is measured when the poll returns, so it includes the ssh latency (a few seconds at most, below the 10 s minimum threshold); accepted | 2fc150f | -
- 2026-11-13 | coordinator | T2: sidebar subtitle now uses `Session.activePane` (active window's active pane) instead of the first active pane anywhere; same rule as `currentPath`, differs only in multi-window sessions; accepted | 1a1d3c5 | -
- 2026-11-13 | coordinator | T3: the search extension (host, command) goes in its own commit so it can be dropped if the owner wants name-only search (question asked, not answered yet) | - | -
- 2026-11-13 | implementer T3 | interpretations: Stale only for online hosts (host-relative now vs `Session.activity`); `visibleOrder` lists group rows only, not the Stale section (it repeats rows); counts are live sessions, `saved` counts saved ones; host view shows live groups only, saved rows only in the Saved view; summary offline count = hosts in `.offline` (loading and no-tmux in neither) | 5b5ca53 | for the Phase 1 review
- 2026-11-13 | coordinator | Re-review verdict approve with changes; R1 (Cmd+A missed with Caps Lock, Edit menu limit undocumented) fixed by the coordinator (one-line modifier mask plus a DESIGN.md line), the duplicate select-all test nit left as is | small fix, no new behaviour | reviews/2026-11-13-phase2-review.md
- 2026-11-14 | user | Restyle of Settings and the sheets (Tmux Config, New Session, Rename, Copy To) becomes feature 005 and goes before 004 Phase 3 (Cmd+K) | Kyle chose "before" | chat
- 2026-11-15 | user | Feature 005 (Settings and sheets restyle) done and fast-forwarded into this branch (f7f1ae4); Phase 3 (Cmd+K) continues from here | owner chose to merge 005 into 004 | specs/005-settings-restyle/run.md

## Checkpoints
- Phase 1: T1 2fc150f, T2 1a1d3c5, T3 5b5ca53 + efaa758; `swift test` on the head: 362 tests, 0 failures, 10 skipped (live and Ghostty opt-in, not run). Review pending.
- Phase 1 after review: T4 d3145af + 73ac8a0, T5 416892f; `swift test` on the head 416892f: 370 tests, 0 failures, 10 skipped. Review approve with changes; all accepted findings fixed, M2 and L2 decided by the owner. Phase 2 must pass `unfiltered:` (search "") to `SessionList` and use one selection tag per item (Stale rows repeat group rows).
- 2026-11-13 | coordinator | Phase 1 review (reviews/2026-11-13-phase1-review.md, approve with changes): M1 accepted, supersedes the T3 line "host view shows live groups only" (spec: host view ends with a Saved group and Restore All); M3, L1, L3 and the nits accepted as task T4; M2 (title for non-shell programs) and L2 (counts follow search) go to the owner | review | -
- 2026-11-13 | user | search keeps name, host and command (efaa758 and d3145af stay) | asked in session | -
- 2026-11-13 | user | row text: the pane title is used only for Claude Code panes; other programs show the command label (review M2); spec Row text updated | asked in session | -
- 2026-11-13 | user | sidebar counts and the summary line are always totals, independent of the search text (hidden sessions still excluded while locked) (review L2) | asked in session | -
- 2026-11-13 | coordinator | Phase 2 plan: the A6 "no Color(red:" check excludes `PreviewText.swift` (ANSI palette is terminal data, not a theme colour); the 003 per-pane preview layout is kept as is in the right panel; View menu gains Show/Lock Hidden (Action table says toolbar and menus, no menu item today); first launch now opens All sessions with nothing selected | plan.md Phase 2 | owner may override
- 2026-11-13 | user | Phase 2 build approved; executor `relay` with relay-executor `codex` (forces parallel 1); per-task review off | asked in session | -
- 2026-11-13 | coordinator | relay slot worktree `.agy-relay/wt/slot` is allowed although GITFLOW says "Worktrees: none" (excluded from git, one task at a time, removed after each task; build-from-tasks section 2a); task branches `release/bora/004-ui-redesign-T<N>`, fast-forwarded into the feature branch | build-from-tasks 2a | -
- 2026-11-13 | coordinator | T6 codex relay (004-T6) returned BLOCKED with no code change: the Codex profile denies HOME including metadata of the home directory itself, so every git command in the slot fails ("Invalid path"); swift build/test work in the sandbox with caches in the slot and `--disable-sandbox -debug-info-format none --disable-get-task-allow-entitlement`. Slot and task branch removed | relay report | agent-kit fix is a separate task
- 2026-11-13 | user | Phase 2 continues with executor `agent` (implementer, sonnet), tasks commit directly on the feature branch as in Phase 1; supersedes the relay line above | asked in session | -
- 2026-11-13 | coordinator | T7 changed the fixture of `testSelectAllKeepsSelectedHostWhenItIsFullySelected` (a third host) because without `.overview` a two-host Cmd+A counted as a Cmd-click on the other host and replaced the selection; that contradicts the spec ("Cmd+A selects all visible rows of the anchor host"), so task T7b makes `normalize` treat "every visible item selected" as select-all (keep the old host) and restores the two-host case | 5e13c43 | -
- 2026-11-13 | user | T10 commit was blocked by the pre-commit leak check on two old lines of `scripts/screenshots.sh` (demo root default under the shared users folder, a private-range IP in demo log text); owner chose to change them: demo root default `/tmp/td-demo/home`, IP `192.0.2.17` (coordinator edit, committed with T10) | asked in session | 449b54e
- 2026-11-13 | coordinator | screenshot check (visual-check, /tmp report) found 8 defects; 6 go to T10b; not fixed: BulkDetailView shows a disabled Forget for live sessions (pre-existing, spec keeps it unchanged), and the demo has no Offline group because the offline demo host was never online (Offline group stays unit-tested only) | visual-check | -
- 2026-11-13 | coordinator | the DEBUG snapshot still captures an inactive window (grey selection, no tint) even after activate + makeKey; likely macOS refusing activation for a background-launched unbundled binary; accent and tint checks of A6 move to the owner's check of the installed build | visual-check-2 | -
- 2026-11-13 | coordinator | Phase 2 checkpoint on b04a4a9: swift build clean, swift test 378 tests, 0 failures, 10 skipped; colour grep clean; final shots pass except hover (not captured) and accent/tint (inactive capture) | runner, visual-check-3 | -
- 2026-11-13 | coordinator | Phase 2 review (reviews/2026-11-13-phase2-review.md, changes needed): H1, M1, M2, L1, L3 (doc), L4, L5, L6, N1, N2, N3 accepted as T12; L2 accepted with a different fix (explicit `selectAll` flag from the Select All event instead of `added.count > 1`, which would break the two-row Cmd+A case); N4 rejected (two `hostSections` calls per render are cheap) | review | -
