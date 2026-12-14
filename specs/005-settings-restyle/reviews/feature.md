# 005 Settings and sheets restyle - feature review

Reviewer: reviewer agent (opus), 2026-11-15. Branch `release/bora/005-settings-restyle`, HEAD ff2caa0.
Range given: `70c39e3..HEAD`. That range also contains all of 004 (already reviewed in `specs/004-ui-redesign/reviews/`);
this review covers the 005 commits, `8e5bdf4..HEAD` (af5a8f6 is the first 005 commit): 23 non-spec files,
+676/-187.

## Verdict
Ship with fixes. No critical finding. The restyle keeps every anti-goal capability in code; the fixes are one stale
`DESIGN.md` line, two small summary counts, and two keyboard/window behaviours the spec requires that nobody has
seen working in the GUI yet.

## Findings

### Important (verify before merge; not proven defects)
1. Esc on the Copy To "Done" stage is unverified. `Sources/TmuxDeck/ConfigEditorView.swift:338-345`: Esc relies on
   a zero-size `Button("")` with `.keyboardShortcut(.cancelAction)` and `.hidden()`. Spec B6 says Return and Esc both
   close on the done stage. run.md (T3 r2 line) flagged it "GUI check needed". No later entry or visual-check file
   (`/tmp/td-005/visual-after*.md`) records the check, and screenshots cannot test keys. Whether SwiftUI fires the
   shortcut of a `.hidden()` button depends on the OS version.
   Fix: press Esc on the done stage in a DEBUG build (`TD_COPY=1`, run one copy to a demo host). If nothing happens,
   swap `.hidden()` for `.opacity(0).allowsHitTesting(false)`, or move the button into `.background { }` of Done. The
   `.background` option also fixes nit 9.
2. Settings window resizing is unverified. `Sources/TmuxDeck/SettingsView.swift:58` sets
   `.frame(minWidth: 520, idealWidth: 560, minHeight: 420, idealHeight: 480)`. The `Settings` scene
   (`Sources/TmuxDeck/TmuxDeckApp.swift:52`) has no `.windowResizability`. On macOS, Settings scenes default to
   content-size resizability. The content has no max size, so the window will probably resize, but no shot or report
   shows it (T5 report: "Not verified: ... resizing"). This is a spec G3 item ("window can grow").
   Fix: drag the Settings window corner once on the build. Or make it explicit and drop the doubt: add
   `.windowResizability(.contentMinSize)` after the `Settings { ... }` scene.

### Minor
3. `DESIGN.md` is wrong about the unsaved marker. `DESIGN.md:30` (ConfigEditorView row) still says
   `"Unsaved" in .orange`, and `DESIGN.md:13` lists `.orange` for "unsaved". T4 removed that orange text. The unsaved
   state is now the secondary `.caption` "Edited, not saved" in both headers (`ConfigEditorView.swift:31-35`, `:54`).
   Fix: replace the phrase with `"Edited, not saved" in the .caption secondary header lines` and drop "unsaved" from
   the `.orange` token list.
4. The file header counts one line too many (lead's note 1, confirmed). `Sources/DeckCore/ConfigEditorSummary.swift:12`
   counts newlines + 1, so `"one\n"` gives "2 lines" (the test pins this at
   `Tests/DeckCoreTests/ConfigEditorSummaryTests.swift:22`). Nearly every tmux.conf ends with a newline, so the
   header is almost always one more than `wc -l` and than the lines the user wrote. The docstring calls this "a final
   empty editor line", but the header is read as the file's line count.
   Fix: `let lines = text.isEmpty ? 0 : text.filter(\.isNewline).count + (text.last!.isNewline ? 0 : 1)`. Update the
   two expectations to `"one\n"` -> "1 line" and `"one\r\ntwo\r\n"` -> "2 lines".
5. Hosts summary counts hosts that the list does not show. `Sources/TmuxDeck/SettingsView.swift:34-35` uses
   `polled: model.hosts.count` and counts online over all of `model.hosts`. `listed` is `1 + configHosts.count`. An
   enabled host that was removed from `~/.ssh/config` stays in `model.hosts` (see the `binding(for:)` comment,
   `:61`) but gets no row. Example: config has devbox only, devbox and an old wslbox are enabled -> "2 hosts ·
   3 polled · ...".
   Fix: compute polled and online over `([LocalHost.id] + configHosts).filter(model.hosts.contains)`.
6. The A2 manual list is missing. Spec A2 asks for "a manual list in the checkpoint". The run.md checkpoint covers
   A1, A3-A6 but not A2. This review checked the list by reading code (below), so only the GUI-only items (1, 2) are
   still open.
   Fix: add an A2 line to the checkpoint that points here, and record the outcome of items 1 and 2.

### Nit
7. Lead's note 4: in the create sheet, "New Project Name" and "Instance" are borderless
   (`Sources/TmuxDeck/Sheets.swift:134`, `:136`). This is not a 005 defect. The same labelled `TextField` in a
   grouped `Form` was there before 005, and the sheet's other fields (Name, Directory, Rename's New Name) look the
   same. It is the standard macOS grouped-form look. The T6d fix applied to label-less fields in an `HStack`, which is
   a different case. Changing only these two fields would make the sheet inconsistent.
   Optional follow-up: add `prompt: Text("Required")` / `Text("Optional")` to every sheet text field, so an empty
   field shows where to type.
