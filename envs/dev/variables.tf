variable "region" {
  type    = string
  default = "us-east-2"
}

variable "environment" {
  type    = string
  default = "dev"
}

variable "name" {
  type    = string
  default = "lakeview-dev"
}

variable "deploy_app" {
  description = "Part 2: load balancer and ECS service."
  type        = bool
  default     = false
}

variable "deploy_database" {
  description = "Part 3: RDS PostgreSQL."
  type        = bool
  default     = false
}

variable "app_image" {
  description = "Container image. A placeholder (nginx running as a non root user on 8080) until the CI/CD project ships the real app."
  type        = string
  default     = "docker.io/nginxinc/nginx-unprivileged:stable-alpine"
}

variable "app_port" {
  description = "Port the container listens on. 8080 so the app never needs to run as root."
  type        = number
  default     = 8080
}

variable "desired_count" {
  type    = number
  default = 2
}

variable "domain_name" {
  description = "Route 53 hosted zone you own (registered in the Kubernetes lab, e.g. lakeview-lab.com). Empty = HTTP only."
  type        = string
  default     = ""
}

variable "app_subdomain" {
  type    = string
  default = "portal"
}

variable "production_like" {
  description = "Multi AZ database, a NAT gateway per AZ, deletion protection off (lab). Set false to save money."
  type        = bool
  default     = true
}
