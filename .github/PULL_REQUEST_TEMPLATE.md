## Summary

<!-- What does this change do, and why? One or two sentences. -->

## Type of change

- [ ] Feature
- [ ] Fix
- [ ] Refactor
- [ ] Documentation / ADR
- [ ] Configuration (repositories, dependencies, versions)
- [ ] Build / CI / scripts

## Related

<!-- Issue, ADR, or linked pull requests in other repositories. -->

- Closes #
- Related PRs:

## How it was tested

<!-- Commands run, tests added, manual checks. -->

## Checklist

- [ ] The title follows Conventional Commits (`feat: …`, `fix: …`, `docs: …`)
- [ ] `make validate` passes (if `config/` changed)
- [ ] Documentation and ADRs are updated where the change affects them
- [ ] No secrets, credentials or `.env` files are committed
- [ ] Cross-repository impact is described above (contracts, gateway, infrastructure)

### Architecture quality gates (service and contract changes)

- [ ] No access to another service's database
- [ ] No reference to another service's Domain project
- [ ] Integration contracts are versioned and backward compatible
- [ ] Events are published through the Outbox, after the transaction commits
- [ ] Consumers are idempotent
