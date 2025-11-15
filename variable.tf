variable "aws_region" {
  description = "AWS region"
  type        = string
  default     = "eu-west-2"
}

variable "instance_type" {
  description = "EC2 instance type for services"
  type        = string
  default     = "t3.small"
}

variable "key_name" {
  description = "Existing EC2 keypair name for SSH access (must exist in region)"
  type        = string
  default     = ""
}


variable "allowed_cidr" {
  description = "IP range allowed to access monitoring UI (e.g., your home IP)"
  type        = string
  default     = "0.0.0.0/0"
}

 