# Babysit PR

## Waiting

Never write your own polling loop, `sleep` loop, or `gh --watch`. Use T3 Code's
`watch_pull_request` tool, one watcher per PR:

- Handle current checks and comments first (read them with `pull_request_read`
  using `include: ["checks", "threads", "comments"]`), then call
  `watch_pull_request` and end your turn.
- Set `until` to match your goal: `"checks"` when handing the ready PR to the
  user; `"merged"` only when you were explicitly authorized to merge it.
- **Only the thread that owns the PR watches it.** A delegated child task (a
  reviewer, a review round, any `delegate_task` child) never calls
  `watch_pull_request`.
- Call `unwatch_pull_request` before handing off, blocking, or asking the user
  a question. A merge or close ends the watch on its own.

A wake is news, not a merge decision: re-read live PR state with
`pull_request_read`. If a wake needs no action, end your turn silently (never
post "still waiting"). If watching fails on GitHub rate limits, check
`gh api rate_limit --jq .resources.graphql` and wait for `reset` instead of
retrying in a tight loop.

## Reviews and CI

- Act only on checks and comments newer than the latest push. Verify every bot
  finding against the code before changing anything, and separate real breaks
  from CI flakes. Read failing output with `ci_logs`; re-run flakes with
  `ci_rerun`.
- If a review bot cites repo rules (`AGENTS.md`, `CLAUDE.md`, a review config),
  read them before replying.
- Detect which review bots this repo actually runs (check runs, workflows,
  reviews). Wait only for active, non-advisory ones on the current head; never
  wait for a bot the repo does not run. Advisory bots (e.g. CodeRabbit): fix
  real bugs they catch, but never wait for them or hold a merge on them.
- Dismiss false positives or low-value asks with a written reason and resolve
  the thread with `pull_request_respond` (`leaving-pr-comments`).
- Keep the PR small: prove each fix, keep a permanent test only if it clears
  the repo's testing bar, and prefer deleting or narrowing code. If review
  fixes start growing the PR meaningfully, stop immediately and check with the
  user.

## Base branch and merge

- Run `git fetch` and check `pull_request_read` before calling the PR ready or
  merging (`watch_pull_request` alerts on conflicts, not `BEHIND`). Rebase if
  `BEHIND`, `DIRTY`, or if new base commits touch this PR's files.
- If another PR makes this one obsolete, unwatch, report it, and ask before
  closing unless closure was authorized.
- Merge (`pull_request_merge` with `expectedHeadSha`) only if explicitly
  requested; otherwise unwatch and report that the PR is ready.
