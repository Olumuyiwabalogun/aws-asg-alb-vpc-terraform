data "aws_ami" "amazon_linux_2" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["amzn2-ami-hvm-*-x86_64-gp2"]
  }
}

module "elastic_infra" {
  source = "./modules"

  vpc_cidr      = var.root_vpc_cidr      
  subnet_names  = var.root_subnet_names   
  aws_zones     = var.root_aws_zones     
  ami_id        = data.aws_ami.amazon_linux_2.id
  instance_type = "t2.micro"
} 

# NEW: Catch the output from the child module and print it to your terminal
output "root_alb_dns_name" {
  value       = module.elastic_infra.alb_dns_name
  description = "The public URL of your Application Load Balancer"
}