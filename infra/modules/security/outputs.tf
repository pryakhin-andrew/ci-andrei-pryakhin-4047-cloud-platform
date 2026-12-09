output "alb_sg_id" {
  value = aws_security_group.alb.id
}

output "nodes_sg_id" {
  value = aws_security_group.nodes.id
}

output "db_sg_id" {
  value = aws_security_group.db.id
}

output "instance_profiles" {
  value = { for k, p in aws_iam_instance_profile.this : k => p.name }
}

output "role_arns" {
  value = { for k, r in aws_iam_role.this : k => r.arn }
}

output "ssm_prefix" {
  value = "/${var.prefix}"
}

output "nodeport_http" {
  value = var.nodeport_http
}
