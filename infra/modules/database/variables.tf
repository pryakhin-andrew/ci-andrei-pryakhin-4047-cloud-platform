variable "prefix" {
  type = string
}

variable "ami_id" {
  type = string
}

variable "instance_type" {
  type = string
}

variable "clickhouse_instance_type" {
  type = string
}

variable "clickhouse_enabled" {
  type = bool
}

variable "db_subnets" {
  description = "Two db subnets: index 0 hosts the primary and ClickHouse, index 1 the replica"
  type = list(object({
    id = string
    az = string
  }))
}

variable "db_sg_id" {
  type = string
}

variable "instance_profile" {
  type = string
}

variable "ips" {
  type = object({
    primary    = string
    replica    = string
    clickhouse = string
  })
}

variable "data_volume_size" {
  type    = number
  default = 10
}

variable "snapshot_tags" {
  type = map(string)
}

variable "postgres_user_data" {
  type = string
}

variable "clickhouse_user_data" {
  type = string
}
