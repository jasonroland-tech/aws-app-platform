# Lab guide: production style app platform on AWS

**Scenario:** Lakeview Health's patient portal is moving off an old server. The platform team needs a network that keeps the database unreachable from the internet, containers that heal themselves, and a database whose password no human ever sees. Everything is Terraform, with state stored safely for a team.

**Three labs, 40 to 45 minutes each.**
**Cost while running: about $0.30 an hour** in production like mode (two NAT gateways, a Multi AZ database, load balancer, WAF, two containers). **Run `terraform destroy` at the end of every session**, or turn on the nightly teardown in Part 4. The state bucket stays; it costs nothing to keep.

📸 = screenshot for the README. Redact account IDs.

## Before you start

- [ ] **[aws-landing-zone](https://github.com/jasonroland-tech/aws-landing-zone) finished.** You deploy into the `lakeview-dev` account with your Okta admin profile:
```bash
aws sso login --profile lakeview-dev
export AWS_PROFILE=lakeview-dev
aws sts get-caller-identity          # Account should be the DEV account, not management
```
- [ ] Terraform 1.10+ and AWS CLI v2 (installed in the landing zone lab).
- [ ] Clone this repo into your labs folder.

## Part 1: Remote state and the network (40 min)

**1. Create the state bucket (once per account).**
```bash
cd bootstrap
terraform init && terraform apply
```
*Why:* Terraform's state file is the source of truth. On a laptop it can be lost or edited by two people at once. In S3 with versioning, every version is recoverable, and Terraform's lock file stops two applies at the same time.

**2. Connect the dev environment to it.**
```bash
cd ../envs/dev
terraform init -backend-config="bucket=lakeview-tfstate-$(aws sts get-caller-identity --query Account --output text)"
```

**3. Build the network only.** Both feature switches in `variables.tf` default to `false`, so this apply creates just the network and security groups.
```bash
terraform plan
terraform apply
```
📸 VPC console > your VPC > **Resource map**: 2 public subnets, 2 private subnets, 2 NAT gateways (one per AZ; 1 if you set `production_like = false` to save money), route tables.

**What you built and why:**
| Piece | Why |
| --- | --- |
| `10.20.0.0/16`, two AZs | Room to grow; two availability zones so one data center failure doesn't take the app down |
| Public subnets | Only the load balancer and NAT live here |
| Private subnets | Containers and the database. No public IPs, unreachable from the internet |
| NAT gateway | Private resources can reach out (pull images, patches) but nothing can reach in |
| Security groups chained | Internet → load balancer → app → database. Each tier only trusts the one in front of it |
| Flow logs (rejected traffic) | Evidence for security investigations |

**4. Check the lock.** In the S3 console, open the state bucket > `app-platform/`. You'll see `dev.tfstate`. Run `terraform plan` and refresh: a `.tflock` file appears while Terraform runs and disappears after.

Stopping here today? `terraform destroy` (the NAT gateway bills by the hour).

## Part 2: Containers behind a load balancer (40 min)

**5. Turn on the app.** Create `envs/dev/terraform.tfvars`:
```hcl
deploy_app = true
```
(Optional: `domain_name = "your-domain.com"` if you own a Route 53 domain. It adds HTTPS with an ACM certificate and a DNS record. Everything else works without it.)
```bash
terraform apply
```
**6. Open it.** `terraform output app_url` > open in a browser. The nginx page is a placeholder; the CI/CD project ships the real portal into this same service. 📸

**What came with the app:**
| Piece | Why |
| --- | --- |
| HTTPS (only with `domain_name`) | ACM certificate, TLS 1.3 policy, HTTP → HTTPS redirect. Without a domain this is the one production step left out; say so in interviews |
| AWS WAF with AWS managed rules and a per IP rate limit | Blocks SQL injection, known bad inputs and bad IPs before they reach the app |
| ALB access logs to S3 (90 days) | Every request on record for investigations |
| ECS autoscaling 2 to 6 tasks on CPU | Handles clinic morning rush without anyone watching |
| Container Insights | Per task CPU, memory and network metrics |

**6a. See WAF work.** Send an obvious SQL injection: `curl -s -o /dev/null -w "%{http_code}\n" "$(terraform output -raw app_url)/?id=1%27%20OR%20%271%27=%271"` returns **403**. WAF > Web ACLs > `lakeview-dev-portal` > Sampled requests shows it blocked. 📸

**7. Prove it heals itself.** In a second terminal, hit the site every second:
```bash
while true; do curl -s -o /dev/null -w "%{http_code}\n" $(terraform output -raw app_url); sleep 1; done
```
Then ECS console > cluster `lakeview-dev` > service `patient-portal` > Tasks > select one task > **Stop**. The loop keeps printing `200`: the load balancer sends traffic to the healthy task while ECS starts a replacement. 📸 the service Events tab showing the replacement.
*Why it matters:* this is what "highly available" means in every job posting. Nobody got paged.

**8. Prove nothing is exposed.** In EC2 > Network interfaces, the task interfaces have **no public IP**. The only way in is through the load balancer, on one port.

## Part 3: Database with no human password (45 min)

**9. Turn on the database.**
```hcl
deploy_app      = true
deploy_database = true
```
In production like mode it's **Multi AZ**: a standby copy in a second AZ that takes over automatically. Point in time recovery covers the last 7 days, and Performance Insights and Postgres logs are on.
```bash
terraform apply          # RDS takes about 10 minutes
```

**10. Where's the password?** Secrets Manager > the secret named `rds!db-...` > it exists, but you never typed or saw it. The container gets it at start time through the task definition's `secrets` setting, and only the ECS execution role may read it. 📸 the task definition's environment and secrets section (values show as references, not passwords).

**10b. Roll the app onto the new task definition.** The service ignores task definition changes on purpose (deployments belong to the pipeline in aws-cicd-oidc), so the running containers are still on the old revision without the database settings. Deploy it the way a pipeline would:
```bash
aws ecs update-service --cluster lakeview-dev --service patient-portal --task-definition patient-portal --force-new-deployment --query "service.taskDefinition" --output text
```
ECS starts the new tasks, waits for the load balancer to mark them healthy, then drains the old ones: no downtime, and the circuit breaker rolls back if the new version fails. 📸 the Deployments tab showing Success.

**11. Prove the app tier can reach the database.**
```bash
eval "$(terraform output -raw run_db_check)"
```
After about a minute: CloudWatch > Log groups > `/lakeview/patient-portal` > stream `db-check/...` shows **`accepting connections`**. 📸

**12. Prove nothing else can.** `terraform output db_endpoint`, then from your Mac:
```bash
nc -vz -G 5 <db_endpoint> 5432      # Mac: -G is the connect timeout (on Linux use -w 5). Times out
host <db_endpoint>                  # answers with a 10.20.x.x private address
```
The name resolves to a private IP inside the VPC, so the internet has no route to it, and the security group only trusts the app tier anyway. 📸

**13. Clean up and push.**
```bash
terraform destroy
terraform fmt -recursive && git add . && git commit -m "App platform built and tested" && git push
```
Projects 3 and 5 recreate this stack with one `terraform apply` when you need it.

## Part 4 (capstone): infrastructure through a pipeline (45 min)

**Do this after [aws-cicd-oidc](https://github.com/jasonroland-tech/aws-cicd-oidc)** (it creates the GitHub OIDC provider this reuses).

Until now you ran Terraform from your laptop. On a real team, nobody does: a pull request shows the plan, a reviewer approves, and the pipeline applies. Your laptop never holds production credentials.

**14. Create the pipeline roles.**
```bash
cd bootstrap && terraform apply -var enable_pipeline_roles=true && terraform output
```
| Role | Who can use it | Can do |
| --- | --- | --- |
| `github-terraform-plan-app-platform` | Any pull request in this repo | Read everything, write only the state lock. It can't change anything |
| `github-terraform-apply-app-platform` | Jobs in the `dev` environment (your approval) or `dev-teardown` | Build VPCs, ECS, RDS; IAM limited to `lakeview-dev-*` roles, so it can't give itself more power |

**15. Configure the repo.** Settings > Environments: `dev` (required reviewer: you, branch `main` only) and `dev-teardown` (no reviewer, branch `main` only). Settings > Variables > Actions:
| Variable | Value |
| --- | --- |
| `TF_PLAN_ROLE_ARN`, `TF_APPLY_ROLE_ARN` | from `terraform output` |
| `TF_STATE_BUCKET` | `lakeview-tfstate-<dev account id>` |
| `DEPLOY_APP`, `DEPLOY_DATABASE` | `true`, `true` (these replace your local terraform.tfvars) |
| `DOMAIN_NAME` | leave empty unless you own a Route 53 domain |
| `NIGHTLY_TEARDOWN` | `true` to destroy dev every night at 11 PM Central |

**16. Change infrastructure the team way.** Branch, then in `envs/dev/app.tf` change the app log group's `retention_in_days` from `14` to `30`. Push and open a PR. The pipeline posts the plan as a comment: **1 to change**. 📸 the PR comment.
*Why not change desired_count?* Terraform ignores it after creation because the CI/CD pipeline and scaling own it. Knowing which tool owns which setting is a good interview story.

**17. Merge and approve.** The apply job waits for your approval, then plans again and applies that exact plan. 📸 the approval and the green run.

**18. Rebuild on demand.** With `NIGHTLY_TEARDOWN = true`, dev disappears every night and costs nothing. To bring it back, Actions > terraform-pipeline > **Run workflow** on main > approve. The whole platform rebuilds from code in about 15 minutes.
If you also run [aws-observability-dr](https://github.com/jasonroland-tech/aws-observability-dr), destroy it before teardown nights; it reads the platform's resources.

## Interview talking points

- **"How does infrastructure change in your setup?"** Pull request → plan posted with a read only role → review → approval → apply with a scoped role through OIDC. No laptop credentials, no keys, every change in Git history.
- **"How do you control dev costs?"** Dev tears itself down every night and rebuilds from code on demand.
- **"Why Fargate and not EC2?"** No servers to patch, and each task gets its own network interface and security group.
- **"Why one NAT gateway?"** Cost, in dev. Production uses one per AZ (`single_nat_gateway = false`).
- **"How is it secured at the edge?"** WAF managed rules plus a rate limit, access logs, and nothing but the load balancer in public subnets. HTTPS is one variable away (ACM certificate, TLS 1.3 policy, redirect); I ran the lab without buying a domain.
- **"What would you change for real production?"** Deletion protection and final snapshots on (off here only so dev can be torn down nightly), a separate prod account, and alerting on WAF blocks.
