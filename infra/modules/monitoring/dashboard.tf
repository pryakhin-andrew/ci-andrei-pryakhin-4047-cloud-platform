locals {
  lb = ["LoadBalancer", var.alb_arn_suffix]

  widgets = [
    {
      title   = "ALB requests per minute"
      metrics = [["AWS/ApplicationELB", "RequestCount", local.lb[0], local.lb[1], { stat = "Sum", period = 60 }]]
    },
    {
      title = "ALB 5xx per minute"
      metrics = [
        ["AWS/ApplicationELB", "HTTPCode_Target_5XX_Count", local.lb[0], local.lb[1], { stat = "Sum", period = 60 }],
        ["AWS/ApplicationELB", "HTTPCode_ELB_5XX_Count", local.lb[0], local.lb[1], { stat = "Sum", period = 60 }],
      ]
      annotations = { horizontal = [{ label = "alert", value = var.alert_5xx_per_min }] }
    },
    {
      title = "ALB target latency (s)"
      metrics = [
        ["AWS/ApplicationELB", "TargetResponseTime", local.lb[0], local.lb[1], { stat = "p50", period = 60 }],
        ["AWS/ApplicationELB", "TargetResponseTime", local.lb[0], local.lb[1], { stat = "p95", period = 60 }],
      ]
    },
    {
      title = "Healthy / unhealthy k3s targets"
      metrics = [
        ["AWS/ApplicationELB", "HealthyHostCount", "TargetGroup", var.target_group_arn_suffix, local.lb[0], local.lb[1], { stat = "Minimum", period = 60 }],
        ["AWS/ApplicationELB", "UnHealthyHostCount", "TargetGroup", var.target_group_arn_suffix, local.lb[0], local.lb[1], { stat = "Maximum", period = 60 }],
      ]
    },
    {
      title       = "Node CPU % (per instance)"
      metrics     = [[{ expression = "SEARCH('{AWS/EC2,InstanceId} MetricName=\"CPUUtilization\"', 'Average', 60)", id = "cpu" }]]
      annotations = { horizontal = [{ label = "alert", value = var.alert_cpu_pct }] }
    },
    {
      title   = "Node memory % (CloudWatch agent)"
      metrics = [[{ expression = "SEARCH('{CWAgent,InstanceId} MetricName=\"mem_used_percent\"', 'Average', 60)", id = "mem" }]]
    },
    {
      title   = "k3s agents in the Auto Scaling group"
      metrics = [["AWS/AutoScaling", "GroupInServiceInstances", "AutoScalingGroupName", var.asg_name, { stat = "Maximum", period = 60 }]]
    },
    {
      title = "PostgreSQL replication lag (s) and replicas"
      metrics = [
        [var.db_metric_namespace, "ReplicationLagSeconds", "Cluster", "campus", { stat = "Maximum", period = 60 }],
        [var.db_metric_namespace, "ConnectedReplicas", "Cluster", "campus", { stat = "Minimum", period = 60 }],
      ]
    },
    {
      title   = "PostgreSQL connections"
      metrics = [[{ expression = "SEARCH('{${var.db_metric_namespace},Cluster,Role} MetricName=\"Connections\"', 'Maximum', 60)", id = "conn" }]]
    },
    {
      title   = "DB disk used %"
      metrics = [[{ expression = "SEARCH('{CWAgent,InstanceId,fstype,path} MetricName=\"disk_used_percent\"', 'Maximum', 300)", id = "disk" }]]
    },
  ]
}

resource "aws_cloudwatch_dashboard" "this" {
  dashboard_name = var.prefix
  dashboard_body = jsonencode({
    widgets = [
      for i, w in local.widgets : {
        type   = "metric"
        x      = (i % 2) * 12
        y      = floor(i / 2) * 6
        width  = 12
        height = 6
        properties = merge({
          title   = w.title
          region  = var.region
          view    = "timeSeries"
          stacked = false
          metrics = w.metrics
        }, try({ annotations = w.annotations }, {}))
      }
    ]
  })
}
