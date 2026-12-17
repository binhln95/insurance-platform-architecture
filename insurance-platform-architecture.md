# Insurance Platform — Architecture Design

> **Status:** Proposed reference architecture  
> **Backend:** .NET 8  
> **GraphQL:** Hot Chocolate subgraphs + Apollo Federation / Apollo Router  
> **Cloud:** AWS  
> **Compute:** Amazon ECS on EC2  
> **Messaging:** Amazon SNS + Amazon SQS  
> **Infrastructure as Code:** AWS CDK (TypeScript)  
> **CI/CD:** GitHub Actions + GitHub OIDC  
> **Repository strategy:** Multi-repository

---

## 1. Goals and architectural principles

The project is a learning/reference implementation of an insurance platform built with independently deployable services. It should demonstrate sound domain boundaries, asynchronous integration, GraphQL federation, infrastructure automation, and practical CI/CD.

### Goals

- Separate insurance capabilities into bounded contexts and independently deployable services.
- Keep each service responsible for its own domain model and persistence.
- Expose service-owned GraphQL subgraphs and compose them through Apollo Router.
- Use asynchronous integration events for cross-service workflows.
- Provision AWS resources through CDK rather than manual console configuration.
- Build and release services independently from infrastructure.
- Keep the initial environment cost-conscious without pretending that AWS hosting is free.

### Core principles

1. **Database per service:** a service owns its data. Other services must not query or update its database directly.
2. **Bounded-context autonomy:** do not share domain entities or aggregates across services.
3. **Contract-first integration:** share versioned integration contracts, not internal domain models.
4. **Eventual consistency:** cross-service workflows are coordinated through events and explicit process state.
5. **Reliable event delivery:** use transactional Outbox/Inbox and idempotent consumers.
6. **Independent deployment:** a service release should not require redeploying unrelated services.
7. **Infrastructure as code:** AWS resources are managed through CDK.
8. **Security by default:** use least-privilege IAM, GitHub OIDC, and managed secret storage.

---

## 2. High-level architecture

```mermaid
flowchart TB
    Client[Web / Mobile Client]
    Router[Apollo Router]
    subgraph Services[Application services — ECS on EC2]
      Customer[Customer Service\n.NET 8 + Hot Chocolate]
      Product[Product Service\n.NET 8 + Hot Chocolate]
      Application[Application Service\n.NET 8 + Hot Chocolate]
      Underwriting[Underwriting Service\n.NET 8 + Hot Chocolate]
      Policy[Policy Service\n.NET 8 + Hot Chocolate]
      Billing[Billing Service\n.NET 8 + Hot Chocolate]
      Claims[Claims Service\n.NET 8 + Hot Chocolate]
      Identity[Identity Service]
      Notification[Notification Service]
    end
    subgraph Messaging[Asynchronous messaging]
      Topics[SNS Topics]
      Queues[SQS Queues + DLQs]
    end
    subgraph Data[Service-owned persistence]
      DB1[(Customer DB)]
      DB2[(Product DB)]
      DB3[(Application DB)]
      DB4[(Underwriting DB)]
      DB5[(Policy DB)]
      DB6[(Billing DB)]
      DB7[(Claims DB)]
    end
    Client --> Router
    Router --> Customer
    Router --> Product
    Router --> Application
    Router --> Underwriting
    Router --> Policy
    Router --> Billing
    Router --> Claims
    Customer --> DB1
    Product --> DB2
    Application --> DB3
    Underwriting --> DB4
    Policy --> DB5
    Billing --> DB6
    Claims --> DB7
    Services --> Topics
    Topics --> Queues
    Queues --> Services
```

### Runtime components

