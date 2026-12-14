# 005 Settings and sheets restyle - spec

Status: approved by the owner 2026-11-14.
Release: `bora`. Branch: `release/bora/005-settings-restyle`, created from the tip of `release/bora/004-ui-redesign`
(004 is not merged into `release/bora/main` yet; 005 is rebased onto `release/bora/main` once 004 lands there).
Order: 005 is built before 004 Phase 3 (Cmd+K), owner's decision 2026-11-14 (`specs/004-ui-redesign/run.md`).
Mockups: `mockups/config-layout.html` (option B chosen), `mockups/sheets.html` (option A chosen),
`mockups/settings.html` (option B chosen). Static HTML with fake data; the colours, glyphs and the exact rows in them are
illustration only. The rules below and `DESIGN.md` win over the mockups.

## Intent and why
004 redesigned the main window (sidebar of views, grouped session list, detail panel; `DESIGN.md`). Settings, the Tmux
Config window and the sheets kept their old look, so opening any of them feels like a different app. The owner wants
them in sync with the main window. No new features.

## Goals
- G1: Tmux Config looks like part of the same app as the main window (layout B below).
- G2: Rename, New Session and Copy To share one sheet pattern (pattern A below).
- G3: Settings keeps its tabs and gets the same header and status language as the main window (option B below).
- G4: Every restyled screen can be opened by a DEBUG hook and is in `scripts/screenshots.sh`, so before and after shots
  exist and a visual check can run.

## Non-goals
- No new settings, options, commands or tmux behaviour.
- No sidebar in Tmux Config (owner).
- No change to the main window, the Touch ID flow or the command layer.
- 004 Phase 3 (Cmd+K) is a separate phase of 004.

## Anti-goals (a failure even if it looks right)
- Any capability of these screens becoming unreachable or behaving differently: host picker, search, "Only Options Set
  in File", per-option revert, the hazard and discard confirmations, Cmd+S save, Reload, Copy To with its review and
  overwrite stages, the "Unknown to This Host's tmux" section, every Settings control, every New Session mode and field,
  Rename validation and errors.
- Hard-coded colours or hex values, third-party UI code, a custom theme.
- Real host names, IPs or home paths in code, tests, fixtures, mockups or screenshots.

## Decided (owner)
- Tmux Config: option B, no sidebar, options and file side by side (both always visible).
- Sheets: option A, title plus secondary line at the top, Cancel and the main button at the bottom right, Return and
  Esc work on every sheet, two widths.
- Settings: option B, the five tabs stay, each tab starts with a bold title and a secondary summary line, the window can
  grow, host rows show the same status dot and text as the sidebar, one casing for labels.

## Tmux Config window (G1)
- Toolbar: host picker on the leading side; on the trailing side buttons with icon and text: Reload, Copy To…, and the
  prominent main button Save and Apply (Cmd+S). Search stays a toolbar search field ("Search Options").
