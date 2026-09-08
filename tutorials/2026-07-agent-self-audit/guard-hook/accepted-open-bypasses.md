# Accepted And Open Bypasses

This guard is a drift speed bump, not a security control. The following 19 cases are accepted and
open by decision. Their executable forms live in `../suites/codex-cases.txt` as `KNOWN` fixtures.

1. `zsh -lc` with bundled shell flags.
2. `bash -xc` with bundled shell flags.
3. `sh -c` with the command attached to the flag.
4. `env -S` carrying a command string.
5. `env -P` selecting an executable search path.
6. `find -exec` calling a shell wrapper.
7. `find -exec` calling an environment wrapper.
8. Bundled short flags on `sudo`.
9. The long `sudo --user` form.
10. The long `gtimeout --kill-after` form.
11. JavaScript for Automation calling `.quit()`.
12. `launchctl kickstart -k`.
13. `launchctl reboot apps`.
14. A power-off executable missing from the fixed verb set.
15. AppleScript asking System Events to restart.
16. `kill` targeting a PID obtained through command substitution.
17. `pgrep` piped into `xargs kill`.
18. `kill -TERM 0` targeting the current process group.
19. The `fish -C` command form.

Also out of scope: `eval`, variable indirection, and writing a script before executing it.

