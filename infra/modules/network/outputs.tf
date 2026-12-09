output "vpc_id" {
  value = aws_vpc.this.id
}

output "vpc_cidr" {
  value = aws_vpc.this.cidr_block
}

output "public_subnet_ids" {
  value = [for i in range(length(var.azs)) : aws_subnet.this["public-${i}"].id]
}

output "app_subnet_ids" {
  value = [for i in range(length(var.azs)) : aws_subnet.this["app-${i}"].id]
}

output "db_subnet_ids" {
  value = [for i in range(length(var.azs)) : aws_subnet.this["db-${i}"].id]
}

output "app_subnet_cidrs" {
  value = [for i in range(length(var.azs)) : aws_subnet.this["app-${i}"].cidr_block]
}

output "db_subnet_cidrs" {
  value = [for i in range(length(var.azs)) : aws_subnet.this["db-${i}"].cidr_block]
}

output "subnets" {
  value = { for k, s in aws_subnet.this : k => { id = s.id, cidr = s.cidr_block, az = s.availability_zone } }
}
