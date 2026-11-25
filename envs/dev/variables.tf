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
  description = "Lab 2: load balancer and ECS service."
  type        = bool
  default     = false
}

variable "deploy_database" {
  description = "Lab 3: RDS PostgreSQL."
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