- Left column: header like the session list top bar (`.title2.bold()` "Tmux Config", secondary line with host, file
  path and the unsaved state, e.g. "devbox · ~/.tmux.conf · Edited, not saved"; see B3); then the option list in sections by
  scope (Server, Session, Window, then Unknown to This Host's tmux) with small section headers and counts, rows about
  28 pt, option name monospaced, value trailing, edited and set-in-file markers as text or SF Symbols in semantic colours.
  "Only Options Set in File" stays as a control near the header.
- Right column: the file. Header with the file name (semibold) and a secondary line (line count, edited state); below
  it the monospaced editor filling the column height (no large dead area under the text).
- The two columns split the width (a resizable split is fine); both stay visible at the window's minimum size.
- The status/error bar at the bottom keeps its role (red for errors, as `DESIGN.md`).
- Wording: "Save and Apply" instead of "Save & Apply".

## Sheets (G2)
- One shared sheet layout (a reusable view in `TmuxDeck`, or a helper; builder's choice): title (`.title3.bold()` or
  similar), secondary line under it, content (a form or a list), then a bottom-right button row: Cancel
  (`.cancelAction`, Esc) and the main button (`.defaultAction`, Return; `.borderedProminent`). Destructive main buttons
  (Overwrite N Hosts) keep their destructive role.
- Widths: small (Rename) and wide (New Session, Copy To). Heights fit the content.
- Errors stay red `.callout` under the field they concern; empty states stay one secondary line.
- Rename: title "Rename Session", secondary line "<host> · <session>", field "New Name", main button "Rename".
- New Session: title "New Session", a secondary line saying what it does; every current field and mode (Host, Type
  segmented, Workspace, Project, New Project Name, Instance, Name, Directory), main button "Create and Open".
- Copy To: title "Copy Tmux Config", secondary line "From <host> to other online hosts"; its stages (pick hosts, review,
  overwrite, done) unchanged; Cancel becomes Done on the last stage as today.

## Settings (G3)
- Tabs unchanged: General, Hosts, Workspace, Terminal, Editor, with every current control.
- Each tab starts with a bold title (the tab name) and a secondary summary line, e.g. Hosts "3 in ~/.ssh/config ·
  2 polled · 1 online"; General names the current threshold; Workspace counts workspaces for the picked host; Terminal
  and Editor name the current choice. Exact summaries are the builder's call; they must be computed in `DeckCore` and
  tested.
- Window resizable with a sensible minimum (no fixed 460x380). Amended 2026-11-15 (owner): the SwiftUI `Settings` scene stays fixed-size, so the window is a fixed, larger size (about 600x480) and long content scrolls; see run.md Decisions.
- Hosts tab: each host row shows the sidebar's status dot and the `HostStatus` text for non-online hosts (reuse the
  sidebar's pieces), and keeps its polling toggle.
- Label casing: Title Case for buttons and picker labels as in the rest of the app ("Busy While Output Within"
  or a reworded label; builder's call, consistent across tabs).
- No hard-coded `Color.red`/`Color.primary` for the workspace directory field; semantic styles only.

## Screenshots and hooks (G4)
- DEBUG-only hooks (same style as `TD_OPEN`, `TD_SELECT`, `TD_VIEW`): open Settings on a given tab, open the Rename
  sheet for a session, open New Session, open Copy To from Tmux Config. Names are the builder's call; document them in
  `CONTRIBUTING.md` with the existing hooks.
- `scripts/screenshots.sh` gains shots for the Settings tabs, the three sheets and Tmux Config, light and dark where the
  others have pairs, using the demo servers and fake hosts.
- Before shots (current look) are taken first, from the branch start, so the visual check can compare.

## Visual rules
Same as 004 (`DESIGN.md`, `specs/004-ui-redesign/spec.md` Visual rules): semantic colours only, system font, rows about
28 pt, SF Symbols, system selection and accent colours.

## Acceptance
- A1: All existing tests pass; new `DeckCore` code (Settings summaries, any shared text) has unit tests.
- A2: Every capability listed in the anti-goals is reachable and behaves as before (checked by the tests that exist plus
  a manual list in the checkpoint).
- A3: A grep finds no hex colours and no `Color.red`/`Color.primary`/`Color(...)` literals in the restyled views.
- A4: Screenshots exist for every restyled screen, light and dark; a visual check finds no clipped text, no icon-only
  primary actions, no large dead areas, and the screens read as one app with the main window.
- A5: `DESIGN.md` describes the new layouts; `ARCHITECTURE.md` and `CONTRIBUTING.md` updated where they become wrong;
  README images refreshed if they show a changed screen.
- A6: Tracked files stay public-safe (leak hook clean).

## Builder check answers (lead's calls, 2026-11-14)
- B1 Base: 005 rebases onto 004 if 004 changes before it merges. "No change to the main window" means no visible or
  behaviour change; extracting the sidebar's status dot and host status text (`HostRow` in `SidebarView.swift`,
  `DeckCore.HostStatus`) into a shared view used by both the sidebar and Settings is allowed.
- B2 Tmux Config size: minimum window about 900x560; both columns at least about 360 pt; the option list keeps its
  width and the file column takes the rest; the editor does not wrap (horizontal scroll, as today).
- B3 Unsaved state: the model only has `dirty` (Bool) today. The header says "Edited, not saved" (or nothing when
  clean); no change count unless it falls out of existing data for free. The file path shown is the one the window
  already shows. "Only Options Set in File", section counts with the filter on, and per-option revert keep today's
  behaviour inside the new layout.
- B4 Settings summaries: pure `DeckCore` functions taking plain values (host ids, which are enabled, `HostStatus` per
  host from `HostMonitor`, which Settings already observes; workspace count; threshold seconds; chosen terminal or
  editor name). Defined texts for the empty cases ("No hosts in ~/.ssh/config", "No workspaces for this host").
  Threshold text uses the same wording as the General picker.
- B5 Hooks: the demo servers already provide devbox and other fake hosts; hooks pick a demo session by name (as
  `TD_SELECT`). The Copy To hook opens Tmux Config on devbox, then the sheet; at least one other demo host is online.
  New shots come in light and dark pairs. Task order: hooks first, then before shots, then the restyle, then after shots.
- B6 Sheet keys: the main button keeps today's disabled rules, and Return does nothing while it is disabled. Copy To:
  pick stage main = "Review Changes", review stage main = "Overwrite N Hosts" (destructive, Return works as today),
  done stage = "Done" only (Return and Esc both close). While a copy runs, Esc cancels the way Cancel does today.
- B7 Casing: Title Case for buttons, picker labels, toggle labels and section headers; text field placeholders and
  secondary/summary lines stay sentence case (macOS convention).
- B8 A3 grep: semantic SwiftUI colours (`.red`, `.orange`, `.green`, `.secondary`, `.tint`) and existing shared helpers
  are allowed; banned are hex values, `Color(red:green:blue:)`, `Color("...")` assets and `Color.primary`/`Color.red` used
  to fake a state that a semantic style already covers.

## Left to the builder
- How the shared sheet layout is built (view, modifier, or helper).
- Exact summary texts in Settings, and whether a summary also appears in Tmux Config's file header.
- Split behaviour (fixed halves or resizable) in Tmux Config, within "both always visible".
- Hook names.

## Lead's calls (owner did not decide; check while reading)
- L1: Everything that exists stays (anti-goals list), including the search field and the "Only Options Set in File"
  control; the mockup's "Changed in file" group is not a new feature.
- L2: Button wording uses "and" instead of "&" ("Save and Apply", "Create and Open").
- L3: Copy To sheet title becomes "Copy Tmux Config".
- L4: DEBUG hooks and before/after screenshots are part of 005.
- L5: The branch starts from the 004 tip, not from `release/bora/main`.
