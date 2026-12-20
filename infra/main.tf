# One small EC2 VM running k3s + a GitHub self-hosted runner.
# The pipeline's deploy job runs on that runner, so the Kubernetes API is never
# exposed to the internet. No SSH: connect with AWS Systems Manager (SSM).

terraform {
  required_version = ">= 1.6"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 5.0" }
  }
}

provider "aws" {
  region = var.region
  default_tags {
    tags = { Project = "secure-cicd-pipeline", ManagedBy = "terraform" }
  }
}

# Latest Ubuntu 24.04 LTS image, published by Canonical in SSM Parameter Store.
data "aws_ssm_parameter" "ubuntu" {
  name = "/aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id"
}

data "aws_vpc" "default" {
  default = true
}

# ---------------------------------------------------------------- network
resource "aws_security_group" "k3s" {
  name        = "secure-cicd-k3s"
  description = "k3s node: app NodePort in, nothing else; no SSH"
  vpc_id      = data.aws_vpc.default.id
}

resource "aws_vpc_security_group_ingress_rule" "app" {
  for_each          = toset(var.app_allowed_cidrs)
  security_group_id = aws_security_group.k3s.id
  description       = "secure-tasks-api NodePort"
  ip_protocol       = "tcp"
  from_port         = 30080
  to_port           = 30080
  cidr_ipv4         = each.value
}

# Outbound HTTPS/HTTP only: GitHub (runner, image pulls from ghcr.io),
# Ubuntu and k3s package downloads, and AWS SSM.
resource "aws_vpc_security_group_egress_rule" "https" {
  security_group_id = aws_security_group.k3s.id
  description       = "HTTPS out"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = "0.0.0.0/0" #trivy:ignore:AVD-AWS-0104
}

resource "aws_vpc_security_group_egress_rule" "http" {
  security_group_id = aws_security_group.k3s.id
  description       = "HTTP out (Ubuntu apt mirrors)"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0" #trivy:ignore:AVD-AWS-0104
}

resource "aws_vpc_security_group_egress_rule" "dns" {
  security_group_id = aws_security_group.k3s.id
  description       = "DNS to the VPC resolver"
  ip_protocol       = "udp"
  from_port         = 53
  to_port           = 53
  cidr_ipv4         = data.aws_vpc.default.cidr_block
}

# ---------------------------------------------------------- IAM (SSM only)
data "aws_iam_policy_document" "assume_ec2" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "node" {
  name               = "secure-cicd-k3s-node"
  assume_role_policy = data.aws_iam_policy_document.assume_ec2.json
}

# Lets you open a shell with "aws ssm start-session" instead of SSH.
resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.node.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "node" {
  name = "secure-cicd-k3s-node"
  role = aws_iam_role.node.name
}

# ------------------------------------------------------------------- VM
# Accepted risk: the VM has a public IP so the app is reachable and the runner
# can reach GitHub without a NAT gateway + load balancer (~USD 50/month).
# Mitigated by the security group: only :30080 in, no SSH.
# nosemgrep: aws-ec2-has-public-ip
resource "aws_instance" "k3s" {
  ami                    = data.aws_ssm_parameter.ubuntu.value
  instance_type          = var.instance_type
  vpc_security_group_ids = [aws_security_group.k3s.id]
  iam_instance_profile   = aws_iam_instance_profile.node.name

  # The VM needs a public IP to be reachable on :30080 and to reach GitHub.
  associate_public_ip_address = true #trivy:ignore:AVD-AWS-0164

  metadata_options {
    http_tokens                 = "required" # IMDSv2 only
    http_put_response_hop_limit = 1          # pods can't reach the node's credentials
  }

  root_block_device {
    volume_size = 20
    volume_type = "gp3"
    encrypted   = true
  }

  user_data = templatefile("${path.module}/cloud-init.sh.tftpl", {
    github_repo    = var.github_repo
    runner_token   = var.runner_token
    runner_version = var.runner_version
    runner_sha256  = var.runner_sha256
    k3s_version    = var.k3s_version
  })

  # The registration token is single-use and expires in an hour: changing it
  # (or a newer Ubuntu image) later must not rebuild the running VM.
  lifecycle {
    ignore_changes = [user_data, ami]
  }

  tags = { Name = "secure-cicd-k3s" }
}
