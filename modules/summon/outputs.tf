# Summon module outputs. All are null when enable_github_summon = false.
# Wire these into the repository's Actions variables (see README).

output "summon_role_arn" {
  description = "ARN of the role the summon workflow assumes via OIDC (repository variable SUMMON_ROLE_ARN)."
  value       = module.role.arn
}

output "oidc_provider_arn" {
  description = "ARN of the GitHub OIDC provider in use (created or reused)."
  value       = local.oidc_provider_arn
}
