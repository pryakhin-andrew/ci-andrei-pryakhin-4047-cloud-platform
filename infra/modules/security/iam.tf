data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

locals {
  ssm_arn = "arn:aws:ssm:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:parameter/${var.prefix}"
  roles   = toset(["k3s-server", "k3s-agent", "db"])
}

data "aws_iam_policy_document" "ec2_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "this" {
  for_each           = local.roles
  name               = "${var.prefix}-${each.key}"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
}

resource "aws_iam_instance_profile" "this" {
  for_each = local.roles
  name     = "${var.prefix}-${each.key}"
  role     = aws_iam_role.this[each.key].name
}

resource "aws_iam_role_policy_attachment" "ssm_core" {
  for_each   = local.roles
  role       = aws_iam_role.this[each.key].name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_role_policy_attachment" "cloudwatch_agent" {
  for_each   = local.roles
  role       = aws_iam_role.this[each.key].name
  policy_arn = "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"
}

data "aws_iam_policy_document" "node_common" {
  statement {
    sid       = "ReadBootstrapScripts"
    actions   = ["s3:GetObject"]
    resources = ["${var.bucket_arn}/bootstrap/*"]
  }
  statement {
    sid       = "ListBucket"
    actions   = ["s3:ListBucket"]
    resources = [var.bucket_arn]
  }
  statement {
    sid       = "K3sJoinToken"
    actions   = ["ssm:GetParameter"]
    resources = ["${local.ssm_arn}/k3s/token"]
  }
  statement {
    sid       = "EcrAuth"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }
  statement {
    sid       = "EcrPullOwnImage"
    actions   = ["ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer", "ecr:BatchCheckLayerAvailability"]
    resources = [var.ecr_repository_arn]
  }
  statement {
    sid       = "AppAttachments"
    actions   = ["s3:GetObject", "s3:PutObject"]
    resources = ["${var.bucket_arn}/items/*"]
  }
}

data "aws_iam_policy_document" "server_extra" {
  statement {
    sid       = "FindTerminatedNodes"
    actions   = ["ec2:DescribeInstances"]
    resources = ["*"]
  }
  statement {
    sid       = "ReadDeployBundles"
    actions   = ["s3:GetObject"]
    resources = ["${var.bucket_arn}/deploy/*"]
  }
  statement {
    sid     = "AppSecretsForKubernetesSecret"
    actions = ["ssm:GetParameter"]
    resources = [
      "${local.ssm_arn}/app/*",
      "${local.ssm_arn}/config/*",
      "${local.ssm_arn}/db/app_rw",
      "${local.ssm_arn}/db/clickhouse",
    ]
  }
}

data "aws_iam_policy_document" "db" {
  statement {
    sid       = "ReadBootstrapScripts"
    actions   = ["s3:GetObject"]
    resources = ["${var.bucket_arn}/bootstrap/*"]
  }
  statement {
    sid       = "Backups"
    actions   = ["s3:GetObject", "s3:PutObject"]
    resources = ["${var.bucket_arn}/backups/*"]
  }
  statement {
    sid       = "ListBucket"
    actions   = ["s3:ListBucket"]
    resources = [var.bucket_arn]
  }
  statement {
    sid       = "DbSecrets"
    actions   = ["ssm:GetParameter"]
    resources = ["${local.ssm_arn}/db/*"]
  }
}

resource "aws_iam_role_policy" "server" {
  name   = "${var.prefix}-k3s-server"
  role   = aws_iam_role.this["k3s-server"].id
  policy = data.aws_iam_policy_document.node_common.json
}

resource "aws_iam_role_policy" "server_extra" {
  name   = "${var.prefix}-k3s-server-deploy"
  role   = aws_iam_role.this["k3s-server"].id
  policy = data.aws_iam_policy_document.server_extra.json
}

resource "aws_iam_role_policy" "agent" {
  name   = "${var.prefix}-k3s-agent"
  role   = aws_iam_role.this["k3s-agent"].id
  policy = data.aws_iam_policy_document.node_common.json
}

resource "aws_iam_role_policy" "db" {
  name   = "${var.prefix}-db"
  role   = aws_iam_role.this["db"].id
  policy = data.aws_iam_policy_document.db.json
}
