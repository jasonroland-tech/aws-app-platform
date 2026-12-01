# Capstone: roles that let GitHub Actions run Terraform for this repo, with no stored keys.
# Two roles, because planning and changing are different levels of trust.

variable "enable_pipeline_roles" {
  description = "Part 4 only. Needs the GitHub OIDC provider from aws-cicd-oidc, so it stays off until then."
  type        = bool
  default     = false
}

variable "github_repo" {
  type    = string
  default = "jasonroland-tech/aws-app-platform"
}

locals {
  account_id     = data.aws_caller_identity.current.account_id
  github_subject = "token.actions.githubusercontent.com:sub"
}

# The GitHub OIDC provider is created once per account by aws-cicd-oidc (apply that project first).
data "aws_iam_openid_connect_provider" "github" {
  count = var.enable_pipeline_roles ? 1 : 0
  url = "https://token.actions.githubusercontent.com"
}

# ---------- PLAN role: any pull request in this repo. Read only, plus the state lock. ----------
resource "aws_iam_role" "tf_plan" {
  count = var.enable_pipeline_roles ? 1 : 0
  name                 = "github-terraform-plan-app-platform"
  max_session_duration = 3600
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = data.aws_iam_openid_connect_provider.github[0].arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = { "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com" }
        StringLike   = { (local.github_subject) = "repo:${var.github_repo}:pull_request" }
      }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "tf_plan_readonly" {
  count = var.enable_pipeline_roles ? 1 : 0
  role       = aws_iam_role.tf_plan[0].name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

resource "aws_iam_role_policy" "tf_plan_lock" {
  count = var.enable_pipeline_roles ? 1 : 0
  name = "terraform-state-lock"
  role = aws_iam_role.tf_plan[0].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["s3:PutObject", "s3:DeleteObject"]
      Resource = "${aws_s3_bucket.state.arn}/app-platform/*.tflock"
    }]
  })
}

# ---------- APPLY role: only jobs in the approved "dev" environment, or the nightly teardown. ----------
resource "aws_iam_role" "tf_apply" {
  count = var.enable_pipeline_roles ? 1 : 0
  name                 = "github-terraform-apply-app-platform"
  max_session_duration = 3600
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = data.aws_iam_openid_connect_provider.github[0].arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
          (local.github_subject) = [
            "repo:${var.github_repo}:environment:dev",
            "repo:${var.github_repo}:environment:dev-teardown",
          ]
        }
      }
    }]
  })
}

# Broad on purpose (it builds VPCs, load balancers, ECS and RDS) but it can't touch IAM
# beyond this project's own roles, so a bad change can't grant itself more power.
resource "aws_iam_role_policy_attachment" "tf_apply_poweruser" {
  count = var.enable_pipeline_roles ? 1 : 0
  role       = aws_iam_role.tf_apply[0].name
  policy_arn = "arn:aws:iam::aws:policy/PowerUserAccess"
}

resource "aws_iam_role_policy" "tf_apply_project_iam" {
  count = var.enable_pipeline_roles ? 1 : 0
  name = "manage-project-roles-only"
  role = aws_iam_role.tf_apply[0].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ProjectRolesOnly"
        Effect = "Allow"
        Action = [
          "iam:CreateRole", "iam:DeleteRole", "iam:GetRole", "iam:TagRole", "iam:UntagRole",
          "iam:UpdateAssumeRolePolicy", "iam:PutRolePolicy", "iam:DeleteRolePolicy", "iam:GetRolePolicy",
          "iam:AttachRolePolicy", "iam:DetachRolePolicy", "iam:ListRolePolicies", "iam:ListAttachedRolePolicies",
          "iam:ListInstanceProfilesForRole", "iam:PassRole",
        ]
        Resource = "arn:aws:iam::${local.account_id}:role/lakeview-dev-*"
      },
      {
        Sid      = "ServiceLinkedRoles"
        Effect   = "Allow"
        Action   = "iam:CreateServiceLinkedRole"
        Resource = "*"
      },
    ]
  })
}

output "plan_role_arn" {
  value = var.enable_pipeline_roles ? aws_iam_role.tf_plan[0].arn : null
}

output "apply_role_arn" {
  value = var.enable_pipeline_roles ? aws_iam_role.tf_apply[0].arn : null
}
