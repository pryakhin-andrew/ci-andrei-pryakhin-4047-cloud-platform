output "bucket" {
  value = aws_s3_bucket.data.id
}

output "bucket_arn" {
  value = aws_s3_bucket.data.arn
}

output "snapshot_tag" {
  value = { Snapshot = "${var.prefix}-db-data" }
}