| Component | Responsibility |
|---|---|
| Application Load Balancer | Public HTTP(S) entry point and routing to Apollo Router |
| Apollo Router | Composes and routes requests to GraphQL subgraphs |
| Hot Chocolate subgraphs | Expose service-owned GraphQL schemas |
| ECS Cluster | Runs containerized workloads |
| EC2 Auto Scaling Group | Supplies compute capacity to ECS |
| ECS Capacity Provider | Connects ECS scheduling to EC2 capacity and scaling |
| ECR | Stores immutable container images |
| SNS | Publishes/fans out integration events |
| SQS | Buffers messages independently for each consumer |
| DLQ | Holds messages that exceed retry policy |
| Databases | Persist data owned by individual services |
| CloudWatch | Logs, metrics, alarms and operational visibility |
| SSM Parameter Store / Secrets Manager | Stores configuration secrets and credentials |

---

## 3. Business services and bounded contexts

The initial service boundaries are:

| Service | Main responsibility | Example concepts |
|---|---|---|
| Customer | Customer identity and profile data used by insurance workflows | Customer, ContactDetails, Address |
| Product | Insurance product catalogue and product configuration | Product, Coverage, Benefit, PremiumRule |
| Application | Customer's request to purchase an insurance product | Application, Applicant, ApplicationStatus |
| Underwriting | Risk assessment and eligibility decision | UnderwritingCase, RiskFactor, Decision |
| Policy | Contract lifecycle after an application is accepted | Policy, InsuredParty, CoveragePeriod |
| Billing | Premium invoices, collections, refunds and outstanding balances | Invoice, Payment, Receivable |
| Claims | Claim registration, assessment and settlement | Claim, ClaimAssessment, Settlement |
| Identity | Authentication, authorization and user identity integration | User, Role, Permission |
| Notification | Delivery of email/SMS/push notifications | Notification, Template, DeliveryAttempt |
| GraphQL Gateway | Unified GraphQL entry point; not an insurance business domain | Supergraph schema, routing configuration |

These are initial boundaries for a reference project, not a claim that every production insurer must use exactly this decomposition. A service should be split or merged based on domain ownership, change cadence, scaling, and team boundaries.

### Domain ownership rules

- A service owns its aggregates, entities, value objects, repositories, and database schema.
- Other services refer to its data through stable identifiers and published contracts.
- A service must not import another service's Domain project.
- Cross-context reads should use APIs, GraphQL composition, read models, or replicated data—not direct database access.
- Shared NuGet packages should contain technical primitives or integration contracts only. Avoid a shared package that becomes a distributed monolith.

---

## 4. GitHub organization and repository strategy

Use a multi-repository model under an organization such as `insurance-platform`.

### Repositories

| Repository | Purpose |
|---|---|
| `insurance-platform-architecture` | Central project manifest, architecture, ADRs, scripts and local orchestration |
| `insurance-platform-infrastructure` | AWS CDK application and infrastructure deployment workflows |
| `insurance-platform-contracts` | Versioned integration-event and API contracts |
| `insurance-customer-service` | Customer bounded context |
| `insurance-product-service` | Product bounded context |
| `insurance-quotation-service` | Quotation bounded context |
| `insurance-underwriting-service` | Underwriting bounded context |
| `insurance-policy-service` | Policy bounded context |
| `insurance-billing-service` | Billing bounded context |
| `insurance-claims-service` | Claims bounded context |
| `insurance-identity-service` | Identity integration and authorization capabilities |
| `insurance-notification-service` | Notification delivery |
| `insurance-graphql-gateway` | Apollo Router configuration and supergraph composition assets |
| `insurance-frontend-service` | Web frontend of the system; calls the platform through Apollo Router |
| `insurance-observability-service` | Local monitoring stack (Grafana, Prometheus, Loki, Alloy) for the platform's Docker containers |

### Management repository

The management repository coordinates the collection of repositories. It does **not** contain service business source code.

