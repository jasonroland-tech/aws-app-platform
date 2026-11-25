variable "name" {
  type = string
}

variable "cidr_block" {
  type    = string
  default = "10.20.0.0/16"
}

variable "single_nat_gateway" {
  description = "true for dev (cheaper), false for production (one NAT per AZ)."
  type        = bool
  default     = true
}
