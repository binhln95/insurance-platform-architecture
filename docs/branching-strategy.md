# Branching Strategy

All platform repositories use **trunk-based development with short-lived branches** (GitHub Flow).

## Branches

| Branch | Purpose | Lifetime |
|---|---|---|
| `main` | Always releasable. The only long-lived branch. | Permanent |
| `<type>/<short-description>` | One change, merged into `main` via pull request | Hours to a few days |

There are no `develop`, `release` or long-lived environment branches. Environments are chosen at deploy time by image tag (Git SHA), not by branch.

### Branch names

Use `<type>/<short-description>` in lowercase kebab-case. Add the issue number if there is one:

```text
feature/policy-cancellation
fix/duplicate-billing-event
fix/123-outbox-retry
docs/adr-005-messaging
chore/upgrade-hot-chocolate
```

| Type | Use for |
|---|---|
| `feature` | New behaviour |
| `fix` | Bug fixes |
| `refactor` | Internal change with no behaviour change |
| `docs` | Documentation and ADRs |
| `test` | Tests only |
| `ci` | Pipelines and build scripts |
| `chore` | Dependencies, configuration, housekeeping |

## Rules

- Branch from the latest `main`; keep branches small and short-lived.
- Rebase on or merge `main` to stay current. Do not keep a branch open for weeks.
- Never push directly to `main`.
- Never force-push to `main`. Force-pushing your own feature branch is fine before review starts.
- Delete the branch after merging.
- Hide unfinished work behind configuration or feature flags instead of keeping a long-running branch.

## Merging

- Merge with **squash merge**, so each pull request becomes one commit on `main`.
- The squash commit message follows [Conventional Commits](https://www.conventionalcommits.org/):

  ```text
  feat(policy): support mid-term cancellation
  fix(billing): ignore duplicate PolicyIssued events
  docs(adr): record SNS + SQS decision
  ```

## Branch protection for `main`

Configure on every repository:

- Require a pull request before merging, with at least 1 approval
- Dismiss stale approvals when new commits are pushed
- Require status checks to pass (build, tests, and `make validate` here)
- Require branches to be up to date before merging
- Require linear history
- Block force pushes and deletion

## Releases and hotfixes

- **Services and gateway:** every merge to `main` produces an image tagged with the full Git SHA. Deploy by promoting a SHA; roll back by redeploying a previous SHA.
- **Contracts:** release with Semantic Versioning tags (`v1.4.0`). A breaking change requires a new major version and a migration period.
- **Hotfixes:** use a normal `fix/…` branch from `main`, an expedited review, and the same pipeline. There is no separate hotfix branch model.
