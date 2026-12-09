variable "prefix" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "bucket_arn" {
  type = string
}

variable "ecr_repository_arn" {
  type = string
}

variable "generated_password_length" {
  type = number
}

variable "nodeport_http" {
  type    = number
  default = 30080
}
