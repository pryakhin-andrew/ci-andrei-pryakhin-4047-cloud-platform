variable "prefix" {
  description = "Variant resource_prefix: every resource name starts with it"
  type        = string
}

variable "region" {
  type = string
}

variable "azs" {
  description = "Two availability zones"
  type        = list(string)
  validation {
    condition     = length(var.azs) == 2
    error_message = "Exactly two availability zones are required."
  }
}

variable "vpc_cidr" {
  type = string
}

variable "theme" {
  description = "Variant theme, used as APP_NAME"
  type        = string
}

variable "app_owner" {
  type = string
}

variable "traffic_pattern" {
  type = string
  validation {
    condition     = contains(["steady", "spiky", "scheduled-peaks"], var.traffic_pattern)
    error_message = "traffic_pattern must be steady, spiky or scheduled-peaks."
  }
}

variable "rpo_minutes" {
  type = number
}

variable "rto_minutes" {
  type = number
}

variable "monthly_budget_usd" {
  type = number
}

variable "db_engine" {
  type = string
  validation {
    condition     = var.db_engine == "postgresql"
    error_message = "This platform implements the postgresql variant."
  }
}

variable "clickhouse_required" {
  type = bool
}

variable "cluster" {
  type = string
  validation {
    condition     = var.cluster == "k3s-on-autoscaled-vms"
    error_message = "This platform implements the k3s-on-autoscaled-vms variant."
  }
}

variable "hpa_cpu_target" {
  type = number
}

variable "password_min_length" {
  type = number
}

variable "password_require_symbol" {
  type = bool
}

variable "generated_password_length" {
  type = number
  validation {
    condition     = var.generated_password_length >= 13
    error_message = "Generated passwords must be at least password_min_length (13) long."
  }
}

variable "alert_cpu_pct" {
  type = number
}

variable "alert_5xx_per_min" {
  type = number
}

variable "backup_retention_days" {
  type = number
}

variable "asg_cpu_target" {
  description = "Node-level target tracking for a steady traffic pattern: modest, below alert_cpu_pct"
  type        = number
}

variable "instance_type" {
  type = string
}

variable "clickhouse_instance_type" {
  type = string
}

variable "agent_min" {
  type = number
}

variable "agent_max" {
  type = number
}

variable "k3s_version" {
  type = string
}

variable "ecr_credential_provider_version" {
  type = string
}

variable "github_oidc_sub_prefix" {
  description = "GitHub OIDC subject prefix of the repository allowed to deploy, in the immutable format repo:owner@ownerId/name@repoId"
  type        = string
}

variable "alarm_email" {
  description = "Email for alarms and the budget. Set it in local.auto.tfvars, not in git"
  type        = string
}

variable "log_retention_days" {
  type = number
}
