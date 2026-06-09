variable "root_vpc_cidr" {
  type    = string
  default = "10.0.0.0/16"
}

variable "root_subnet_names" {
  type    = list(string)
  default = ["subnet-az1", "subnet-az2", "subnet-az3"]
}

variable "root_aws_zones" {
  type    = list(string)
  default = ["us-east-1a", "us-east-1b", "us-east-1c"]
}