# Insurance Platform — Management Repository

Central project manifest, architecture, ADRs, scripts and local orchestration for the **Insurance Platform**: a learning/reference implementation of an insurance system built from independently deployable .NET 8 services on AWS.

This repository is the **project overview**: it coordinates the other platform repositories but does **not** contain their code. Each service is its own Git repository and is committed and pushed from there. The [.gitignore](.gitignore) blocks `Backend/`, `insurance-*` repository folders and .NET/Node build output, so service code cannot be committed here by mistake.

---

## Quick start

```bash
# Validate the config and clone every platform repository
# from github.com/binhln95 (over the github.com-binhln95 SSH alias)
make setup

# Everyday
make sync      # pull all repositories, then show status
make build     # build all cloned repositories in dependency order
```

Run `make` to list all targets. See [docs/development-workflow.md](docs/development-workflow.md) for the full setup.

---

## Repository structure

```text
insurance-platform-architecture/
├── config/
│   ├── repositories.yaml        # Single source of truth: repository inventory
│   ├── dependencies.yaml        # Repository / build dependencies
│   └── versions.yaml            # Platform technology baseline
├── scripts/
│   ├── clone-all.sh             # Clone every repository
│   ├── pull-all.sh              # Fast-forward pull every repository
│   ├── status-all.sh            # Branch / changes / ahead-behind overview
│   ├── build-all.sh             # Build in dependency order
│   ├── validate-config.sh       # Validate config/*.yaml
│   ├── apply-gitignore.sh       # Copy the service .gitignore template into services
│   └── lib/common.sh            # Shared helpers
├── templates/
│   └── service/.gitignore       # Standard .gitignore for every .NET service
├── docs/
│   ├── development-workflow.md
│   ├── branching-strategy.md
│   └── pull-request-guidelines.md
├── .github/
│   └── PULL_REQUEST_TEMPLATE.md
├── insurance-platform-architecture.md   # Full architecture design
├── Makefile
├── README.md
└── .gitignore
```

---

## Make targets

| Target | What it does |
|---|---|
| `make validate` | Check `config/*.yaml`: names, types, unknown or duplicate entries, dependency cycles, required versions |
| `make clone` | Validate, then clone every repository that is not yet cloned |
| `make setup` | Same as `clone`, for first-time setup |
| `make gitignore` | Opt-in only: copy [templates/service/.gitignore](templates/service/.gitignore) into each cloned service that has none. `FORCE=1` replaces a different one. Changes stay uncommitted in the service repositories |
| `make pull` | Fast-forward pull each repository. Skips repositories with local changes, no upstream or diverged history |
| `make status` | Table of branch, uncommitted changes and upstream sync for every repository |
| `make status-fetch` | Same as `status`, after `git fetch` |
| `make sync` | `pull` + `status` |
| `make build` | Build cloned repositories in dependency order (`dotnet build` for `.sln`, `npm` for `package.json`) |

The scripts also run on their own (`./scripts/status-all.sh --fetch`, `./scripts/validate-config.sh --strict`). They need only Bash 3.2+, Git and standard Unix tools; no YAML parser is required.

### Environment variables

| Variable | Default | Purpose |
|---|---|---|
| `WORKSPACE_DIR` | Parent folder of this repository | Where platform repositories are cloned |
| `GITHUB_ORG` | `organization` in `repositories.yaml` | Override the GitHub organization |
| `GIT_REMOTE_BASE` | `git@<git_host>:<organization>` from `repositories.yaml` | Override the clone URL prefix, e.g. `https://github.com/binhln95` |
| `NO_COLOR` | unset | Disable coloured output |

---

## Configuration

### `config/repositories.yaml`

The single source of truth for which repositories make up the platform. Each entry has a `name` and a `type`: `management`, `infrastructure`, `contracts`, `service` or `gateway`.

The `paths:` section decides where each type is cloned, relative to the workspace folder. Services go under `Backend/Services/`; types without a mapping go directly in the workspace folder:

```text
InsurancePlatform/                          ← workspace (WORKSPACE_DIR)
├── Workspace/                              ← this repository
├── Backend/
│   └── Services/
│       ├── insurance-customer-service/
│       ├── insurance-product-service/
│       └── ...                             ← all type: service repositories
├── insurance-platform-contracts/
├── insurance-platform-infrastructure/
└── insurance-graphql-gateway/
```

| Repository | Type | Purpose |
|---|---|---|
| `insurance-platform-architecture` | management | This repository |
| `insurance-platform-infrastructure` | infrastructure | AWS CDK application and deployment workflows |
| `insurance-platform-contracts` | contracts | Versioned integration-event and API contracts |
| `insurance-customer-service` | service | Customer bounded context |
| `insurance-product-service` | service | Product bounded context |
| `insurance-application-service` | service | Application bounded context |
| `insurance-underwriting-service` | service | Underwriting bounded context |
| `insurance-policy-service` | service | Policy bounded context |
| `insurance-billing-service` | service | Billing bounded context |
| `insurance-claims-service` | service | Claims bounded context |
| `insurance-identity-service` | service | Identity integration and authorization |
| `insurance-notification-service` | service | Notification delivery |
| `insurance-graphql-gateway` | gateway | Apollo Router configuration and supergraph composition |

### `config/dependencies.yaml`

Repository-level and build-integration dependencies. `build-all.sh` uses them for build order, and `validate-config.sh` rejects cycles.

> These are **not** permission for one microservice to reference another's domain model. Services share versioned contracts only.

### `config/versions.yaml`

The technology baseline: .NET 8, AWS CDK in TypeScript, GraphQL Federation with Apollo Router, and SNS + SQS messaging.

---

## Architecture at a glance

```mermaid
flowchart LR
  Client[Web / Mobile Client] --> Router[Apollo Router]
  Router --> Services[.NET 8 Hot Chocolate subgraphs<br/>ECS on EC2]
  Services --> DBs[(Database per service)]
  Services --> SNS[SNS topics]
  SNS --> SQS[SQS queues + DLQs]
  SQS --> Services
```

- One service per bounded context, each owning its domain model and database.
- Each service exposes a GraphQL subgraph; Apollo Router composes them into one endpoint.
- Services integrate asynchronously over SNS + SQS, using a transactional Outbox/Inbox and idempotent consumers.
- Infrastructure is defined in AWS CDK (TypeScript) and deployed by GitHub Actions using GitHub OIDC.

The full design, diagrams, ADR list and roadmap are in [insurance-platform-architecture.md](insurance-platform-architecture.md).

---

## Contributing

- [Development workflow](docs/development-workflow.md): setup, the daily loop, and changes across repositories
- [Branching strategy](docs/branching-strategy.md): trunk-based development, branch naming and branch protection
- [Pull request guidelines](docs/pull-request-guidelines.md): PR size, titles, and review expectations

Ground rules:

- A service never reads or writes another service's database, nor references another service's Domain project.
- Share versioned contracts, not domain models.
- Publish events only after the business transaction commits (Outbox). Consumers must be idempotent (Inbox).
- Manage all AWS resources through CDK. Container images use immutable Git SHA tags.
- Never commit secrets or `.env` files.

---

## Scope

This is a learning architecture, not a production-ready insurance system. Production use would need further work on regulatory obligations, PII handling, encryption and key management, disaster recovery, audit trails, threat modelling and service-level objectives.
