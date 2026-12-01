# Lakeview Patient Portal: AWS App Platform

> **Loom walkthrough:** _link coming soon_ · **Status:** built and tested

**AWS Lab 2 of the Lakeview Health cloud engineering series.**

The production style platform for Lakeview Health's patient portal, built entirely in Terraform: a two AZ VPC, containers on ECS Fargate behind a load balancer, PostgreSQL on RDS in private subnets, and a database password no human ever sees. State lives in S3 with locking, the way a team would run it.

## What this proves

| Skill | Evidence |
| --- | --- |
| VPC design | Reusable [`network` module](modules/network): public and private subnets in two AZs, NAT, flow logs |
| Network security | Security groups chained internet → ALB → app → database; nothing private has a public IP |
| Edge security | AWS WAF managed rules and rate limiting, ALB access logs; HTTPS with ACM, TLS 1.3 and redirect when a domain is set ([`https.tf`](envs/dev/https.tf), [`waf.tf`](envs/dev/waf.tf)) |
| Resilience | Multi AZ RDS with 7 day point in time recovery, NAT per AZ, ECS autoscaling 2 to 6 tasks ([`scaling.tf`](envs/dev/scaling.tf)) |
| Containers | ECS Fargate service, two tasks, health checks, deployment circuit breaker with automatic rollback |
| Databases | RDS PostgreSQL 16, encrypted, private, password managed by RDS in Secrets Manager |
| Secrets handling | Password injected at runtime through the task definition; only the execution role can read it |
| Terraform for teams | S3 remote state with native locking, partial backend config, modules, feature flags per lab |
| Cost awareness | Feature switches, smallest instance sizes, destroy every session; `production_like = false` for one NAT and a single AZ database |
| Infrastructure pipeline (run in AWS Lab 3) | PR plan with a read only OIDC role posted as a comment; approved apply with a scoped role ([`terraform-pipeline.yml`](.github/workflows/terraform-pipeline.yml), [`pipeline-roles.tf`](bootstrap/pipeline-roles.tf)) |

## Design

```
Internet ──▶ WAF ──▶ ALB (public subnets; HTTPS when a domain is set)
               │  SG: only ALB → app :8080
               ▼
        ECS Fargate × 2 (private subnets, no public IP) ──▶ NAT ──▶ internet (image pulls)
               │  SG: only app → db :5432
               ▼
        RDS PostgreSQL (private subnets) ◀── password in Secrets Manager
```

## Results

| Test | Expected | Result |
| --- | --- | --- |
| Network | 4 subnets, 2 AZs, NAT, flow logs | ✅ 2 public and 2 private subnets, a NAT gateway per AZ; state in S3 with a lock file during runs |
| App reachable | Load balancer URL returns 200 | ✅ 200 through the ALB; tasks have private IPs only |
| WAF | SQL injection attempt returns 403 and shows in sampled requests | ✅ 403, blocked by `AWSManagedRulesSQLiRuleSet` |
| Self healing | Stop a task, site stays up, ECS replaces it | ✅ Every request returned 200; replacement healthy in about a minute |
| Database reachable from app tier | `pg_isready`: accepting connections | ✅ accepting connections, after a zero downtime rolling deploy to the new task definition |
| Database unreachable from internet | Connection from laptop times out | ✅ Times out; the endpoint resolves to a 10.20.x.x private address |
| Pipeline | PR shows plan; merge + approval applies; nightly teardown | Run in [aws-cicd-oidc](https://github.com/jasonroland-tech/aws-cicd-oidc) Part 4, after OIDC exists |

## Screenshots

Redacted: account, resource and secret IDs, and the source IP.

| # | Shows |
| --- | --- |
| 01 | Remote state bucket created |
| 02, 03 | VPC resource map, network applied |
| 04, 04a | State lock file while Terraform runs, gone after |
| 05, 06 | App layer applied, portal through the load balancer |
| 06a, 06b | WAF blocks SQL injection: 403 in the terminal, BLOCK in sampled requests |
| 07 to 07c | A task stopped, ECS replaces it, no failed requests |
| 08 to 08b | Multi AZ PostgreSQL available, private, password in Secrets Manager |
| 09 | Task definition holds a secret reference, not a password |
| 10 to 10b | Rolling deployment to the new task definition |
| 11, 12 | Database reachable from the app tier, unreachable from the internet |
| 13 | Everything destroyed at the end of the session |

## What I learned

- **Feature switches with `count`.** One codebase builds the network, then the app, then the database, by flipping `deploy_app` and `deploy_database` in `terraform.tfvars`. Each resource's `count` line names the switch it follows.
- **Terraform builds, the pipeline deploys.** The ECS service ignores task definition changes, so adding the database created revision 2 without touching the running app. Rolling it out was a separate, zero downtime deployment, the job the CI/CD pipeline takes over next.
- **Mac `nc` needs `-G` for a connect timeout.** `-w` alone waits forever on an unreachable private address.
- **Multi AZ costs time:** about 16 minutes to create, so the database lives behind its own switch.

## Engineering standards

- **Every push:** format and validate checks, tests, and a Trivy scan for misconfigurations and committed secrets, published to the repo's Security tab.
- **Dependabot** (paused until this project is built) will open grouped monthly pull requests to keep GitHub Actions, Terraform providers, packages and base images current.
- **Changes go through pull requests** with a template (what and why, testing, risk and rollback, security impact) and a CODEOWNERS review.

## Run it

See [LAB-GUIDE.md](LAB-GUIDE.md). Built on [aws-landing-zone](https://github.com/jasonroland-tech/aws-landing-zone); the next project, [aws-cicd-oidc](https://github.com/jasonroland-tech/aws-cicd-oidc), ships the real app into this service.

---

## Lakeview Health cloud engineering series

| # | Project | Focus |
| --- | --- | --- |
| 1 | [aws-landing-zone](https://github.com/jasonroland-tech/aws-landing-zone) | Organizations, SCPs, org CloudTrail, Okta sign in |
| 2 | **aws-app-platform** (this repo) | VPC, ECS Fargate, ALB with WAF, Multi AZ RDS |
| 3 | [aws-cicd-oidc](https://github.com/jasonroland-tech/aws-cicd-oidc) | GitHub Actions to ECS with OIDC, no stored keys, then Terraform through a PR pipeline |
| 4 | [docker-kubernetes-lab](https://github.com/jasonroland-tech/docker-kubernetes-lab) | Docker, Kubernetes, Helm, then EKS |
| 5 | [aws-ssm-linux-ops](https://github.com/jasonroland-tech/aws-ssm-linux-ops) | Linux and Windows fleet ops with Systems Manager |
| 6 | [aws-observability-dr](https://github.com/jasonroland-tech/aws-observability-dr) | Alarms, backups, restore testing and a cost review |
| 7 | [aws-security-automation](https://github.com/jasonroland-tech/aws-security-automation) | GuardDuty, Security Hub, auto remediation, DynamoDB audit log |
| 8 | [aws-cloud-migration](https://github.com/jasonroland-tech/aws-cloud-migration) | Rehost an Azure VM with MGN, then make it highly available |

Identity and access management labs: see the [identity lab series](https://github.com/jasonroland-tech/active-directory-lab#lakeview-health-identity-lab-series).