```text
insurance-platform-architecture/
├── repositories/
│   ├── repositories.yaml
│   ├── dependencies.yaml
│   └── versions.yaml
├── architecture/
│   ├── overview.md
│   ├── business-domains.md
│   ├── communication.md
│   ├── security.md
│   ├── c4/
│   └── adr/
├── environments/
│   ├── local.yaml
│   ├── dev.yaml
│   └── prod.yaml
├── scripts/
│   ├── clone-all.sh
│   ├── pull-all.sh
│   ├── status-all.sh
│   ├── build-all.sh
│   └── deploy-all.sh
├── local-development/
│   ├── docker-compose.yaml
│   └── .env.example
└── README.md
```

Use a repository manifest and scripts to clone, pull, inspect and build all repositories. Do not use Git submodules as the default coordination mechanism; they add pointer-update and workflow overhead for this use case.

### Contracts repository

Publish integration contracts as versioned NuGet packages through GitHub Packages where appropriate. Contracts can include:

- Integration-event DTOs and schema definitions.
- Stable external API contracts.
- Shared identifiers or small technical abstractions where justified.

Do not publish internal aggregates, domain entities, repository interfaces, or application services as shared contracts.

---

## 5. Service repository structure

A typical .NET service repository:

```text
insurance-policy-service/
├── src/
│   ├── Policy.API/
│   │   ├── GraphQL/
│   │   ├── Middleware/
│   │   └── Program.cs
│   ├── Policy.Application/
│   │   ├── Commands/
│   │   ├── Queries/
│   │   ├── Handlers/
│   │   └── IntegrationEvents/
│   ├── Policy.Domain/
│   │   ├── Aggregates/
│   │   ├── Entities/
│   │   ├── ValueObjects/
│   │   └── Events/
│   └── Policy.Infrastructure/
│       ├── Persistence/
│       ├── Messaging/
│       │   ├── Outbox/
│       │   └── SnsPublisher/
│       └── Repositories/
├── tests/
│   ├── Policy.UnitTests/
│   ├── Policy.IntegrationTests/
│   └── Policy.ArchitectureTests/
├── deploy/
│   ├── service.yaml
│   └── environments/
│       ├── dev.yaml
│       └── prod.yaml
├── .github/workflows/
│   ├── ci.yaml
│   └── release.yaml
├── Dockerfile
├── docker-compose.yaml
├── Directory.Build.props
└── README.md
```

The exact project layering can evolve. Keep the Domain layer independent of AWS, EF Core, GraphQL and transport concerns. Application coordinates use cases; Infrastructure implements persistence and messaging adapters; API is the delivery mechanism.

### Service deployment descriptor

`deploy/service.yaml` is project-owned metadata consumed by scripts or deployment automation. It is **not** an AWS CloudFormation template.

Example:

```yaml
service:
  name: policy
  repository: insurance-policy-service
  containerPort: 8080
  healthCheckPath: /health
  ecs:
    cluster: insurance-platform
    service: policy-service
    ecrRepository: insurance/policy
  events:
    publishes:
      - PolicyIssued
      - PolicyCancelled
    consumes:
      - UnderwritingApproved
      - PaymentReceived
```

Environment-specific values belong in `deploy/environments/*.yaml`. Do not store passwords, private keys, tokens or other secrets in these files.

---

## 6. GraphQL federation

### Design

- Each business service exposes a GraphQL subgraph using Hot Chocolate.
- Each subgraph owns the schema for its bounded context.
- Apollo Router is the unified GraphQL entry point.
- A supergraph schema is composed from the subgraph schemas.
- Clients call Apollo Router rather than calling every subgraph directly.

```mermaid
flowchart LR
  Client[Client] --> Router[Apollo Router]
  Router --> Customer[Customer Subgraph]
  Router --> Product[Product Subgraph]
  Router --> Application[Application Subgraph]
  Router --> Underwriting[Underwriting Subgraph]
  Router --> Policy[Policy Subgraph]
  Router --> Billing[Billing Subgraph]
  Router --> Claims[Claims Subgraph]
```

### Ownership and composition

