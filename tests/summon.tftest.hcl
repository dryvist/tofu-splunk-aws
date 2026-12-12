# Tests for the summon module's wiring of the community IAM submodules.
# All runs use a mock provider - no AWS credentials needed.

mock_provider "aws" {
  # The community module feeds policy documents into IAM resources, whose
  # provider-side validation needs a JSON object, not a random string.
  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{}"
    }
  }
}

run "disabled_creates_nothing" {
  command = apply

  module {
    source = "./modules/summon"
  }

  variables {
    environment = "dev"
  }

  assert {
    condition     = output.summon_role_arn == null && output.oidc_provider_arn == null
    error_message = "A disabled summon module must create no role and report no provider."
  }
}

run "enabled_creates_provider_and_role" {
  command = apply

  module {
    source = "./modules/summon"
  }

  variables {
    enable_github_summon = true
    environment          = "dev"
    github_repository    = "example-org/example-repo"
  }

  assert {
    condition     = output.summon_role_arn != null && output.oidc_provider_arn != null
    error_message = "An enabled summon module must create the role and the OIDC provider."
  }
}

run "enabled_reuses_existing_provider" {
  command = apply

  module {
    source = "./modules/summon"
  }

  variables {
    enable_github_summon     = true
    environment              = "dev"
    github_repository        = "example-org/example-repo"
    github_oidc_provider_arn = "arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com"
  }

  assert {
    condition     = output.oidc_provider_arn == "arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com"
    error_message = "A given provider ARN must be reused, not replaced by a new provider."
  }

  assert {
    condition     = output.summon_role_arn != null
    error_message = "The role must still be created when the provider is reused."
  }
}
