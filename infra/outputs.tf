output "app_url" {
  value = "https://${module.cluster.alb_dns_name}"
}

output "alb_dns_name" {
  value = module.cluster.alb_dns_name
}

output "bucket" {
  value = module.storage.bucket
}

output "ecr_repository_url" {
  value = module.registry.repository_url
}

output "github_actions_role_arn" {
  value = module.registry.github_role_arn
}

output "k3s_server_instance_id" {
  value = module.cluster.server_instance_id
}

output "agents_asg_name" {
  value = module.cluster.asg_name
}

output "postgres_instance_ids" {
  value = module.database.postgres_instance_ids
}

output "clickhouse_instance_id" {
  value = module.database.clickhouse_instance_id
}

output "private_ips" {
  value = local.ips
}

output "subnets" {
  value = module.network.subnets
}

output "dashboard_url" {
  value = module.monitoring.dashboard_url
}

output "variant" {
  value = {
    prefix                  = var.prefix
    theme                   = var.theme
    vpc_cidr                = var.vpc_cidr
    traffic_pattern         = var.traffic_pattern
    rpo_minutes             = var.rpo_minutes
    rto_minutes             = var.rto_minutes
    monthly_budget_usd      = var.monthly_budget_usd
    db_engine               = var.db_engine
    clickhouse_required     = var.clickhouse_required
    cluster                 = var.cluster
    hpa_cpu_target          = var.hpa_cpu_target
    password_min_length     = var.password_min_length
    password_require_symbol = var.password_require_symbol
    alert_cpu_pct           = var.alert_cpu_pct
    alert_5xx_per_min       = var.alert_5xx_per_min
    backup_retention_days   = var.backup_retention_days
    backup_schedule         = local.backup_calendar
  }
}
