# Mosh removal: findings and follow-ups

Branch: `feature/fix-scroll`. Written 2026-12-27.

## What changed

Mouse wheel scrolling did not work over mosh, so the workbench now connects with plain ssh over Tailscale.

- `start-workbench` connects with `workbench ec2 ssh`.
- `workbench ec2 mosh` is gone.
- New boxes no longer install mosh.

## Findings

- Scrolling works over ssh, confirmed in a live session.
- No mosh references remained in the repo's tracked files before this document was added.
- Mosh has no account or cloud service, so there is nothing to cancel.
- Auto-stop still works the same way in the code: the box stops about 15 minutes after the last client disconnects. This has not been tested since the change.
- Mosh could survive laptop sleep and Wi-Fi changes. An ssh connection may freeze or drop instead. To leave a frozen session, press Enter, then type `~.`

## Cleanup

Optional. Leaving mosh installed does no harm.

- [ ] Mac: `brew uninstall mosh`
- [ ] Current dev box: `sudo apt remove mosh`
- [ ] Any Omarchy machine: `omarchy pkg drop mosh`

## Follow-ups

- [ ] Open a PR and merge `feature/fix-scroll`.
- [ ] Pull `main` on each laptop that connects to the box.
- [ ] Type `exit`, wait 15 to 20 minutes, then check that the box stopped with `workbench ec2 status`.

## Decided: no ssh keepalive settings

If a laptop sleeps or loses its network while connected, the box may stay on for a couple of extra hours before auto-stop.

We are leaving this as is, because sessions normally end with `exit` and `workbench ec2 down`, which stops the box right away.

If it becomes a problem, set `ClientAliveInterval 60` and `ClientAliveCountMax 10` in the box's ssh server config. The box then drops a connection after about 10 minutes without a reply from the laptop. Being idle at the keyboard does not count.