- The owning service defines and evolves its subgraph schema.
- Federation entity references should be used deliberately; avoid turning the gateway into a place where business rules live.
- Do not expose internal persistence models directly as GraphQL types.
- Schema composition and compatibility checks should run in CI when a subgraph schema changes.
- Publish a versioned supergraph artifact and deploy the gateway independently.
- Treat schema compatibility as an API contract: avoid removing or changing fields without a migration/deprecation path.

Apollo Router is infrastructure/API composition, not a business service. It should not own policy, underwriting, billing or claims decisions.

---

## 7. Asynchronous communication: SNS + SQS

SNS and SQS have complementary roles:

- **SNS topic:** event publication and fan-out.
- **SQS queue:** durable buffer for a specific consumer.
- **DLQ:** isolates messages that repeatedly fail processing.

Do not use SNS alone as the consumer's durable work queue.

### Example fan-out

```mermaid
flowchart LR
  Policy[Policy Service] --> Outbox[(Policy Outbox)]
  Outbox --> Publisher[Outbox Publisher]
  Publisher --> Topic[SNS: Policy Events]
  Topic --> BillingQ[SQS: Billing Queue]
  Topic --> NotifyQ[SQS: Notification Queue]
  BillingQ --> Billing[Billing Service]
  NotifyQ --> Notification[Notification Service]
  BillingQ -. failed messages .-> BillingDLQ[Billing DLQ]
  NotifyQ -. failed messages .-> NotifyDLQ[Notification DLQ]
```

Suggested topics can align with event ownership, for example:

- `application-events`
- `underwriting-events`
- `policy-events`
- `billing-events`
- `claims-events`

Create a separate SQS queue for each consumer. A policy-issued event might be delivered to the Billing queue and the Notification queue independently. Each queue has its own retry configuration and DLQ.

### Event contract

An integration event should carry a stable envelope, for example:

```json
{
  "eventId": "a-guid",
  "eventType": "PolicyIssued",
  "schemaVersion": 1,
  "occurredAt": "2026-01-01T10:00:00Z",
  "correlationId": "a-guid",
  "aggregateId": "policy-id",
  "payload": {
    "policyId": "policy-id",
    "customerId": "customer-id"
  }
}
```

Use UTC timestamps and stable identifiers. Include only the data consumers need; avoid publishing sensitive personal information unnecessarily. Define compatibility and versioning rules for event schemas.

### Delivery semantics and reliability

SNS Standard and SQS Standard provide at-least-once delivery characteristics. Consumers must expect duplicate messages; ordering is not guaranteed for Standard queues.

Required controls:

- Consumer idempotency keyed by `eventId` or another well-defined business idempotency key.
- A separate DLQ per consumer queue.
- Explicit retry and visibility-timeout configuration.
- Long polling for SQS consumers.
- Monitoring for queue depth, age of oldest message and DLQ depth.
- A documented replay/redrive procedure.
- Least-privilege queue policies allowing the intended SNS topic to send messages.

Use FIFO only where the business process genuinely requires ordering and the FIFO constraints are understood. FIFO does not remove the need for idempotent business processing.

### Transactional Outbox

Publishing directly to SNS inside a database transaction is unsafe: the database commit and message publication cannot be made one atomic transaction.

Recommended flow:

1. Begin a database transaction.
2. Apply the aggregate/business-state change.
3. Insert an Outbox record in the same database transaction.
4. Commit.
5. A background publisher reads pending Outbox records and publishes to SNS.
6. Mark the record as published after successful publication.

A crash after SNS accepts the message but before the Outbox row is marked published can cause a duplicate publication. This is expected; consumers must be idempotent.

### Inbox / idempotent consumer

For each consumed message:

1. Begin a database transaction.
2. Check whether the event has already been processed.
3. If not, apply the business change and record the event in the Inbox.
4. Commit.
5. Acknowledge/delete the SQS message only after successful processing.

