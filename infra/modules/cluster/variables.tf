variable "prefix" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "ami_id" {
  type = string
}

variable "instance_type" {
  type = string
}

variable "public_subnet_ids" {
  type = list(string)
}

variable "app_subnet_ids" {
  type = list(string)
}

variable "server_private_ip" {
  type = string
}

variable "alb_sg_id" {
  type = string
}

variable "nodes_sg_id" {
  type = string
}

variable "server_instance_profile" {
  type = string
}

variable "agent_instance_profile" {
  type = string
}

variable "agent_min" {
  type = number
}

variable "agent_max" {
  type = number
}

variable "asg_cpu_target" {
  type = number
}

variable "nodeport_http" {
  type = number
}

variable "server_user_data" {
  type = string
}

variable "agent_user_data" {
  type = string
}
