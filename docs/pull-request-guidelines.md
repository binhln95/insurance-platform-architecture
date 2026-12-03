# Pull Request Guidelines

## For authors

### Keep it small

- One logical change per pull request.
- Aim for fewer than ~400 changed lines (excluding generated code and lock files). Split larger work into a series.
- Do not mix refactoring with behaviour changes. Send the refactor first.

### Title

Use [Conventional Commits](https://www.conventionalcommits.org/), because it becomes the squash commit message:

```text
<type>(<scope>): <summary in imperative mood>

feat(underwriting): add automatic decline rules
fix(gateway): forward correlation id to subgraphs
```

Types: `feat`, `fix`, `refactor`, `docs`, `test`, `ci`, `chore`. Mark breaking changes with `!` (`feat(contracts)!: …`) and explain the migration in the description.

### Description

Fill in the [pull request template](../.github/PULL_REQUEST_TEMPLATE.md):

- **What and why.** Reviewers should not have to guess the intent.
- **How it was tested:** commands run, tests added, manual checks.
- **Cross-repository impact:** link related PRs in contracts, gateway or infrastructure, and state the merge order.
- **Screenshots or example GraphQL queries** when the API changes.

### Before requesting review

- [ ] The build and tests pass locally and in CI.
- [ ] `make validate` passes if `config/` changed.
- [ ] Docs and ADRs are updated.
- [ ] No secrets, credentials or `.env` files are committed.
- [ ] You have reviewed your own diff.

Open a **draft** pull request for early feedback, and mark it ready when the checklist is done.

## For reviewers

Review within one working day. If you cannot, say so.

Check, in this order:

1. **Boundaries.** No access to another service's database or Domain project. Shared code is limited to contracts and technical primitives.
2. **Contracts.** Integration events and GraphQL schemas stay backward compatible, or the break is versioned and planned.
3. **Reliability.** Events go through the Outbox after commit; consumers are idempotent; retries and DLQs are configured.
4. **Security.** Least-privilege IAM, no secrets in code or config, no unnecessary PII in logs or events.
5. **Correctness and tests.** Behaviour is covered by tests at the right level.
6. **Readability.** Naming, structure and comments.

Label each comment so the author knows what is blocking:

| Prefix | Meaning |
|---|---|
| *(none)* | Must be addressed before merge |
| `nit:` | Minor; author's choice |
| `question:` | Clarification; may not need a change |
| `suggestion:` | Optional improvement or follow-up |

## Merging

- At least 1 approval and all required checks green.
- The author merges, using **squash merge**, after resolving all blocking comments.
- Delete the branch after merging.
- For multi-repository changes, merge in the order stated in the description (contracts → producers → consumers → gateway/infrastructure).