The Inbox record and business-state change must be committed atomically in the consumer's database.

### Domain Events vs Integration Events

- **Domain Event:** internal fact meaningful inside one bounded context.
- **Integration Event:** public fact published for other bounded contexts.

Do not publish Domain Event classes directly as external contracts. Translate domain events into versioned integration events at the application/infrastructure boundary.

---

## 8. AWS infrastructure

### Compute choice: ECS on EC2

The chosen compute model is Amazon ECS using EC2 capacity, rather than manually managing containers through SSH.

Core components:

- VPC and subnets.
- ECS Cluster.
- EC2 Auto Scaling Group.
- ECS Capacity Provider connected to the Auto Scaling Group.
- ECR repositories for service images.
- ECS task definitions and ECS services.
- Application Load Balancer for the public gateway.
- IAM task roles and execution roles.
- CloudWatch log groups, metrics and alarms.
- SSM Session Manager for administrative access where feasible.

ECS handles task scheduling, health monitoring and service deployment. The Capacity Provider connects task demand to EC2 capacity management.

### Network topology

Target topology for a more production-like environment:

```mermaid
flowchart TB
  Internet((Internet))
  ALB[Application Load Balancer\nPublic Subnets]
  subgraph VPC[AWS VPC]
    subgraph Public[Public Subnets]
      ALB
    end
    subgraph Private[Private Application Subnets]
      ECS[ECS on EC2\nApollo Router + Services]
    end
    subgraph Data[Data Subnets / Isolated Network]
      DB[(Service Databases)]
    end
  end
  Internet --> ALB --> ECS
  ECS --> DB
```

The diagram is logical; actual subnet placement and database options depend on cost and availability requirements.

### Cost-conscious learning environment

Start small and scale only after measuring resource consumption.

- Begin with one EC2-backed ECS capacity node if the workloads fit.
- Deploy only a few services initially; do not assume all services fit on a small instance.
- Avoid a NAT Gateway in the first lab environment unless required; it can create material recurring cost.
- If instances are in private subnets without NAT, design the required outbound access using suitable VPC endpoints or another controlled egress approach. Validate that image pulls, logging and required AWS API calls work.
- A public-subnet lab instance can be considered for a low-cost non-production setup, but restrict inbound access and do not expose application ports unnecessarily.
- A single EC2-hosted database can be acceptable for a disposable lab, but it is not highly available and weakens failure isolation. Prefer separate database ownership even if several logical databases share one database server in the lab.
- Review costs for EC2, EBS, ALB, NAT Gateway, RDS, CloudWatch, data transfer and public IPv4. Configure AWS Budgets and billing alerts.

Do not assume that the AWS Free Tier covers the complete architecture. Eligibility and free usage limits depend on account age, region, service and current AWS terms.

### Infrastructure repository layout

```text
insurance-platform-infrastructure/
├── bin/
│   └── insurance-platform.ts
├── lib/
│   ├── constructs/
│   │   ├── network.construct.ts
│   │   ├── ecs-cluster.construct.ts
│   │   ├── sns-topic.construct.ts
│   │   ├── sqs-queue.construct.ts
│   │   ├── database.construct.ts
│   │   └── service.construct.ts
│   ├── stacks/
│   │   ├── network.stack.ts
│   │   ├── messaging.stack.ts
│   │   ├── compute.stack.ts
│   │   ├── gateway.stack.ts
│   │   └── services/
│   │       ├── customer.stack.ts
│   │       ├── policy.stack.ts
│   │       ├── billing.stack.ts
│   │       └── ...
│   └── config/
│       ├── dev.config.ts
│       └── prod.config.ts
├── test/
├── .github/workflows/
│   ├── cdk-validate.yaml
│   └── cdk-deploy.yaml
├── cdk.json
├── package.json
├── tsconfig.json
└── README.md
```

### CDK and YAML responsibilities

