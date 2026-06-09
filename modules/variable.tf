variable "vpc_cidr" {
  type = string
}

variable "subnet_names" {
  type = list(string)
}

variable "aws_zones" {
  type = list(string)
}

variable "ami_id" {
  type = string
}

variable "instance_type" {
  type    = string
  default = "t2.micro"
}