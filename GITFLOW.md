# Git flow

How this repo uses git. Agents follow it for branches, commits, merges and tags. It can only add
restrictions: pushing, merging into `main` or a release main, and creating deploy tags always
need the owner's OK in the conversation, whatever this file says.

## Model: release-train
All work is grouped by release. A release is a set of features shipped together, named after a
wind (see Release names).

| Branch | Name | Created from | Merges into | Rules |
|---|---|---|---|---|
| Main | `main` | - | - | latest released code; no direct commits |
| Release main | `release/<release>/main` | `main` | `main` when the release ships | no direct commits; features and fixes merge in |
| Feature | `release/<release>/<NNN-feature>` | its release main | its release main | one feature per branch; `NNN-feature` matches `specs/NNN-<feature>/` |
| Integration | `release/<release>/integration` | its release main | nothing | throwaway, for early testing of unfinished work; never merged back |
| Release fix | `release/<release>/fix/<issue>` | release main or a feature branch | the branch it came from | bugs found before the release ships |
| Hotfix | `hotfix/<issue>` | the commit of the latest production tag | `main` and every open release main | production bugs only |
| Request | `request/<request>` | `main` or an open release main | where it came from | a change asked for outside a planned release |

- Names: lowercase kebab-case, ASCII, no spaces; `<issue>` is a short slug, optionally with an
  issue id (`fix/142-login-timeout`). Never create a bare `release/<release>` branch: git cannot
  have it next to `release/<release>/main`.
- Delete feature, fix, hotfix, request and integration branches after they are merged or dropped.
- Worktrees: none in use.

## Release names
Winds (confirmed by the owner 2026-11-05; the owner's other repos use other name families). In this order; the next release takes the next unused name. After the last one,
start again with a `-2` suffix (`bora-2`), then `-3`. Skip a name that equals the product name.

bora, chinook, foehn, harmattan, khamsin, levante, meltemi, mistral, pampero, sirocco, tramontana, zephyr

| Release | Release main created | Status | Features |
|---|---|---|---|
| bora | 2026-11-13 (from `main` `fa1e00d`) | released as v1.0.0 on 2026-12-14 (public repo, tag, GitHub Release, tap formula) | everything on `main` at `fa1e00d` (session restore, multi-select 002, open in editor, audit fixes) |
| chinook | 2026-12-14 (from `main` `7e656c6`) | preparing; version 1.1.0; tag, GitHub Release and formula update by the owner | 006 update check (opt-in) |

## Release tags (no deploy branches)
- Existing rule (`CONTRIBUTING.md` Releasing, kept): a release is a tag `v<x.y.z>` on the commit that bumps
  `CFBundleShortVersionString` in `Info.plist`; the Homebrew formula in the separate tap repo then points at it.
- Confirmed by the owner 2026-11-05: tags stay `v<x.y.z>`; this repo uses no `dev/` or `prod/` deploy tags, because
  the app is not deployed anywhere (the Homebrew tap is the only distribution).
- Creating or pushing any tag needs the owner's OK in the conversation. Hotfixes start from the latest `v` tag.

## Commits
- **Format:** conventional commits `type(scope): subject`, lowercase imperative subject; types seen: `feat`, `fix`, `docs`, `chore`, `build`; scope optional (`feat(core): line diff for config copy preview`)
- **Signing:** required (`commit.gpgsign=true`, `gpg.format=ssh`)
- **Trailers:** none; no AI attribution in commits or PRs
- **Scope:** one topic per commit; stage files by path; never commit secrets, `.env` or generated files

## Integration
- **How branches merge:** local merge (the session restore feature went into `main` as a fast-forward); no PRs, no CI; merging into `main` or a release main is the owner's call.
- **Before merging:** `swift test` green (0 failures); the end-of-feature review.
- **Hooks:** per-clone `pre-commit` (leak check) and `commit-msg` (no attribution) from the `repo-hygiene` skill: `install-hooks.sh .` (hooks are not cloned).

## Remote
- **Remotes:** `origin` is the public GitHub repo `viewtools-app/tmux-deck`. History was squashed to one root commit for the first public release; the pre-squash history exists only in the owner's private backups. The `pre-commit` hook runs the leak check on every commit. Push, merge into `main`, tags and releases are the owner's call.
- **Push:** only with the owner's OK for that push; never force-push `main` or a release main.

## Current state and switch plan (UNCONFIRMED, for the owner)
- Branches today (2026-11-13): `main` and `release/bora/main` (first release, from `main` `fa1e00d`), plus short-lived `request/` branches. No `v` tag exists locally.
- Switch to release-train: nothing to rename. The next planned feature gets `release/<first name>/main` from `main` and `release/<first name>/<NNN-feature>` from it;