The infrastructure source of truth is AWS CDK in TypeScript. `cdk synth` generates CloudFormation templates (JSON by default). Do not maintain a second manually edited CloudFormation YAML definition for the same resources.

YAML remains useful for:

- GitHub Actions workflow definitions.
- Environment configuration.
- Service deployment metadata.
- Local Docker Compose configuration.

Example `config/dev.yaml` values can include region (`ap-southeast-1`), VPC CIDR, Availability Zone count, NAT Gateway count, instance type and desired capacity. Keep credentials and secrets out of configuration files; use SSM Parameter Store or Secrets Manager.

---

## 9. CI/CD design

Use two independent pipeline layers.

### Service pipeline

Each service repository owns its build and release pipeline:

1. Checkout source.
2. Install the .NET 8 SDK.
3. Restore dependencies.
4. Build in Release configuration.
5. Run unit, integration and architecture tests.
6. Build the Docker image.
7. Assume an AWS role using GitHub OIDC.
8. Push the image to ECR using an immutable Git SHA tag.
9. Trigger the infrastructure repository with service name, image tag and environment.

Example image tag: `a1b2c3d4...` (full commit SHA). Avoid using `latest` as the deployment identity.

### Infrastructure deployment pipeline

The infrastructure repository:

1. Receives a controlled deployment request.
2. Validates service name and environment against an allowlist.
3. Verifies that the requested image exists in the expected ECR repository.
4. Authenticates to AWS using GitHub OIDC.
5. Runs CDK synth and tests.
6. Runs `cdk diff`.
7. Requires environment approval for production.
8. Deploys only the intended service stack and its required dependencies.
9. Verifies ECS deployment health and reports the result.

```mermaid
sequenceDiagram
  participant Dev as Developer
  participant Svc as Service GitHub Actions
  participant ECR as Amazon ECR
  participant Infra as Infrastructure Workflow
  participant AWS as AWS / ECS
  Dev->>Svc: Push commit
  Svc->>Svc: Build, test, Docker build
  Svc->>ECR: Push image tagged with commit SHA
  Svc->>Infra: Trigger deployment(service, imageTag, environment)
  Infra->>Infra: Validate inputs, synth and diff
  Infra->>AWS: Assume role via OIDC
  Infra->>AWS: Deploy selected CDK stack
  AWS->>AWS: Roll out ECS task definition
  Infra->>Svc: Report deployment result
```

### Authentication and permissions

- Use GitHub OIDC to assume an AWS IAM role; avoid long-lived AWS access keys in GitHub Secrets.
- Restrict the OIDC trust policy to the intended GitHub organization, repository, branch and/or GitHub Environment.
- Use separate roles and permissions for build/push and deployment where practical.
- Limit deployment roles to required stacks/resources and actions.
- Use GitHub Environments for production approvals.
- Pin third-party GitHub Actions to immutable commit SHAs for hardened production workflows.

### Independent service deployment

The CDK application should support targeting one service stack with explicit context, for example:

```bash
npx cdk synth InsurancePolicyStack \
  -c service=policy \
  -c imageTag=<git-sha> \
  -c environment=dev

npx cdk diff InsurancePolicyStack \
  -c service=policy \
  -c imageTag=<git-sha> \
  -c environment=dev

npx cdk deploy InsurancePolicyStack \
  -c service=policy \
  -c imageTag=<git-sha> \
  -c environment=dev
```

These commands are illustrative; implement stack selection and dependencies in the CDK app. Ensure a service deployment does not unintentionally redeploy unrelated stacks.

Rollback should redeploy a previous known-good image SHA through the same controlled deployment mechanism. Updating the task definition to reference an immutable image version is preferable to reusing a mutable tag.

---

## 10. Security and configuration

