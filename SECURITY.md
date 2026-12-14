# Security

Report vulnerabilities privately: Security tab, "Report a vulnerability". Do not open a public issue.

Include the Tmux Deck version, macOS version, install method, steps to reproduce and the impact. Never attach real host names, session names or pane contents.

Only the latest release gets fixes. We aim to reply within a week.

## In scope

- Any way to make Tmux Deck run a command on a local or remote host that the user did not ask for, for example through a crafted host alias, session name or pane path.
- Touching or killing sessions other than the one the user selected.
- Writing a config file that is not validated, or leaking host or session data.

Bugs in tmux, ssh, macOS or your machine are out of scope.
