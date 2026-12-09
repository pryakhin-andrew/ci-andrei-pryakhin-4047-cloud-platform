locals {
  arch            = can(regex("^[a-z]+[0-9]+g", var.instance_type)) ? "arm64" : "amd64"
  namespace       = var.prefix
  metric_ns       = "${var.prefix}/Postgres"
  backup_calendar = var.rpo_minutes >= 60 ? "hourly" : "*:0/${var.rpo_minutes}"

  ips = {
    k3s_server = cidrhost(module.network.app_subnet_cidrs[0], 10)
    primary    = cidrhost(module.network.db_subnet_cidrs[0], 10)
    replica    = cidrhost(module.network.db_subnet_cidrs[1], 10)
    clickhouse = cidrhost(module.network.db_subnet_cidrs[0], 20)
  }

  bootstrap_files = {
    for f in fileset("${path.module}/vm", "*") : f => "${path.module}/vm/${f}"
  }
  all_bootstrap_files = merge(local.bootstrap_files, {
    "postgres_roles.sql" = "${path.module}/../app/sql/postgres_roles.sql"
  })
  role_files = {
    k3s        = ["common.sh", "k3s-server.sh", "k3s-agent.sh", "k3s-node-gc.sh"]
    postgres   = ["common.sh", "postgres.sh", "pg-backup.sh", "pg-metrics.sh", "pg-restore-test.sh", "pg-roles-check.sh", "postgres_roles.sql"]
    clickhouse = ["common.sh", "clickhouse.sh"]
  }
  role_hash = {
    for role, files in local.role_files : role => sha1(join("", [for f in files : filesha1(local.all_bootstrap_files[f])]))
  }

  common_env = {
    PREFIX     = var.prefix
    REGION     = var.region
    BUCKET     = module.storage.bucket
    SSM_PREFIX = module.security.ssm_prefix
    ARCH       = local.arch
  }

  user_data_template = "${path.module}/templates/user-data.sh.tftpl"
}

data "aws_ssm_parameter" "ubuntu" {
  name = "/aws/service/canonical/ubuntu/server/24.04/stable/current/${local.arch}/hvm/ebs-gp3/ami-id"
}

module "network" {
  source   = "./modules/network"
  prefix   = var.prefix
  vpc_cidr = var.vpc_cidr
  azs      = var.azs
}

module "storage" {
  source                = "./modules/storage"
  prefix                = var.prefix
  backup_retention_days = var.backup_retention_days
}

module "registry" {
  source                 = "./modules/registry"
  prefix                 = var.prefix
  github_oidc_sub_prefix = var.github_oidc_sub_prefix
  bucket_arn             = module.storage.bucket_arn
}

module "security" {
  source                    = "./modules/security"
  prefix                    = var.prefix
  vpc_id                    = module.network.vpc_id
  bucket_arn                = module.storage.bucket_arn
  ecr_repository_arn        = module.registry.repository_arn
  generated_password_length = var.generated_password_length
}

module "logging" {
  source             = "./modules/logging"
  prefix             = var.prefix
  log_retention_days = var.log_retention_days
}

resource "aws_s3_object" "bootstrap" {
  for_each = local.all_bootstrap_files

  bucket      = module.storage.bucket
  key         = "bootstrap/${each.key}"
  source      = each.value
  source_hash = filemd5(each.value)
}

resource "aws_ssm_parameter" "deploy_config" {
  name        = "/${var.prefix}/config/deploy"
  description = "Non-secret values the deploy script renders into the Kubernetes manifests"
  type        = "String"
  value = join("\n", [for k, v in {
    NAMESPACE               = local.namespace
    IMAGE_REPO              = module.registry.repository_url
    REGION                  = var.region
    BUCKET                  = module.storage.bucket
    APP_NAME                = var.theme
    APP_OWNER               = var.app_owner
    HPA_CPU_TARGET          = var.hpa_cpu_target
    PASSWORD_MIN_LENGTH     = var.password_min_length
    PASSWORD_REQUIRE_SYMBOL = var.password_require_symbol
    PG_PRIMARY_IP           = local.ips.primary
    CLICKHOUSE_IP           = local.ips.clickhouse
    LOG_GROUP_K8S           = module.logging.log_groups["k8s"]
  } : "${k}=\"${v}\""])
}

module "cluster" {
  source = "./modules/cluster"

