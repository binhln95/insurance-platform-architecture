# Deployment

How the platform is deployed to AWS, across its repositories: what each repository owns, the order of the
first deployment, and how a service is released on its own afterwards.

This is the overview. The step-by-step details and the source files live in each repository's own `DEPLOYMENT.md`:

| Repository | Guide covers |
|---|---|
| `insurance-platform-infrastructure` | CDK app, platform stacks, first deployment, shared deploy script and workflows |
| `insurance-identity-service` | `deploy/` descriptor and deploy workflow of Identity |
| `insurance-customer-service` | `deploy/` descriptor and deploy workflow of Customer |
| `insurance-graphql-gateway` | Gateway image, routing to internal services, deploy workflow |

Scope today: the `dev` environment, with Identity, Customer and the GraphQL gateway.

---

## 1. Runtime architecture (dev)

All services run on **one EC2 instance** in an ECS cluster. Each service is its **own ECS service, in its own container**.

```mermaid
flowchart LR
  Internet((Internet)) -->|HTTP :80| GW
  subgraph EC2["EC2 instance — ECS cluster insurance-dev (Elastic IP, public subnet)"]
    GW["gateway<br/>Apollo Router :4000<br/>host port 80"]
    ID["identity :8080"]
    CU["customer :8080"]
    GW -->|"Service Connect<br/>http://identity:8080/graphql"| ID
    GW -->|"Service Connect<br/>http://customer:8080/graphql"| CU
    CU -.->|JWKS| ID
  end
  subgraph Data["Isolated subnets"]
    RDS[("RDS PostgreSQL 16<br/>databases: identity, customer")]
  end
  ID -->|TLS 5432| RDS
  CU -->|TLS 5432| RDS
```

- **The gateway is the only public service.** It is published on port 80 of the instance, and it routes each
  subgraph to the internal services by their ECS Service Connect names.
- **Identity and Customer have no public port.** Other containers reach them as `http://identity:8080` and
  `http://customer:8080`.
- **Each service owns its database** (`identity`, `customer`) on one shared RDS server.

