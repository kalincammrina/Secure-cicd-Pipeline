output "app_url" {
  description = "The app's health check (works once the first deploy has run)."
  value       = "http://${aws_instance.k3s.public_ip}:30080/healthz"
}

output "instance_id" {
  value = aws_instance.k3s.id
}

output "connect" {
  description = "Open a shell on the VM (no SSH needed)."
  value       = "aws ssm start-session --target ${aws_instance.k3s.id} --region ${var.region}"
}

output "stop" {
  description = "Stop the VM when you're not using it (the public IP changes on the next start)."
  value       = "aws ec2 stop-instances --instance-ids ${aws_instance.k3s.id} --region ${var.region}"
}

output "start" {
  value = "aws ec2 start-instances --instance-ids ${aws_instance.k3s.id} --region ${var.region}"
}
