output "log_groups" {
  value = { for k, g in aws_cloudwatch_log_group.this : k => g.name }
}

output "cw_agent_config" {
  value = { for k, p in aws_ssm_parameter.cw_agent : k => p.name }
}
