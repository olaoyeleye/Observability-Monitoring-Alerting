# AWS region to deploy resources in
aws_region    = "eu-west-1"

# EC2 instance type for all instances (exporter, prometheus, grafana, alertmanager)
instance_type = "t3.micro"

# SSH key pair name to associate with EC2 instances (leave empty if none)
key_name     = "Ore_infra-key"

# Allowed CIDR block for accessing monitoring UIs (SSH, Prometheus, Grafana, Alertmanager)
allowed_cidr = "200.0.0.5/32"

 