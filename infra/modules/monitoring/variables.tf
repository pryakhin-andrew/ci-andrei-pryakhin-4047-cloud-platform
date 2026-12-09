variable "prefix" {
  type = string
}

variable "region" {
  type = string
}

variable "alarm_email" {
  type = string
}

variable "monthly_budget_usd" {
  type = number
}

variable "alert_cpu_pct" {
  type = number
}

variable "alert_5xx_per_min" {
  type = number
}

variable "replication_lag_seconds" {
  type    = number
  default = 60
}

variable "alb_arn_suffix" {
  type = string
}

variable "target_group_arn_suffix" {
  type = string
}

variable "asg_name" {
  type = string
}

variable "db_metric_namespace" {
  type = string
}