- Use IAM roles for ECS tasks and EC2 instances; do not embed AWS credentials in containers.
- Separate task execution role from application task role.
- Restrict security-group ingress to required sources and ports.
- Expose only the ALB publicly; keep service tasks private in the production-like topology.
- Use TLS for external traffic and secure service-to-service communication as appropriate.
- Store secrets in Secrets Manager or SSM Parameter Store with encryption and least-privilege access.
- Never commit `.env` files containing secrets.
- Keep PII out of logs and integration events unless required and protected.
- Apply least-privilege SNS topic and SQS queue policies.
- Use separate AWS accounts/environments for stronger isolation when the project matures.
- Define retention policies for logs, databases, queues and backups.

---

## 11. Observability and operations

At minimum, implement:

- Structured application logs with correlation and trace identifiers.
- CloudWatch log groups per service.
- Health and readiness endpoints.
- ECS service/task health monitoring.
- ALB target health checks.
- Metrics for request rate, latency, error rate and resource utilization.
- SQS metrics: visible messages, in-flight messages, age of oldest message and DLQ depth.
- Alerts for service health failures, elevated errors and growing queues.
- A documented runbook for failed deployments, DLQ inspection and message redrive.

A correlation ID should flow across API requests, service operations and integration events so a business workflow can be traced end-to-end.

---

## 12. Architecture decision records (ADRs)

Maintain decisions in `insurance-platform-architecture/architecture/adr/`.

Suggested initial ADRs:

| ADR | Decision |
|---|---|
| ADR-001 | Multi-repository strategy |
| ADR-002 | Database per service |
| ADR-003 | GraphQL Federation with Apollo Router |
| ADR-004 | ECS on EC2 as compute platform |
| ADR-005 | SNS + SQS for asynchronous integration |
| ADR-006 | AWS CDK with TypeScript |
| ADR-007 | GitHub Actions with OIDC |
| ADR-008 | Transactional Outbox |
| ADR-009 | Integration-event versioning |
| ADR-010 | Independent service deployment |

Each ADR should capture context, decision, alternatives, consequences and status. Revisit an ADR when constraints change rather than silently changing architecture.

---

## 13. Quality gates

A change should not be considered ready unless the relevant checks pass:

- [ ] A service does not access another service's database.
- [ ] A service does not reference another service's Domain project.
- [ ] Integration contracts are versioned and compatibility-checked.
- [ ] No event is published before the business transaction commits.
- [ ] Consumers are idempotent.
- [ ] Each SQS consumer has an explicit retry and DLQ policy.
- [ ] Containers expose health checks.
- [ ] Secrets are not committed to source control.
- [ ] Container images use immutable tags.
- [ ] Infrastructure changes are made through CDK.
- [ ] Service deployment targets only the intended stack.
- [ ] Production deployments require approval.
- [ ] Logs and events do not expose unnecessary sensitive data.

---

## 14. Implementation roadmap

Build the platform incrementally. Do not start by implementing every service and every AWS component at once.

### Phase 1 — Repository foundation

- Create the GitHub organization and repositories.
- Create the management repository and repository manifest.
- Add clone, pull, status and build scripts.
- Establish branch protection and pull-request checks.
- Write the first architecture overview and ADRs.

**Exit criteria:** a developer can clone the platform repositories and understand ownership and dependencies.

### Phase 2 — Minimal AWS foundation

- Create the CDK TypeScript project.
- Provision the VPC and security groups.
- Provision ECR and a minimal ECS-on-EC2 cluster.
- Add GitHub OIDC roles.
- Add AWS Budgets and billing alerts.
- Deploy a simple test container.

**Exit criteria:** a container can be deployed to ECS through a repeatable pipeline without manual AWS credentials.

### Phase 3 — First vertical slice: Customer

- Implement Customer API and domain model in .NET 8.
- Add persistence and migrations.
- Expose a Hot Chocolate GraphQL subgraph.
- Add Dockerfile and health checks.
- Add unit and integration tests.
- Deploy the service through CI/CD.

**Exit criteria:** a client can query or mutate Customer data through Apollo Router or, before federation is ready, the service subgraph directly.

