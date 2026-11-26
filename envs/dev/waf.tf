# ---------- AWS WAF in front of the load balancer ----------
# AWS managed rules block common web attacks (SQL injection, bad inputs, known bad IPs),
# plus a rate limit so one IP can't flood the portal.
resource "aws_wafv2_web_acl" "portal" {
  count = var.deploy_app ? 1 : 0
  name  = "${var.name}-portal"
  scope = "REGIONAL"

  default_action {
    allow {}
  }

  dynamic "rule" {
    for_each = {
      AWSManagedRulesCommonRuleSet          = 10
      AWSManagedRulesKnownBadInputsRuleSet  = 20
      AWSManagedRulesSQLiRuleSet            = 30
      AWSManagedRulesAmazonIpReputationList = 40
    }
    content {
      name     = rule.key
      priority = rule.value
      override_action {
        none {}
      }
      statement {
        managed_rule_group_statement {
          vendor_name = "AWS"
          name        = rule.key
        }
      }
      visibility_config {
        cloudwatch_metrics_enabled = true
        metric_name                = rule.key
        sampled_requests_enabled   = true
      }
    }
  }

  rule {
    name     = "rate-limit-per-ip"
    priority = 50
    action {
      block {}
    }
    statement {
      rate_based_statement {
        limit              = 1000 # requests per 5 minutes from one IP
        aggregate_key_type = "IP"
      }
    }
    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "rate-limit-per-ip"
      sampled_requests_enabled   = true
    }
  }

  visibility_config {
    cloudwatch_metrics_enabled = true
    metric_name                = "${var.name}-portal"
    sampled_requests_enabled   = true
  }
}

resource "aws_wafv2_web_acl_association" "portal" {
  count        = var.deploy_app ? 1 : 0
  resource_arn = aws_lb.app[0].arn
  web_acl_arn  = aws_wafv2_web_acl.portal[0].arn
}

# WAF logs must go to a log group whose name starts with aws-waf-logs-
resource "aws_cloudwatch_log_group" "waf" {
  count             = var.deploy_app ? 1 : 0
  name              = "aws-waf-logs-${var.name}-portal"
  retention_in_days = 30
}

resource "aws_wafv2_web_acl_logging_configuration" "portal" {
  count                   = var.deploy_app ? 1 : 0
  resource_arn            = aws_wafv2_web_acl.portal[0].arn
  log_destination_configs = [aws_cloudwatch_log_group.waf[0].arn]
}
