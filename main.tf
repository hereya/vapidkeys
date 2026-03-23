terraform {
  required_version = ">= 1.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 4.0"
    }
    external = {
      source  = "hashicorp/external"
      version = ">= 2.0"
    }
    null = {
      source  = "hashicorp/null"
      version = ">= 3.0"
    }
    random = {
      source  = "hashicorp/random"
      version = ">= 3.0"
    }
  }
}

# Generate a random ID for unique SSM parameter names (stable in TF state)
resource "random_id" "unique_suffix" {
  byte_length = 4
}

locals {
  public_key_param  = "/vapid/public-key-${random_id.unique_suffix.hex}"
  private_key_param = "/vapid/private-key-${random_id.unique_suffix.hex}"
}

# Install npm dependencies (only when package.json changes)
resource "null_resource" "npm_install" {
  triggers = {
    package_json = filemd5("${path.module}/package.json")
  }

  provisioner "local-exec" {
    command     = "npm install"
    working_dir = path.module
  }
}

# Generate VAPID keys - checks SSM first, generates only if not found
data "external" "vapid_keys" {
  program = ["node", "${path.module}/generate-vapid.js"]

  query = {
    public_key_param  = local.public_key_param
    private_key_param = local.private_key_param
  }

  depends_on = [null_resource.npm_install]
}

# Store VAPID public key in SSM Parameter Store
resource "aws_ssm_parameter" "vapid_public_key" {
  name      = local.public_key_param
  type      = "String"
  value     = data.external.vapid_keys.result.public_key
  overwrite = true

  lifecycle {
    ignore_changes = [value]
  }
}

# Store VAPID private key in SSM Parameter Store (encrypted)
resource "aws_ssm_parameter" "vapid_private_key" {
  name      = local.private_key_param
  type      = "SecureString"
  value     = data.external.vapid_keys.result.private_key
  overwrite = true

  lifecycle {
    ignore_changes = [value]
  }
}

# Outputs

output "vapid_public_key" {
  description = "ARN of SSM parameter containing VAPID public key"
  value       = aws_ssm_parameter.vapid_public_key.arn
}

output "vapid_private_key" {
  description = "ARN of SSM parameter containing VAPID private key"
  value       = aws_ssm_parameter.vapid_private_key.arn
}
