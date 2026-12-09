output "postgres_instance_ids" {
  value = { for k, i in aws_instance.postgres : k => i.id }
}

output "clickhouse_instance_id" {
  value = one(aws_instance.clickhouse[*].id)
}

output "pg_data_volume_ids" {
  value = { for k, v in aws_ebs_volume.pg_data : k => v.id }
}
