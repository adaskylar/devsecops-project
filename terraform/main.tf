terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 4.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

# An AWS ECR repository to store our Docker image
resource "aws_ecr_repository" "app_repo" {
  name                 = "devsecops-app-repo"
  image_tag_mutability = "MUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }
}

# A security group to allow inbound traffic on port 5000 and 22
resource "aws_security_group" "app_sg" {
  name        = "devsecops-app-sg"
  description = "Allow inbound traffic to our DevSecOps app"
  ingress {
    from_port   = 5000
    to_port     = 5000
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# An EC2 instance to run our Docker container
resource "aws_instance" "app_server" {
  ami           = "ami-0c55b159cbfafe1f0" # Amazon Linux 2 AMI in us-east-1
  instance_type = var.instance_type
  vpc_security_group_ids = [aws_security_group.app_sg.id]
  key_name      = "your-key-pair-name" # <-- IMPORTANT: REPLACE THIS

  user_data = <<-EOF
              #!/bin/bash
              yum update -y
              amazon-linux-extras install docker -y
              service docker start
              usermod -a -G docker ec2-user
              EOF
  tags = {
    Name = "DevSecOps-App-Server"
  }
}

# This `null_resource` handles the deployment using remote-exec
resource "null_resource" "app_deployer" {
  depends_on = [aws_instance.app_server]

  triggers = {
    ecr_url = aws_ecr_repository.app_repo.repository_url
    instance_ip = aws_instance.app_server.public_ip
  }

  connection {
    type     = "ssh"
    user     = "ec2-user"
    private_key = file("~/.ssh/your-key.pem") # <-- IMPORTANT: REPLACE THIS
    host     = aws_instance.app_server.public_ip
    timeout  = "5m"
  }

  provisioner "remote-exec" {
    inline = [
      "aws ecr get-login-password --region ${var.aws_region} | docker login --username AWS --password-stdin ${aws_ecr_repository.app_repo.repository_url}",
      "docker pull ${aws_ecr_repository.app_repo.repository_url}:latest",
      "docker stop my-app-container || true",
      "docker rm my-app-container || true",
      "docker run -d --name my-app-container -p 80:5000 ${aws_ecr_repository.app_repo.repository_url}:latest"
    ]
  }
}