| Decision | Choice | Why |
|---|---|---|
| Compute | ECS on one EC2 `t3.medium` (Auto Scaling group of 1) | ECS on EC2, per [the architecture](../insurance-platform-architecture.md#8-aws-infrastructure). The instance holds 3 containers and their Service Connect proxies. |
| Network mode | `bridge` | `awsvpc` needs one network interface per task, more than a small instance has. Without a NAT Gateway, those tasks also could not pull images. |
| Service-to-service | ECS Service Connect | Stable internal names. No IP addresses or host ports are configured anywhere. |
| Public entry | Host port 80 + Elastic IP | No ALB, to save cost. The address survives instance replacement. |
| Database | One RDS `db.t4g.micro`, one logical database per service | Managed backups, and the data lives apart from the instance. |
| Egress | Public subnet, **no NAT Gateway** | Cost. RDS stays in isolated subnets. |
| Secrets | Secrets Manager | ECS injects the values at container start. They never appear in templates, yaml files or GitHub. |
| CI → AWS | GitHub OIDC | No stored AWS keys. Each role trusts only the `main` branch of one repository. |

## 2. Who owns what

```mermaid
flowchart TB
  subgraph Infra["insurance-platform-infrastructure (CDK)"]
    P["Platform stacks<br/>Ecr · GithubOidc · Network · Database · Compute"]
    S["Service stacks — first deployment<br/>Identity · Customer · Gateway<br/>ECS service + placeholder, roles, log group, deploy role"]
    X["scripts/deploy-service.sh<br/>+ reusable workflow deploy-service.yml"]
  end
  SSM[("SSM Parameter Store<br/>/insurance/&lt;env&gt;/...")]
  subgraph Svc["Each service repository"]
    D["deploy/service.yaml<br/>deploy/environments/&lt;env&gt;.yaml"]
    W[".github/workflows/deploy.yml"]
  end
  P -- writes --> SSM
  S -- writes --> SSM
  W -- calls --> X
  X -- reads --> D
  X -- reads --> SSM
  X -- "register task definition,<br/>update ECS service" --> ECS[(ECS service)]
```

| | Infrastructure repository | Service repository |
|---|---|---|
| VPC, security groups, RDS, ECS cluster, EC2 instance, ECR | ✔ | |
| ECS **service**: desired count, deployment settings, Service Connect name, public port | ✔ (created once) | |
| Execution role, task role, log group, secrets | ✔ | |
| GitHub OIDC deploy role of each service | ✔ | |
| ECS **task definition**: image, memory, entry point, environment variables, secret references | | ✔ `deploy/` |
| Building, pushing and rolling out a version | | ✔ `deploy.yml` |

### The contract between them: SSM parameters

The infrastructure publishes everything a service needs to deploy. A service's
`deploy/environments/<env>.yaml` references these values as `{{ssm:/insurance/...}}`, and the deploy
script resolves them at deploy time.

| Parameter | Value |
|---|---|
| `/insurance/<env>/platform/cluster-name` | ECS cluster |
| `/insurance/<env>/platform/public-ip` | Elastic IP (gateway address) |
| `/insurance/<env>/platform/database/{host,port,secret-arn}` | Shared RDS server and its master secret ARN |
| `/insurance/<env>/<service>/{execution-role-arn,task-role-arn,log-group}` | Per service, used by every revision |
| `/insurance/<env>/identity/jwt-signing-key-secret-arn` | Identity's token signing key |

Only secret **ARNs** pass through yaml files and the deploy script. ECS reads the secret **values** when a
container starts, using the service's execution role.

## 3. Naming

| Thing | Pattern | Example |
|---|---|---|
| CloudFormation stack | `Insurance-<env>-<Name>` | `Insurance-dev-Customer` |
| ECS cluster | `insurance-<env>` | `insurance-dev` |
| ECS service / Service Connect name | `<service>` | `customer` → `http://customer:8080` |
| Task definition family | `insurance-<env>-<service>` | `insurance-dev-customer` |
| ECR repository | `insurance/<service>` | `insurance/customer` |
| Image tag | commit SHA, 12 characters, immutable | `337820198f9d` |
| Log group | `/insurance/<env>/<service>` | `/insurance/dev/customer` |
| Deploy role (GitHub OIDC) | `insurance-<env>-deploy-<service>` | `insurance-dev-deploy-customer` |
| Secret | `insurance/<env>/...` | `insurance/dev/rds/master` |

## 4. First deployment, end to end

### Prerequisites

| Tool | Needed for |
|---|---|
| AWS CLI v2, administrator credentials, region `ap-southeast-1` | CDK bootstrap and the first deploy |
| Node.js 20+ and npm | CDK app |
| Docker, `jq`, `yq` v4 (`brew install yq`) | Deploying a service from a workstation (optional; CI has them) |

Each repository also needs the GitHub repository variable `AWS_ACCOUNT_ID`.

### Order

```mermaid
flowchart LR
  A["1 · Infrastructure<br/>cdk bootstrap<br/>cdk deploy --all"] --> B["2 · Identity<br/>Deploy workflow"]
  B --> C["3 · Customer<br/>Deploy workflow"]
  C --> D["4 · Gateway<br/>Deploy workflow"]
  D --> E["5 · Smoke test<br/>http://&lt;ip&gt;/graphql"]
```

1. **Infrastructure** (`insurance-platform-infrastructure`). See its `DEPLOYMENT.md`.
   ```bash
   npm ci
   npx cdk bootstrap          # once per account and region
   npx cdk deploy --all       # about 15–20 minutes, mostly RDS
   ```
   This step creates the platform, plus the three ECS services running a placeholder container. Check it with
   `curl http://<PublicIp>/`, which should answer `gateway: placeholder ...`.
2. **Identity.** Deploy it from its own repository: Actions → **Deploy** → Run workflow. Identity goes first,
   because Customer downloads token signing keys from it.
3. **Customer.** Same as Identity, from its own repository.
4. **Gateway.** Same, from its own repository. It goes last, because it routes to both services.
5. **Smoke test.**
   ```bash
   IP=$(aws ssm get-parameter --name /insurance/dev/platform/public-ip --query Parameter.Value --output text)
   curl -s http://$IP/graphql -H 'content-type: application/json' -d '{"query":"{ __typename }"}'
   ```

Optional: for CDK deploys from GitHub Actions, run `npx cdk deploy Insurance-dev-GithubOidc` from a
workstation, then use the infrastructure repository's **CDK deploy** workflow.

## 5. Releasing a service

Once a service is set up, it releases **on its own**, without touching other services:

```mermaid
sequenceDiagram
  participant Dev as Developer
  participant GH as Service repo (GitHub Actions)
  participant AWS as AWS (ECR, SSM, ECS)
  Dev->>GH: push to main
  GH->>GH: CI: build + tests (Identity, Customer)
  GH->>GH: Deploy: call infrastructure's deploy-service.yml
  GH->>AWS: assume insurance-dev-deploy-<service> (OIDC)
  GH->>AWS: build linux/amd64 image, push insurance/<service>:<sha>
  GH->>AWS: read {{ssm:...}}, register task definition
  GH->>AWS: update ECS service, wait until stable
  AWS-->>GH: COMPLETED, or circuit-breaker rollback (job fails)
```

- **Trigger.** For Identity and Customer, a deploy runs after CI passes on `main`. For the gateway, it runs
  on every push to `main`. Any of them can also be started by hand with Actions → Deploy → Run workflow.
- **Downtime.** Identity and Customer start the new task before they stop the old one, so there is no
  downtime. The gateway holds port 80, so its old task stops first, which costs a few seconds.
- **Failure.** If the new version does not stay up, the ECS circuit breaker rolls back to the previous
  revision, and the deploy job fails.
- **From a workstation.** Run `../insurance-platform-infrastructure/scripts/deploy-service.sh . dev` from
  inside the service repository. Add `RENDER_ONLY=1` to print the task definition without deploying it.

## 6. Making changes

| Change | Repository | How |
|---|---|---|
| A service's image, memory, environment variables, secret references | That service | Edit `deploy/`, then push to `main` |
| Subgraph URLs, CORS origin, router config | Gateway | Edit `deploy/environments/<env>.yaml` or `router/`, then push |
| Instance type, database, network | Infrastructure | `npx cdk deploy <stack>` |
| A service's ECS service settings (desired count, Service Connect, public port) | Infrastructure, then the service | Deploy the service stack, **then redeploy the service** (see below) |
| A new secret for a service | Infrastructure, then the service | Create it, grant it to the service, publish its ARN to SSM, then reference it in the service's environment yaml |
| A new service | Infrastructure, then the new repository | Add a stack using `PlatformService` and deploy it. Then add `deploy/` and `deploy.yml` to the new repository |
| A new subgraph behind the gateway | Infrastructure, the new service, then the gateway | Expose the service internally, deploy it, add it to the supergraph and `override_subgraph_url`, then deploy the gateway |

> ⚠️ CloudFormation does not know about the task definition revisions that services deploy. If you change
> the ECS service of a service stack and deploy that stack, the service goes back to the placeholder task
> definition. Redeploy the service from its repository right after.

The gateway's public port is set in two places, which must match:

- `gateway.publicPort` in the infrastructure config, which opens the security group;
- `container.hostPort` in the gateway's `deploy/environments/<env>.yaml`.

## 7. Operating

```bash
aws logs tail /insurance/dev/<service> --follow           # application + Service Connect logs

aws ecs describe-services --cluster insurance-dev --services identity customer gateway \
  --query "services[].[serviceName,runningCount,deployments[0].rolloutState]" --output table

TASK=$(aws ecs list-tasks --cluster insurance-dev --service-name <service> --query 'taskArns[0]' --output text)
aws ecs execute-command --cluster insurance-dev --task "$TASK" --container <service> --interactive --command sh

aws ssm start-session --target <instance-id>                # shell on the instance; no SSH port is open
```

| Symptom | Likely cause |
|---|---|
| Deploy fails with `ParameterNotFound` | The service stack is not deployed, or the environment yaml references a wrong parameter |
| Task stops with `unable to pull secrets` | The secret is not granted to the service's execution role in the infrastructure |
| Task stops with `CannotPullContainerError` / `exec format error` | The image was not built for `linux/amd64` |
| Deploy fails: the service still runs the previous revision | The new version crashed and the circuit breaker rolled back. Read the service's logs |
| Gateway logs `error sending request ... identity:8080` | Identity is down, or it is not exposed through Service Connect |
| `curl http://<ip>/` times out | The ingress CIDR does not include your IP, or the gateway task is not running |

## 8. Known limitations

- **One instance, one availability zone for compute, no HTTPS.** This is fine for a learning dev
  environment. Add an ALB with TLS before real users or tokens go through the gateway, and restrict the
  ingress CIDR while testing.
- **Migrations run at service startup.** Move them to a one-off task before running more than one copy of
  a service.
- **Shared RDS server and master user.** Database ownership per service holds at the logical level only.
- **JWT mismatch (application code).** Identity signs tokens with HS256 and serves no JWKS. Customer accepts
  only RS256 tokens whose keys it downloads from Identity. Authenticated calls to Customer fail until this
  is fixed in Identity.

## 9. Cost (ap-southeast-1, approximate)

EC2 `t3.medium` + 30 GiB ≈ $41 · RDS `db.t4g.micro` + 20 GiB ≈ $20 · Elastic IP ≈ $4 · logs, secrets,
ECR ≈ a few dollars. That comes to **about $65–70 per month**. There is no NAT Gateway and no ALB. Set an AWS
Budget. `npx cdk destroy --all` in the infrastructure repository removes everything except the ECR
repositories and a final RDS snapshot.