### Phase 4 — Federation

- Add Apollo Router.
- Compose the Customer subgraph.
- Add a second subgraph, such as Product.
- Add schema composition and compatibility checks to CI.
- Deploy the gateway independently.

**Exit criteria:** a client can query data across multiple subgraphs through one GraphQL endpoint.

### Phase 5 — Messaging vertical slice

- Add SNS topic and SQS queue infrastructure.
- Implement an Outbox publisher.
- Implement an idempotent SQS consumer with Inbox handling.
- Add DLQ, metrics and redrive documentation.
- Demonstrate one event flow, such as `PolicyIssued` to Billing and Notification.

**Exit criteria:** a business transaction can publish an integration event reliably and multiple consumers can process it independently.

### Phase 6 — Insurance workflows

- Implement Application and Underwriting.
- Implement Policy issuance and lifecycle.
- Implement Billing and Claims.
- Model long-running workflows with explicit process state and appropriate saga/process-manager patterns.
- Add end-to-end tests and operational dashboards.

**Exit criteria:** the platform demonstrates an end-to-end insurance purchase and post-issuance workflow.

---

## 15. Key trade-offs and risks

| Decision | Benefit | Cost / risk |
|---|---|---|
| Multi-repo | Clear ownership and independent releases | Cross-repo changes and version coordination are harder |
| Microservices | Independent deployment and bounded contexts | Operational complexity and distributed consistency |
| GraphQL Federation | Unified client API with service schema ownership | Schema composition, entity ownership and query planning complexity |
| ECS on EC2 | Control over compute cost and capacity | EC2 capacity, patching and cluster operations remain responsibilities |
| SNS + SQS | Fan-out and independent durable consumer buffers | Duplicate delivery, retries, DLQs and idempotency must be handled |
| CDK | Reusable, testable infrastructure definitions | Requires TypeScript/CDK knowledge and disciplined stack design |
| Outbox/Inbox | Reliable integration across DB and messaging boundaries | Additional tables, background workers and operational handling |

### Important scope boundary

This is a practical learning architecture, not a complete production insurance reference implementation. Production readiness would require deeper decisions around regulatory obligations, PII classification, encryption and key management, disaster recovery, multi-AZ database design, backup/restore testing, audit trails, identity federation, threat modelling, capacity planning and service-level objectives.

---

## 16. Initial technology baseline

| Area | Choice |
|---|---|
| Runtime | .NET 8 |
| API | Hot Chocolate GraphQL |
| Federation | Apollo Federation |
| Gateway | Apollo Router |
| Compute | Amazon ECS on EC2 |
| Container registry | Amazon ECR |
| Messaging | Amazon SNS + Amazon SQS + DLQ |
| Persistence | Relational database per service (engine to be selected) |
| IaC | AWS CDK with TypeScript |
| CI/CD | GitHub Actions |
| AWS authentication from GitHub | OIDC |
| Logs and metrics | Amazon CloudWatch |
| Secrets/configuration | AWS Secrets Manager / SSM Parameter Store |
| Source control | GitHub multi-repo organization |

---

## 17. Open decisions to resolve during implementation

These items are intentionally not hard-coded until a concrete workload or business requirement exists:

1. Relational database engine and hosting model (for example, PostgreSQL on RDS versus a temporary lab database host).
2. Exact EC2 instance family/size and ECS capacity strategy after measuring service memory and CPU.
3. Public/private subnet and egress design under the project's cost ceiling.
4. Whether all bounded contexts need independent databases from the first milestone or can initially use isolated databases on one lab database server.
5. Federation composition tooling and supergraph artifact/versioning process.
6. Event schema format and compatibility policy.
7. Authentication/authorization model for clients and service-to-service calls.
8. Observability depth, tracing implementation and retention policy.
9. Whether long-running workflows use a custom process manager or a managed orchestration service.

Resolve each through an ADR when the implementation needs the decision.
