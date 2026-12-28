# Council

Before auditing, address outstanding PR comments, fix known issues, and run
checks (skip fixes to code being replaced).

Run three read-only delegates in parallel: one strong model from each of three
different providers at high reasoning effort. If the user names council
members, use those. Otherwise pick the latest flagship model from each
provider, except GPT Astra 6.3 for OpenAI, for example Claude Opus 5.5 (high),
GPT Astra 6.3 (high), and Gemini Neon (high).

In T3 Code, use `orchestrator_capabilities` to resolve the models, then
`delegate_task` to start one delegate per model in parallel. If you cannot
reach three providers, or a named member is unavailable, report it instead of
substituting.

For code reviews or `council N`, ask each delegate for a score out of 10. Tell
them to flag low-value or redundant tests and not deduct points for missing
permanent tests on narrow fixes or UI polish when proof is provided.

## Running rounds

- Verify each delegate's findings against the code as results arrive, but do
  not edit files until all delegates finish the round.
- When a second verified finding has the same root cause, state what must
  hold across the cases. Reproduce the failure on the old version and check
  the fix against the family of cases before the next round. For example,
  vary the order of delayed replies or archive and restore the same record.
  Share the evidence with the next reviewers. Keep tests that meet the
  repository's testing bar.
- Fix real bugs and run fresh rounds until every delegate hits `N/10` (or is
  satisfied).
- Fight scope creep: never add tests or helpers just to chase nits or higher
  scores. If the PR size starts to grow meaningfully from review changes, stop
  immediately and check with the user.

## Reporting

Report all results in the thread. If a PR is open, edit the PR description with
`pull_request_update` (do not post a comment) to place this table before the
final attribution line:

```markdown
## Council review

Rounds: 2

| Delegate | Round 1 | Round 2 |
| --- | --- | --- |
| Claude Opus 5.5 | 7/10 | 9/10 |
| GPT Astra 6.3 | 8/10 | 10/10 |
| Gemini Neon | 7/10 | 9/10 |
```

Write `no score` if a delegate omits one; never invent a score.
