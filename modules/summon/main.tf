# Summon module — lets authorized GitHub users start/stop this environment
# with zero AWS credentials of their own.
#
# The .github/workflows/summon.yml workflow authenticates to AWS via GitHub
# Actions OIDC and assumes the role created here. The role can only:
#   * start/stop instances carrying the Project tag,
#   * describe instances (to report IPs in the job summary).
#
# The OIDC provider and the role come from the community
# terraform-aws-modules/iam submodules; this module only sets their inputs.
#
# The lifecycle module's scheduled stop turns the environment off again on its
# schedule, regardless of how it was started.

terraform {
  required_version = ">= 1.6"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

data "aws_partition" "current" {}

locals {
  common_tags = {
    Environment = var.environment
    Project     = var.project_tag
    ManagedBy   = "opentofu"
  }

  # Reuse an existing OIDC provider when given; otherwise the one created below.
  # Null when the module is disabled (nothing references it then).
  oidc_provider_arn = var.enable_github_summon ? coalesce(var.github_oidc_provider_arn, module.oidc_provider.arn) : null
}

# GitHub Actions OIDC identity provider. An AWS account can hold only one
# provider per issuer URL — pass github_oidc_provider_arn instead if your
# account already has one.
module "oidc_provider" {
  source  = "terraform-aws-modules/iam/aws//modules/iam-oidc-provider"
  version = "~> 6.12"

  create = var.enable_github_summon && var.github_oidc_provider_arn == null

  tags = local.common_tags
}

# Role assumed by the summon workflow. Trust is scoped to workflow runs on the
# configured branch of the configured repository, and allows only
# AssumeRoleWithWebIdentity (the community GitHub preset also allows
# sts:TagSession, so the statement is written out here instead).
module "role" {
  source  = "terraform-aws-modules/iam/aws//modules/iam-role"
  version = "~> 6.12"

  create          = var.enable_github_summon
  name            = "${var.environment}-${var.project_tag}-summon"
  use_name_prefix = false

  trust_policy_permissions = {
    GithubOidcAuth = {
      actions = ["sts:AssumeRoleWithWebIdentity"]
      principals = [{
        type        = "Federated"
        identifiers = [local.oidc_provider_arn]
      }]
      condition = [
        {
          test     = "StringEquals"
          variable = "token.actions.githubusercontent.com:aud"
          values   = ["sts.amazonaws.com"]
        },
        {
          test     = "StringLike"
          variable = "token.actions.githubusercontent.com:sub"
          values   = ["repo:${var.github_repository}:ref:refs/heads/${var.github_branch}"]
        },
      ]
    }
  }

  create_inline_policy = true
  inline_policy_permissions = {
    DescribeInstances = {
      actions   = ["ec2:DescribeInstances", "ec2:DescribeInstanceStatus"]
      resources = ["*"]
    }
    # Start/stop limited to instances carrying the in-scope Project tag.
    StartStopProjectInstances = {
      actions   = ["ec2:StartInstances", "ec2:StopInstances"]
      resources = ["arn:${data.aws_partition.current.partition}:ec2:*:*:instance/*"]
      condition = [{
        test     = "StringEquals"
        variable = "aws:ResourceTag/Project"
        values   = [var.project_tag]
      }]
    }
  }

  tags = local.common_tags
}
