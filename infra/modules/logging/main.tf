locals {
  log_groups = toset(["k8s", "postgres", "clickhouse", "bootstrap"])
  disk_paths = {
    node = ["/"]
    db   = ["/", "/var/lib/postgresql"]
  }
}

resource "aws_cloudwatch_log_group" "this" {
  for_each          = local.log_groups
  name              = "/${var.prefix}/${each.key}"
  retention_in_days = var.log_retention_days
}

resource "aws_ssm_parameter" "cw_agent" {
  for_each = local.disk_paths

  name = "AmazonCloudWatch-${var.prefix}-${each.key}"
  type = "String"
  value = jsonencode({
    agent = {
      run_as_user = "cwagent"
    }
    metrics = {
      namespace = "CWAgent"
      append_dimensions = {
        InstanceId           = "$${aws:InstanceId}"
        AutoScalingGroupName = "$${aws:AutoScalingGroupName}"
      }
      aggregation_dimensions = [["InstanceId"], ["AutoScalingGroupName"]]
      metrics_collected = {
        mem = { measurement = ["mem_used_percent"] }
        disk = {
          measurement = ["used_percent"]
          resources   = each.value
          drop_device = true
        }
      }
    }
    logs = {
      logs_collected = {
        files = {
          collect_list = concat(
            [{
              file_path       = "/var/log/platform-bootstrap.log"
              log_group_name  = aws_cloudwatch_log_group.this["bootstrap"].name
              log_stream_name = "{instance_id}"
            }],
            each.key == "db" ? [
              {
                file_path       = "/var/log/postgresql/postgresql-18-main.log"
                log_group_name  = aws_cloudwatch_log_group.this["postgres"].name
                log_stream_name = "{instance_id}"
              },
              {
                file_path       = "/var/log/clickhouse-server/clickhouse-server.log"
                log_group_name  = aws_cloudwatch_log_group.this["clickhouse"].name
                log_stream_name = "{instance_id}"
              },
            ] : []
          )
        }
      }
    }
  })
}

resource "aws_cloudwatch_query_definition" "request_trace" {
  name            = "${var.prefix}/trace-request-id"
  log_group_names = [aws_cloudwatch_log_group.this["k8s"].name]
  query_string    = <<-EOT
    fields @timestamp, kubernetes.pod_name, kubernetes.host, app.method, app.path, app.status, app.duration_ms, app.request_id
    | filter app.request_id = "PUT_REQUEST_ID_HERE"
    | sort @timestamp asc
  EOT
}

resource "aws_cloudwatch_query_definition" "errors" {
  name            = "${var.prefix}/app-5xx"
  log_group_names = [aws_cloudwatch_log_group.this["k8s"].name]
  query_string    = <<-EOT
    fields @timestamp, kubernetes.pod_name, app.request_id, app.path, app.status, app.msg
    | filter app.status >= 500
    | sort @timestamp desc
    | limit 100
  EOT
}
