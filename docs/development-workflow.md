# Development Workflow

How to set up the platform locally and work across its repositories.

## Prerequisites

| Tool | Needed for |
|---|---|
| Git, Bash, Make | Everything in this repository |
| SSH key registered with GitHub | Cloning repositories |
| .NET 8 SDK | Services and contracts |
| Node.js (LTS) and npm | AWS CDK infrastructure |
| Docker | Running services locally |
| AWS CLI | Infrastructure work (later phases) |

The scripts work with the macOS default Bash 3.2 and need no YAML tooling.

## First-time setup

```bash
git clone git@github.com-binhln95:binhln95/insurance-platform-architecture.git
cd insurance-platform-architecture

make pull     # get the latest code of every platform repository into this folder
```

Clone URLs are built from `config/repositories.yaml` as `git@<git_host>:<organization>/<name>.git`. Here that is `git@github.com-binhln95:binhln95/<name>.git`, where `github.com-binhln95` is an SSH host alias for the personal GitHub account. On a machine without that alias, add it to `~/.ssh/config`:

```text
Host github.com-binhln95
  HostName github.com
  User git
  IdentityFile ~/.ssh/<personal-key>
```

`make pull` clones missing repositories and fast-forwards the rest, **inside this repository**. Services go under `Backend/Services/`, as set by `paths:` in `config/repositories.yaml`:

```text
insurance-platform-architecture/           ← this repository (project overview)
├── config/  docs/  scripts/  ...          ← committed here
├── Backend/                               ← ignored by .gitignore
│   └── Services/
│       ├── insurance-customer-service/    ← its own Git repository
│       ├── insurance-policy-service/
│       └── ...                            ← every repository with type: service
├── Frontend/                              ← ignored
│   └── insurance-frontend-service/        ← type: frontend
├── insurance-platform-contracts/          ← ignored
├── insurance-platform-infrastructure/     ← ignored
├── insurance-graphql-gateway/             ← ignored
└── insurance-observability-service/       ← ignored, type: observability
```

The cloned folders are listed in `.gitignore`, so `git status` here never shows service changes and service code can never be committed or pushed from this repository. Each clone is still a normal Git repository: to change a service, work and push inside its own folder.

To place another repository type in its own folder, add a line under `paths:` (for example `gateway: Backend/Gateway`) and move any existing clones there. To clone somewhere else entirely, set `WORKSPACE_DIR`. To override the clone URL prefix for one run, set `GIT_REMOTE_BASE` (for example `GIT_REMOTE_BASE=https://github.com/binhln95 make clone`).

## Daily loop

```bash
make sync                 # pull every repository, then show status
cd Backend/Services/insurance-policy-service   # its own repository
git switch -c feature/policy-cancellation
# ... change, test ...
git push -u origin feature/policy-cancellation
# open a pull request
```

- `make pull` clones anything missing, then only fast-forwards. Empty repositories are skipped until something is pushed. Repositories with uncommitted changes or diverged history are skipped and reported, never merged or rebased.
- `make status-fetch` shows which repositories are ahead of or behind their upstream.
- `make build` builds every cloned repository in dependency order.

See [branching-strategy.md](branching-strategy.md) and [pull-request-guidelines.md](pull-request-guidelines.md).

## Changes that span repositories

Make cross-repository changes in dependency order, and keep each step backward compatible:

1. **Contracts first.** Add the new or changed contract in `insurance-platform-contracts`, release a new version, and do not remove or rename existing fields.
2. **Producers next.** Update the service that publishes the event or owns the schema.
3. **Consumers after.** Update consuming services to use the new contract version.
4. **Gateway and infrastructure last**, when the services they depend on are released.

Link the related pull requests to each other in their descriptions. Each one must be mergeable and deployable on its own.

## Changing the platform configuration

| To… | Edit |
|---|---|
| Add or remove a repository | `config/repositories.yaml` |
| Declare a build or integration dependency | `config/dependencies.yaml` |
| Change the technology baseline | `config/versions.yaml` (with an ADR if significant) |

Then run `make validate` and open a pull request. The check rejects unknown repositories, invalid types, duplicates and dependency cycles.

`dependencies.yaml` describes repository and build dependencies only. It never permits one service to reference another service's domain model.

## Adding a new service repository

1. Agree the bounded context and its ownership (record an ADR if it changes the service map).
2. Create the GitHub repository using the `insurance-<context>-service` naming convention.
3. Add it to `config/repositories.yaml` with `type: service`.
4. Add its dependencies (normally `insurance-platform-contracts`) to `config/dependencies.yaml`.
5. Run `make validate`, open a pull request, and after merge run `make clone`.
