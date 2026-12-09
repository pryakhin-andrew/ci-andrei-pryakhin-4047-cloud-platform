locals {
  node_roles = {
    server = { profile = var.server_instance_profile, user_data = var.server_user_data }
    agent  = { profile = var.agent_instance_profile, user_data = var.agent_user_data }
  }
}

resource "aws_launch_template" "node" {
  for_each = local.node_roles

  name          = "${var.prefix}-k3s-${each.key}"
  image_id      = var.ami_id
  instance_type = var.instance_type
  user_data     = base64encode(each.value.user_data)

  update_default_version = true
  vpc_security_group_ids = each.key == "agent" ? [var.nodes_sg_id] : null

  iam_instance_profile {
    name = each.value.profile
  }

  metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
    instance_metadata_tags      = "enabled"
  }

  monitoring {
    enabled = true
  }

  block_device_mappings {
    device_name = "/dev/sda1"
    ebs {
      volume_size           = 20
      volume_type           = "gp3"
      encrypted             = true
      delete_on_termination = true
    }
  }

  tag_specifications {
    resource_type = "instance"
    tags = {
      Name = "${var.prefix}-k3s-${each.key}"
      Role = "k3s-${each.key}"
    }
  }

  tag_specifications {
    resource_type = "volume"
    tags = {
      Name = "${var.prefix}-k3s-${each.key}-root"
    }
  }

  lifecycle {
    ignore_changes = [image_id]
  }
}

resource "aws_instance" "server" {
  subnet_id              = var.app_subnet_ids[0]
  private_ip             = var.server_private_ip
  vpc_security_group_ids = [var.nodes_sg_id]

  launch_template {
    id      = aws_launch_template.node["server"].id
    version = aws_launch_template.node["server"].latest_version
  }

  tags = {
    Name = "${var.prefix}-k3s-server"
    Role = "k3s-server"
  }

  lifecycle {
    ignore_changes = [launch_template, user_data]
  }
}

resource "aws_autoscaling_group" "agents" {
  name                      = "${var.prefix}-k3s-agents"
  min_size                  = var.agent_min
  max_size                  = var.agent_max
  desired_capacity          = var.agent_min
  vpc_zone_identifier       = var.app_subnet_ids
  target_group_arns         = [aws_lb_target_group.http.arn]
  health_check_type         = "EC2"
  health_check_grace_period = 300
  default_instance_warmup   = 180
  metrics_granularity       = "1Minute"
  enabled_metrics           = ["GroupDesiredCapacity", "GroupInServiceInstances"]

  launch_template {
    id      = aws_launch_template.node["agent"].id
    version = aws_launch_template.node["agent"].latest_version
  }

  instance_refresh {
    strategy = "Rolling"
    preferences {
      min_healthy_percentage = 50
    }
  }

  tag {
    key                 = "Name"
    value               = "${var.prefix}-k3s-agent"
    propagate_at_launch = true
  }

  tag {
    key                 = "Role"
    value               = "k3s-agent"
    propagate_at_launch = true
  }

  tag {
    key                 = "Project"
    value               = var.prefix
    propagate_at_launch = true
  }

  lifecycle {
    ignore_changes = [desired_capacity]
  }

  depends_on = [aws_instance.server]
}

resource "aws_autoscaling_policy" "cpu_target" {
  name                      = "${var.prefix}-k3s-agents-cpu"
  autoscaling_group_name    = aws_autoscaling_group.agents.name
  policy_type               = "TargetTrackingScaling"
  estimated_instance_warmup = 180

  target_tracking_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ASGAverageCPUUtilization"
    }
    target_value = var.asg_cpu_target
  }
}
