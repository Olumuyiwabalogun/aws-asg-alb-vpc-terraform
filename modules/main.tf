# 1. NETWORK LAYOUT
resource "aws_vpc" "my_vpc" {
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = { Name = "scratch-asg-vpc" }
}

resource "aws_internet_gateway" "my_igw" {
  vpc_id = aws_vpc.my_vpc.id
  tags   = { Name = "scratch-igw" }
}

resource "aws_subnet" "my_subnet" {
  for_each          = toset(var.subnet_names)
  vpc_id            = aws_vpc.my_vpc.id
  cidr_block        = cidrsubnet(aws_vpc.my_vpc.cidr_block, 8, index(var.subnet_names, each.value))
  availability_zone = element(var.aws_zones, index(var.subnet_names, each.value))
  
  map_public_ip_on_launch = true # Ensures our web instances can communicate out

  tags = { Name = each.value }
}

# 2. ROUTING LOGIC
resource "aws_route_table" "public_rt" {
  vpc_id = aws_vpc.my_vpc.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.my_igw.id
  }

  tags = { Name = "scratch-public-rt" }
}

resource "aws_route_table_association" "rt_assoc" {
  for_each       = toset(var.subnet_names)
  subnet_id      = aws_subnet.my_subnet[each.key].id
  route_table_id = aws_route_table.public_rt.id
}

# 3. TIERED SECURITY GROUPS (Hardened Chained Pattern)
resource "aws_security_group" "alb_sg" {
  name        = "scratch-alb-sg"
  description = "Allows public web traffic to the load balancer"
  vpc_id      = aws_vpc.my_vpc.id

  ingress {
    description = "Allow public HTTP"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description = "Allow all outbound to backend"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_security_group" "instance_sg" {
  name        = "scratch-instance-sg"
  description = "Isolates instances so they ONLY accept traffic from the ALB"
  vpc_id      = aws_vpc.my_vpc.id

  ingress {
    description     = "Allow HTTP strictly from ALB Security Group"
    from_port       = 80
    to_port         = 80
    protocol        = "tcp"
    security_groups = [aws_security_group.alb_sg.id] # <-- Chained rule
  }

  egress {
    description = "Allow outbound to internet for package updates"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# 4. APPLICATION LOAD BALANCER
resource "aws_lb" "my_alb" {
  name               = "scratch-web-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb_sg.id]
  subnets            = [for s in aws_subnet.my_subnet : s.id]
}

resource "aws_lb_target_group" "my_tg" {
  name     = "scratch-asg-tg82"
  port     = 80
  protocol = "HTTP"
  vpc_id   = aws_vpc.my_vpc.id

  health_check {
    path                = "/"
    protocol            = "HTTP"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 2
  }
}

resource "aws_lb_listener" "http_listener" {
  load_balancer_arn = aws_lb.my_alb.arn
  port              = "80"
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.my_tg.arn
  }
}

# 5. AUTO SCALING COMPONENT (With Advanced User Data Dashboard)
resource "aws_launch_template" "asg_template" {
  name_prefix   = "scratch-web-template-"
  image_id      = var.ami_id
  instance_type = var.instance_type

  vpc_security_group_ids = [aws_security_group.instance_sg.id]

  # Advanced User Data script utilizing IMDSv2 metadata tokens
  user_data = base64encode(<<-EOF
    #!/bin/bash
    yum update -y
    yum install -y httpd stress
    systemctl enable httpd
    systemctl start httpd

    # Fetch IMDSv2 token for secure metadata access
    TOKEN=$(curl -s -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 21600")

    # Dynamic system queries
    INSTANCE_ID=$(curl -s -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/instance-id)
    LOCAL_IP=$(curl -s -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/local-ipv4)
    AVAIL_ZONE=$(curl -s -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/placement/availability-zone)

    # Build an interactive monitoring dashboard webpage
    cat <<HTML > /var/www/html/index.html
    <!DOCTYPE html>
    <html>
    <head>
        <title>Infrastructure Automation Dashboard</title>
        <style>
            body { font-family: Arial, sans-serif; background-color: #f4f6f9; margin: 40px; color: #333; }
            .card { background: white; padding: 30px; border-radius: 8px; box-shadow: 0 4px 6px rgba(0,0,0,0.1); max-width: 600px; margin: 0 auto; }
            h1 { color: #232f3e; border-bottom: 2px solid #ff9900; padding-bottom: 10px; }
            .metric { margin: 15px 0; font-size: 18px; }
            .label { font-weight: bold; color: #666; }
            .badge { background: #ff9900; color: white; padding: 4px 8px; border-radius: 4px; font-weight: bold; }
        </style>
    </head>
    <body>
        <div class="card">
            <h1>Day 5 ASG Deployment Successful</h1>
            <div class="metric"><span class="label">Instance ID:</span> <span class="badge">$INSTANCE_ID</span></div>
            <div class="metric"><span class="label">Availability Zone:</span> <span>$AVAIL_ZONE</span></div>
            <div class="metric"><span class="label">Private IPv4 Address:</span> <span>$LOCAL_IP</span></div>
            <hr>
            <p style="color: #888; font-size: 12px;">Refreshed from AWS Application Load Balancer target pool tracking.</p>
        </div>
    </body>
    </html>
    HTML
  EOF
  )

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_autoscaling_group" "web_asg" {
  name_prefix         = "scratch-asg-"
  desired_capacity    = 2
  max_size            = 3
  min_size            = 1
  vpc_zone_identifier = [for s in aws_subnet.my_subnet : s.id]
  target_group_arns   = [aws_lb_target_group.my_tg.arn]

  health_check_type         = "ELB"
  health_check_grace_period = 120

  launch_template {
    id      = aws_launch_template.asg_template.id
    version = "$Latest"
  }

  tag {
    key                 = "Name"
    value               = "scratch-asg-worker"
    propagate_at_launch = true
  }
}

# 6. OUTPUT THE LOAD BALANCER ENDPOINT TO TERMINAL
output "alb_dns_name" {
  value       = aws_lb.my_alb.dns_name
  description = "The public URL of your Application Load Balancer"
}