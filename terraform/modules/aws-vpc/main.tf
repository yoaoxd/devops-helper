terraform {
  required_version = ">= 1.7"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 6.0" }
  }
}

variable "name" { type = string }

variable "cidr" {
  type = string
  validation {
    condition     = can(cidrnetmask(var.cidr)) && try(tonumber(split("/", var.cidr)[1]) >= 16 && tonumber(split("/", var.cidr)[1]) <= 24, false)
    error_message = "Choose an IPv4 /16 through /24."
  }
}

variable "zones" {
  type        = map(number)
  description = "Availability zone to stable four-bit subnet index."
  validation {
    condition     = length(var.zones) >= 2 && length(distinct(values(var.zones))) == length(var.zones) && alltrue([for i in values(var.zones) : i == floor(i) && i >= 0 && i <= 15])
    error_message = "Use at least two AZs with unique indexes from 0 to 15."
  }
}

resource "aws_vpc" "this" {
  cidr_block           = var.cidr
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags                 = { Name = var.name }
}

resource "aws_subnet" "private" {
  for_each                = var.zones
  vpc_id                  = aws_vpc.this.id
  availability_zone       = each.key
  cidr_block              = cidrsubnet(var.cidr, 4, each.value)
  map_public_ip_on_launch = false
  tags                    = { Name = "${var.name}-${each.key}" }
}

resource "aws_route_table" "private" {
  vpc_id = aws_vpc.this.id
  tags   = { Name = "${var.name}-private" }
}

resource "aws_route_table_association" "private" {
  for_each       = aws_subnet.private
  subnet_id      = each.value.id
  route_table_id = aws_route_table.private.id
}

output "id" { value = aws_vpc.this.id }
output "subnets" { value = { for k, s in aws_subnet.private : k => s.id } }
output "ranges" { value = { for k, s in aws_subnet.private : k => s.cidr_block } }
