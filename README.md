# Insurance Platform — Management Repository

Central project manifest, architecture, ADRs, scripts and local orchestration for the **Insurance Platform**: a learning/reference implementation of an insurance system built from independently deployable .NET 8 services on AWS.

This repository is the **project overview**. `make pull` brings the latest code of every platform repository **into this folder**, with services under `Backend/Services/`, so the whole project can be browsed in one place. That code is hidden by [.gitignore](.gitignore): it is never committed or pushed from this repository. Each service is its own Git repository and is committed and pushed from its own folder.

---

## Repositories

Every repository lives under [github.com/binhln95](https://github.com/binhln95). The list below matches [config/repositories.yaml](config/repositories.yaml), which the scripts read.

### Platform

| Repository | Type | Local folder | Purpose |
|---|---|---|---|
| [insurance-platform-architecture](https://github.com/binhln95/insurance-platform-architecture) | management | `./` (this repository) | Manifest, architecture, ADRs, scripts and docs |
| [insurance-platform-infrastructure](https://github.com/binhln95/insurance-platform-infrastructure) | infrastructure | `insurance-platform-infrastructure/` | AWS CDK application and deployment workflows |
| [insurance-platform-contracts](https://github.com/binhln95/insurance-platform-contracts) | contracts | `insurance-platform-contracts/` | Versioned integration-event and API contracts |
| [insurance-graphql-gateway](https://github.com/binhln95/insurance-graphql-gateway) | gateway | `insurance-graphql-gateway/` | Apollo Router configuration and supergraph composition |
| [insurance-observability-service](https://github.com/binhln95/insurance-observability-service) | observability | `insurance-observability-service/` | Local monitoring stack (Grafana, Prometheus, Loki, Alloy) for the platform's Docker containers |

### Backend services

Cloned under `Backend/Services/`. One service per bounded context, each with its own database.

| Repository | Purpose |
|---|---|
| [insurance-customer-service](https://github.com/binhln95/insurance-customer-service) | Customer bounded context |
| [insurance-product-service](https://github.com/binhln95/insurance-product-service) | Product bounded context |
| [insurance-quotation-service](https://github.com/binhln95/insurance-quotation-service) | Quotation bounded context |
| [insurance-underwriting-service](https://github.com/binhln95/insurance-underwriting-service) | Underwriting bounded context |
| [insurance-policy-service](https://github.com/binhln95/insurance-policy-service) | Policy bounded context |
| [insurance-billing-service](https://github.com/binhln95/insurance-billing-service) | Billing bounded context |
| [insurance-claims-service](https://github.com/binhln95/insurance-claims-service) | Claims bounded context |
| [insurance-identity-service](https://github.com/binhln95/insurance-identity-service) | Identity integration and authorization |
| [insurance-notification-service](https://github.com/binhln95/insurance-notification-service) | Notification delivery |

### Frontend

Cloned under `Frontend/`.

| Repository | Purpose |
|---|---|
| [insurance-frontend-service](https://github.com/binhln95/insurance-frontend-service) | Web frontend; calls the platform only through the GraphQL gateway |

---

## Quick start

```bash
# Get the latest code of every platform repository from github.com/binhln95
# (clones what is missing, pulls the rest) into Backend/Services/ etc.
make pull

# Everyday
make sync      # pull, then show status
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
│   ├── deployment.md
│   ├── branching-strategy.md
│   └── pull-request-guidelines.md
├── .github/
│   └── PULL_REQUEST_TEMPLATE.md
├── insurance-platform-architecture.md   # Full architecture design
├── Makefile
├── README.md
├── .gitignore
│
│   Filled by `make pull`, ignored by Git (never committed or pushed from here):
├── Backend/
│   └── Services/
│       ├── insurance-customer-service/
│       ├── insurance-product-service/
│       └── ...                          # every type: service repository
├── Frontend/
│   └── insurance-frontend-service/      # type: frontend
├── insurance-platform-contracts/
├── insurance-platform-infrastructure/
├── insurance-graphql-gateway/
└── insurance-observability-service/
```

---

## Make targets

| Target | What it does |
|---|---|
| `make validate` | Check `config/*.yaml`: names, types, unknown or duplicate entries, dependency cycles, required versions |
| `make clone` | Validate, then clone every repository that is not yet cloned |
| `make setup` | Same as `clone`, for first-time setup |
| `make gitignore` | Opt-in only: copy [templates/service/.gitignore](templates/service/.gitignore) into each cloned service that has none. `FORCE=1` replaces a different one. Changes stay uncommitted in the service repositories |
| `make pull` | Get the latest code of every repository: clone missing ones, then fast-forward pull. Skips repositories with local changes or diverged history |
| `make status` | Table of branch, uncommitted changes and upstream sync for every repository |
| `make status-fetch` | Same as `status`, after `git fetch` |
| `make sync` | `pull` + `status` |
| `make build` | Build cloned repositories in dependency order (`dotnet build` for `.sln`, `npm` for `package.json`) |

The scripts also run on their own (`./scripts/status-all.sh --fetch`, `./scripts/validate-config.sh --strict`). They need only Bash 3.2+, Git and standard Unix tools; no YAML parser is required.

### Environment variables

| Variable | Default | Purpose |
|---|---|---|
| `WORKSPACE_DIR` | This repository | Where platform repositories are cloned |
| `GITHUB_ORG` | `organization` in `repositories.yaml` | Override the GitHub organization |
| `GIT_REMOTE_BASE` | `git@<git_host>:<organization>` from `repositories.yaml` | Override the clone URL prefix, e.g. `https://github.com/binhln95` |
| `NO_COLOR` | unset | Disable coloured output |

---

## Configuration

### `config/repositories.yaml`

The single source of truth for which repositories make up the platform (see [Repositories](#repositories)). Each entry has a `name` and a `type`: `management`, `infrastructure`, `contracts`, `service`, `gateway`, `frontend` or `observability`.

The `paths:` section decides where each type is cloned inside this repository: `service` goes under `Backend/Services/`, `frontend` under `Frontend/`, and types without a mapping go in the repository root. Every clone is covered by `.gitignore`.

To add a repository: add it here (and to `config/dependencies.yaml` if it depends on another), run `make validate`, then `make pull`.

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
- [Deployment](docs/deployment.md): AWS runtime architecture, the first deployment, and releasing each service on its own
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