8. Lead's note 2: the tests do test real code, but one has little value.
   `SettingsSummaryTests.testTerminalChoiceNameUsesSystemOrMatchingApp` covers all three outcomes of
   `terminalName` (system, matching app, fallback for both a missing app and a missing system name). A swapped branch
   or a wrong fallback fails it, so not seeing it red is acceptable. `HostSectionInitializationTests` only checks a
   memberwise init. Its one real effect is compile-time: it imports `DeckCore` without `@testable`, so the build
   breaks if the init stops being public. Keep it or fold it into another test; no action needed.
9. The Done stage is offset from the other stages. The hidden zero-size button still takes HStack spacing, so Done
   sits about 8 pt left of where Cancel/main sit on the other stages (`ConfigEditorView.swift:338-345`). The
   `.background` fix in item 1 removes it.
10. `TD_CONFIG_EDIT` (DEBUG only, `ConfigEditorView.swift:155-159`) appends a line without checking that the text
    ends in a newline. With a file that has no trailing newline, it would join the last line. The demo files end in
    a newline, so the shots are fine.

Lead's note 5 (HostStatusView gets nil for a disabled host): correct as built, not a bug.
`SettingsView.swift:28` passes nil unless the host is enabled. `HostMonitor` clears `states[host]` for removed hosts
(`HostMonitor.swift:46`), and nil draws the hollow "not polled" ring that `DESIGN.md` documents. The guard
prevents a stale dot for a host that is no longer polled. Non-online `HostStatus.text` does not depend on `rows`, so
`HostSection(host:state:)` with empty rows gives the same text as the sidebar.

## Acceptance
- A1 met. The runner reported `swift build` ok, 391 tests, 0 failures, 10 skipped (not rerun in full here). I reran
  `swift test --filter 'SettingsSummaryTests|ConfigEditorSummaryTests|HostSectionInitializationTests'`: rc=0, 11 tests,
  0 failures. New DeckCore code (`SettingsSummary`, `ConfigEditorSummary`, `BusyThreshold.label`, the public
  `HostSection` init) has tests.
- A2 met in code, open for two GUI behaviours (items 1, 2). Checked by reading the diff:
  - Tmux Config: host picker, `.searchable` "Search Options", "Only Options Set in File" (moved into the header),
    per-option revert, hazard confirmation via `requestSave`, Discard and Reload confirmation, `UnsavedCloseGuard`,
    Cmd+S, Reload, the Unknown section (now with a count), status bar, and "(doesn't exist, will be created)" all
    kept.
  - Copy To: stages, Overwrite click-only and destructive, Cancel cancelling the read while preparing,
    `interactiveDismissDisabled` and the overlay all kept.
  - Sheets: every New Session mode and field, Rename validation and disabled rules kept; `.defaultAction` sits on
    disabled buttons, so Return does nothing while they are disabled.
  - Settings: every control on all five tabs kept. The workspace dir field lost its red text colour as the spec
    asked; the red `.callout` problem line is still there.
- A3 met. `rg 'Color\.(red|primary)|Color\(|#hex'` over SettingsView, Sheets, SheetLayout, ConfigEditorView,
  HostStatusView, SidebarView: no hits.
- A4 met per the visual checks in run.md (`/tmp/td-005/final`). Not re-inspected here.
- A5 partly met. ARCHITECTURE.md (where-to-change rows), CONTRIBUTING.md (hooks), README (wording, config.png) and
  DESIGN.md (SheetLayout, HostStatusView, Settings header, window minimum 900x560) are updated, but DESIGN.md has
  the stale orange "Unsaved" text (item 3). DESIGN.md "Window minimums" does not list the new Settings minimum
  520x420; consider adding it.
- A6 met. No added line has a home path or IP. None of the user's 20 `~/.ssh/config` aliases appears in the 005
  diff (counted, not printed). Demo names only (devbox, wslbox, nas).

## Other checks
- DEBUG hooks: `DebugSnapshot.swift` is wholly inside `#if DEBUG`. The `TD_SETTINGS`, `TD_RENAME`, `TD_CREATE`,
  `TD_COPY`, `TD_CONFIG_HOST`, `TD_CONFIG_EDIT` and `TD_DEMO` workspace/host overrides are each inside
  `#if DEBUG` with a release `#else` that matches the old code. `@Environment(\.openSettings)` is declared
  unconditionally but only used in DEBUG (harmless; macOS 14 matches `Package.swift`).
- Project rules: new text logic lives in DeckCore with tests. No shell strings were added, so `Shell.quote` does not
  apply. `TmuxDeck` stays views plus models.
- Sidebar: `HostRow` now uses `HostStatusView`. The only change is `.fixedSize(vertical:)` on the status text, which
  is still capped at 2 lines. Accessibility stays on `HostRow` (`children: .ignore` plus `HostStatus.label`).

## Not verified
- No GUI run. Esc/Return on any sheet, Settings resizing, and the look of the final shots were not checked by me.
- Full `swift test` not rerun (runner baseline used); live and Ghostty tests not run.
- 004 code inside `70c39e3..8e5bdf4` not re-reviewed.
