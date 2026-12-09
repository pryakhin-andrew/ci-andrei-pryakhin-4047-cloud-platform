locals {
  postgres_nodes = {
    primary = { subnet = var.db_subnets[0], ip = var.ips.primary }
    replica = { subnet = var.db_subnets[1], ip = var.ips.replica }
  }
  templates = merge(
    { postgres = { instance_type = var.instance_type, user_data = var.postgres_user_data } },
    var.clickhouse_enabled ? { clickhouse = { instance_type = var.clickhouse_instance_type, user_data = var.clickhouse_user_data } } : {}
  )
}

resource "aws_launch_template" "db" {
  for_each = local.templates

  name          = "${var.prefix}-${each.key}"
  image_id      = var.ami_id
  instance_type = each.value.instance_type
  user_data     = base64encode(each.value.user_data)

  update_default_version = true

  iam_instance_profile {
    name = var.instance_profile
  }

  metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
    instance_metadata_tags      = "enabled"
  }

  block_device_mappings {
    device_name = "/dev/sda1"
    ebs {
      volume_size           = 12
      volume_type           = "gp3"
      encrypted             = true
      delete_on_termination = true
    }
  }

  tag_specifications {
    resource_type = "volume"
    tags = {
      Name = "${var.prefix}-${each.key}-root"
    }
  }

  lifecycle {
    ignore_changes = [image_id]
  }
}

resource "aws_ebs_volume" "pg_data" {
  for_each = local.postgres_nodes

  availability_zone = each.value.subnet.az
  size              = var.data_volume_size
  type              = "gp3"
  encrypted         = true

  tags = merge(var.snapshot_tags, {
    Name = "${var.prefix}-pg-${each.key}-data"
  })
}

resource "aws_instance" "postgres" {
  for_each = local.postgres_nodes

  subnet_id              = each.value.subnet.id
  private_ip             = each.value.ip
  vpc_security_group_ids = [var.db_sg_id]

  launch_template {
    id      = aws_launch_template.db["postgres"].id
    version = aws_launch_template.db["postgres"].latest_version
  }

  tags = {
    Name         = "${var.prefix}-pg-${each.key}"
    Role         = "postgres"
    DbRole       = each.key
    DataVolumeId = aws_ebs_volume.pg_data[each.key].id
  }

  lifecycle {
    ignore_changes = [launch_template, user_data]
  }
}

resource "aws_volume_attachment" "pg_data" {
  for_each = local.postgres_nodes

  device_name  = "/dev/sdf"
  volume_id    = aws_ebs_volume.pg_data[each.key].id
  instance_id  = aws_instance.postgres[each.key].id
  force_detach = true
}

resource "aws_instance" "clickhouse" {
  count = var.clickhouse_enabled ? 1 : 0

  subnet_id              = var.db_subnets[0].id
  private_ip             = var.ips.clickhouse
  vpc_security_group_ids = [var.db_sg_id]

  launch_template {
    id      = aws_launch_template.db["clickhouse"].id
    version = aws_launch_template.db["clickhouse"].latest_version
  }

  tags = {
    Name = "${var.prefix}-clickhouse"
    Role = "clickhouse"
  }

  lifecycle {
    ignore_changes = [launch_template, user_data]
  }
}
