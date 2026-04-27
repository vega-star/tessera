terraform {
  required_version = ">= 1.3.0"

  # Partial backend configuration — the remaining arguments (bucket, key,
  # region, dynamodb_table) are injected via -backend-config flags at
  # `terraform init` time so that the same root module can manage state for
  # any number of organisations and repositories without re-writing this file.
  #
  # Expected S3 key layout:
  #   manage-repos/<organization>/<repository_name>/terraform.tfstate
  #
  # Required AWS resources (provisioned separately):
  #   - S3 bucket  : vars.TF_STATE_BUCKET  (versioning + SSE enabled)
  #   - DynamoDB   : vars.TF_STATE_LOCK_TABLE  (LockID partition key, PAY_PER_REQUEST)
  #   - IAM role   : secrets.AWS_ROLE_ARN  (assumed via OIDC from GitHub Actions)
  backend "s3" {}

  required_providers {
    github = {
      source  = "integrations/github"
      version = "~> 6.0"
    }
    http = {
      source  = "hashicorp/http"
      version = "~> 3.0"
    }
  }
}

provider "github" {
  owner = var.github_owner

  app_auth {
    id              = var.github_app_id
    installation_id = var.github_app_installation_id
    pem_file        = var.github_app_pem_file
  }
}
