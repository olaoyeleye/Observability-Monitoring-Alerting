output "exporter_public_ip_8000" {
  value = aws_instance.exporter.public_ip
}

output "exporter_private_ip" {
  value = aws_instance.exporter.private_ip
}

output "prometheus_public_ip_9090" {
  value = aws_instance.prometheus.public_ip
}


output "grafana_public_ip_3000" {
  value = aws_instance.grafana.public_ip
}

output "alertmanager_public_ip_9093" {
  value = aws_instance.alertmanager.public_ip
}
