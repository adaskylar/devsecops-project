output "app_server_public_ip" {
  value       = aws_instance.app_server.public_ip
  description = "The public IP address of the app server"
}

output "ecr_repository_url" {
  value = aws_ecr_repository.app_repo.repository_url
  description = "The URL of the ECR repository"
}