  prefix                  = var.prefix
  vpc_id                  = module.network.vpc_id
  ami_id                  = nonsensitive(data.aws_ssm_parameter.ubuntu.value)
  instance_type           = var.instance_type
  public_subnet_ids       = module.network.public_subnet_ids
  app_subnet_ids          = module.network.app_subnet_ids
  server_private_ip       = local.ips.k3s_server
  alb_sg_id               = module.security.alb_sg_id
  nodes_sg_id             = module.security.nodes_sg_id
  server_instance_profile = module.security.instance_profiles["k3s-server"]
  agent_instance_profile  = module.security.instance_profiles["k3s-agent"]
  agent_min               = var.agent_min
  agent_max               = var.agent_max
  asg_cpu_target          = var.asg_cpu_target
  nodeport_http           = module.security.nodeport_http

  server_user_data = templatefile(local.user_data_template, {
    role   = "k3s-server"
    bucket = module.storage.bucket
    region = var.region
    env = merge(local.common_env, {
      BOOTSTRAP_HASH       = local.role_hash.k3s
      K3S_VERSION          = var.k3s_version
      K3S_SERVER_IP        = local.ips.k3s_server
      ECR_PROVIDER_VERSION = var.ecr_credential_provider_version
      CW_CONFIG            = module.logging.cw_agent_config["node"]
      NODEPORT_HTTP        = module.security.nodeport_http
    })
  })

  agent_user_data = templatefile(local.user_data_template, {
    role   = "k3s-agent"
    bucket = module.storage.bucket
    region = var.region
    env = merge(local.common_env, {
      BOOTSTRAP_HASH       = local.role_hash.k3s
      K3S_VERSION          = var.k3s_version
      K3S_SERVER_IP        = local.ips.k3s_server
      ECR_PROVIDER_VERSION = var.ecr_credential_provider_version
      CW_CONFIG            = module.logging.cw_agent_config["node"]
    })
  })

  depends_on = [aws_s3_object.bootstrap, module.security, module.network]
}

module "database" {
  source = "./modules/database"

  prefix                   = var.prefix
  ami_id                   = nonsensitive(data.aws_ssm_parameter.ubuntu.value)
  instance_type            = var.instance_type
  clickhouse_instance_type = var.clickhouse_instance_type
  clickhouse_enabled       = var.clickhouse_required
  db_subnets               = [for i in range(2) : { id = module.network.db_subnet_ids[i], az = var.azs[i] }]
  db_sg_id                 = module.security.db_sg_id
  instance_profile         = module.security.instance_profiles["db"]
  snapshot_tags            = module.storage.snapshot_tag
  ips = {
    primary    = local.ips.primary
    replica    = local.ips.replica
    clickhouse = local.ips.clickhouse
  }

  postgres_user_data = templatefile(local.user_data_template, {
    role   = "postgres"
    bucket = module.storage.bucket
    region = var.region
    env = merge(local.common_env, {
      BOOTSTRAP_HASH      = local.role_hash.postgres
      PG_PRIMARY_IP       = local.ips.primary
      APP_CIDRS           = join(" ", module.network.app_subnet_cidrs)
      DB_CIDRS            = join(" ", module.network.db_subnet_cidrs)
      PASSWORD_MIN_LENGTH = var.password_min_length
      BACKUP_CALENDAR     = local.backup_calendar
      RTO_MINUTES         = var.rto_minutes
      METRIC_NAMESPACE    = local.metric_ns
      CW_CONFIG           = module.logging.cw_agent_config["db"]
    })
  })

  clickhouse_user_data = templatefile(local.user_data_template, {
    role   = "clickhouse"
    bucket = module.storage.bucket
    region = var.region
    env = merge(local.common_env, {
      BOOTSTRAP_HASH = local.role_hash.clickhouse
      APP_CIDRS      = join(" ", module.network.app_subnet_cidrs)
      CW_CONFIG      = module.logging.cw_agent_config["db"]
    })
  })

  depends_on = [aws_s3_object.bootstrap, module.security, module.network]
}

module "monitoring" {
  source = "./modules/monitoring"

  prefix                  = var.prefix
  region                  = var.region
  alarm_email             = var.alarm_email
  monthly_budget_usd      = var.monthly_budget_usd
  alert_cpu_pct           = var.alert_cpu_pct
  alert_5xx_per_min       = var.alert_5xx_per_min
  alb_arn_suffix          = module.cluster.alb_arn_suffix
  target_group_arn_suffix = module.cluster.target_group_arn_suffix
  asg_name                = module.cluster.asg_name
  db_metric_namespace     = local.metric_ns
}
