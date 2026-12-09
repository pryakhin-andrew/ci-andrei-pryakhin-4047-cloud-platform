output "repository_url" {
  value = aws_ecr_repository.app.repository_url
}

output "repository_arn" {
  value = aws_ecr_repository.app.arn
}

output "github_role_arn" {
  value = aws_iam_role.github.arn
}
