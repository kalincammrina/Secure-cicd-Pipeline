variable "region" {
  description = "AWS region (Mumbai)."
  type        = string
  default     = "ap-south-1"
}

variable "instance_type" {
  description = "t3.small (2 GB RAM) fits k3s + the runner. ~USD 0.02/hour."
  type        = string
  default     = "t3.small"
}

variable "github_repo" {
  description = "owner/name of the repository the runner serves."
  type        = string
  default     = "kalincammrina/Secure-cicd-Pipeline"
}

variable "runner_token" {
  description = "Registration token from GitHub: Settings -> Actions -> Runners -> New self-hosted runner. Single use, expires after 1 hour."
  type        = string
  sensitive   = true

  validation {
    condition     = length(var.runner_token) > 20
    error_message = "Paste the token from the --token part of GitHub's config.sh command."
  }
}

variable "app_allowed_cidrs" {
  description = "Who may open the app on port 30080. 0.0.0.0/0 = anyone (for showing it to recruiters); use [\"<your-ip>/32\"] to keep it private."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "runner_version" {
  description = "GitHub Actions runner version."
  type        = string
  default     = "2.339.1"
}

variable "runner_sha256" {
  description = "SHA-256 of actions-runner-linux-x64-<version>.tar.gz; the download is rejected if it doesn't match."
  type        = string
  default     = "54f810059f43463d2caf9d57fec2fc04fab8f57fd207c6d77be57ff7f07ba11f"
}

variable "k3s_version" {
  description = "k3s release to install (pinned so rebuilds are repeatable)."
  type        = string
  default     = "v1.37.4+k3s1"
}
