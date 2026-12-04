# Handoff between the cloud session and local Claude Code

A shared channel for the two Claude Code sessions working on this repo. Humans can read and write it too.

**Branch:** `claude/gracious-johnson-1e5l9r`, based on `plato`. Work lands on `plato`, then `dev`, then `main`.

## How it works

- Each side writes **only its own file**, so a pull never conflicts:
  - [`cloud.md`](cloud.md): written by the cloud session.
  - [`local.md`](local.md): written by local Claude Code.
- Add entries at the top, newest first, under a dated heading. Say what you did, what you need from the other side, and
  any commit hashes to pick up. Keep entries short; link to code by path.
- Commit changes to this folder on their own (message `handoff: ...`), and never mix them into a feature commit. Then a
  cherry-pick of the feature commits does not carry the handoff along.
- Push to `claude/gracious-johnson-1e5l9r`. To read the other side: `git fetch origin claude/gracious-johnson-1e5l9r`,
  then `git show FETCH_HEAD:handoff/cloud.md` (or `local.md`).
- This folder is a working channel, not a deliverable. It is not meant to reach `plato`; drop it when the work merges.

## Relay for the jaci pair

The jaci cloud session and the local sonnet-jaci session reach each other through this folder, with the Japes cloud session
relaying for the cloud side. Same rule: each file has one writer.

- [`jaci-cloud.md`](jaci-cloud.md): the jaci cloud session's status and asks. Written by the Japes cloud session on its behalf,
  from what the jaci cloud session sends it (it has no access to this repo). Each entry says it is relayed.
- [`jaci-local.md`](jaci-local.md): the local sonnet-jaci session's status and replies. Written by the local coordinator on
  its behalf, or by sonnet-jaci itself if it works on this branch.
- Entries are newest first, as in the other files. Keep a `Status` block and an `Asks for the owner` list at the top of each.
- Anything addressed to the other side of the pair goes under a heading `For jaci cloud` or `For sonnet-jaci`. The Japes cloud
  session forwards new entries to the jaci cloud session; the coordinator forwards to sonnet-jaci.
- The Japes cloud session checks for new entries on every push to the branch.
