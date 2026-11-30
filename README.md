# Lakeview Patient Portal: AWS App Platform

> **Loom walkthrough:** _link coming soon_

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
| Cost awareness | Single NAT in dev, smallest instance sizes, nightly automatic teardown |
| Infrastructure pipeline | PR plan with a read only OIDC role posted as a comment; approved apply with a scoped role ([`terraform-pipeline.yml`](.github/workflows/terraform-pipeline.yml), [`pipeline-roles.tf`](bootstrap/pipeline-roles.tf)) |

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
| Network | 4 subnets, 2 AZs, NAT, flow logs | _pending_ |
| App reachable | Load balancer URL returns 200 | _pending_ |
| WAF | SQL injection attempt returns 403 and shows in sampled requests | _pending_ |
| Self healing | Stop a task, site stays up, ECS replaces it | _pending_ |
| Database reachable from app tier | `pg_isready`: accepting connections | _pending_ |
| Database unreachable from internet | Connection from laptop times out | _pending_ |
| Pipeline | PR shows plan; merge + approval applies; nightly teardown and on demand rebuild | _pending_ |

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
| 3 | [aws-cicd-oidc](https://github.com/jasonroland-tech/aws-cicd-oidc) | GitHub Actions to ECS with OIDC, no stored keys |
| 4 | [docker-kubernetes-lab](https://github.com/jasonroland-tech/docker-kubernetes-lab) | Docker, Kubernetes, Helm, then EKS |
| 5 | [aws-ssm-linux-ops](https://github.com/jasonroland-tech/aws-ssm-linux-ops) | Linux and Windows fleet ops with Systems Manager |
| 6 | [aws-observability-dr](https://github.com/jasonroland-tech/aws-observability-dr) | Alarms, backups, restore testing and a cost review |
| 7 | [aws-security-automation](https://github.com/jasonroland-tech/aws-security-automation) | GuardDuty, Security Hub, auto remediation, DynamoDB audit log |
| 8 | [aws-cloud-migration](https://github.com/jasonroland-tech/aws-cloud-migration) | Rehost an Azure VM with MGN, then make it highly available |

Identity and access management labs: see the [identity lab series](https://github.com/jasonroland-tech/active-directory-lab#lakeview-health-identity-lab-series).
