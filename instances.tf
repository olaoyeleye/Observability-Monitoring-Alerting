# exporter instance 
resource "aws_instance" "exporter" {
    ami = data.aws_ami.amazon_linux_2.id
    instance_type = var.instance_type
    subnet_id = aws_subnet.public.id
    associate_public_ip_address = true
    vpc_security_group_ids = [aws_security_group.monitor_sg.id]
    key_name = var.key_name == "" ? null : var.key_name
    iam_instance_profile = aws_iam_instance_profile.ec2_instance_profile.name
    tags = merge(local.tags, { Name = "exporter" })

    user_data = <<-EOF
#!/bin/bash
yum update -y
yum install -y python3 git wget

# Install Python exporter dependencies
pip3 install --no-cache-dir requests==2.28.1 prometheus_client

# Write Python football exporter script
cat > /opt/exporter.py <<'PY'
from prometheus_client import start_http_server, Gauge
import requests
import time
import os

# --- IMPORTANT: Your API Key is inserted here ---
API_TOKEN = '263c62aeac324b998f8e247b8e69efec' 

# Premier League Competition ID (EPL is ID 2021)
COMPETITION_ID = 2021 
URL = f"https://api.football-data.org/v4/competitions/{COMPETITION_ID}/standings"

# --- Prometheus Metrics Definitions ---
team_points = Gauge('premier_league_team_points', 'Points per team', ['team'])
team_position = Gauge('premier_league_team_position', 'League position', ['team'])

def scrape_data():
    headers = {
        'X-Auth-Token': API_TOKEN,
        'User-Agent': 'Prometheus Football Exporter/1.0'
    }

    try:
        # Fetch data from the API
        response = requests.get(URL, headers=headers, timeout=20)
        response.raise_for_status() # Check for 4xx/5xx status codes
        data = response.json()

    except requests.exceptions.RequestException as e:
        print(f"Error fetching data from API ({URL}): {e}")
        return

    except ValueError:
        print("Error: Failed to decode JSON response from API.")
        # Print first 200 chars of response to help debug API errors (e.g., rate limiting)
        print(f"Response text was: {response.text[:200]}...") 
        return
    
    # --- Data Parsing Logic from API response ---
    try:
        # The standing data is usually in the first element of 'standings' list
        # Accessing data['standings'][0]['table'] based on API documentation
        standings = data['standings'][0]['table']
    except (KeyError, IndexError) as e:
        print(f"Error: Could not parse standings structure from API response. Key missing: {e}")
        return

    for entry in standings:
        try:
            # Extracting relevant fields
            team_name = entry['team']['name']
            position = entry['position']
            points = entry['points']

            # Set new metrics
            team_position.labels(team=team_name).set(position)
            team_points.labels(team=team_name).set(points)
            
            print(f"Successfully fetched API data: {team_name} - Pos: {position} / Pts: {points}")
            
        except KeyError as e:
            print(f"Error setting metrics for team data. Missing key: {e}")
            continue

if __name__ == '__main__':
    # Start up the server to expose the metrics.
    start_http_server(8000)
    print("Prometheus Exporter started on port 8000. Scraper running...")
    
    # Run the scraper loop
    while True:
        try:
            scrape_data()
        except Exception as e:
            print(f"Unhandled error in main loop: {e}")
            pass
        # Scrape every 30 seconds
        time.sleep(30)
PY

# Setup systemd service for football exporter
cat > /etc/systemd/system/exporter.service <<'UNIT'
[Unit]
Description=Football Prometheus Exporter
After=network.target

[Service]
ExecStart=/usr/bin/python3 /opt/exporter.py
Restart=always
User=root

[Install]
WantedBy=multi-user.target
UNIT

systemctl daemon-reload
systemctl enable exporter
systemctl start exporter

# Install Node Exporter (rest of your original script)
cd /opt
wget https://github.com/prometheus/node_exporter/releases/download/v1.6.1/node_exporter-1.6.1.linux-amd64.tar.gz
tar xvf node_exporter-1.6.1.linux-amd64.tar.gz
mv node_exporter-1.6.1.linux-amd64 node_exporter

# Setup systemd service for Node Exporter
cat > /etc/systemd/system/node_exporter.service <<'NODEUNIT'
[Unit]
Description=Node Exporter
After=network.target

[Service]
ExecStart=/opt/node_exporter/node_exporter
Restart=always
User=root

[Install]
WantedBy=multi-user.target
NODEUNIT

systemctl daemon-reload
systemctl enable node_exporter
systemctl start node_exporter
EOF
}

# prometheus instance (references exporter private IP)
resource "aws_instance" "prometheus" {
  depends_on = [aws_instance.alertmanager]
  ami                    = data.aws_ami.amazon_linux_2.id
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.public.id
  associate_public_ip_address = true
  vpc_security_group_ids = [aws_security_group.monitor_sg.id]
  key_name               = var.key_name == "" ? null : var.key_name
  tags = merge(local.tags, { Name = "prometheus" })

  user_data = <<-EOF
              #!/bin/bash
              yum update -y
              yum install -y wget unzip
              useradd prometheus || true
              cd /opt
              wget https://github.com/prometheus/prometheus/releases/download/v2.53.1/prometheus-2.53.1.linux-amd64.tar.gz
              tar xvf prometheus-2.53.1.linux-amd64.tar.gz
              mv prometheus-2.53.1.linux-amd64 prometheus
              chown -R prometheus:prometheus /opt/prometheus
       
cat > /opt/prometheus/prometheus.yml <<YAML
global:
  scrape_interval: 30s
  evaluation_interval: 30s

alerting:
  alertmanagers:
    - static_configs:
        - targets: ['${aws_instance.alertmanager.private_ip}:9093']

rule_files:
  - "alert_rules.yml"

scrape_configs:
  - job_name: 'premier_league_exporter'
    static_configs:
      - targets: ['${aws_instance.exporter.private_ip}:8000']
      
  - job_name: 'PL_exporter_2'
    static_configs:
      - targets: ['${aws_instance.exporter.private_ip}:9100']
YAML

cat > /opt/prometheus/alert_rules.yml <<RULES
groups:
  - name: sample_rules
    rules:
      - alert: ExporterDown
        expr: up{job="premier_league_exporter"} == 0
        for: 1m
        labels:
          severity: critical
        annotations:
          summary: "Exporter Down"
          description: "The Premier League exporter is unreachable."
      - alert: LowTeamPoints
        expr: premier_league_team_points < 10
        for: 5m
        labels:
          severity: warning
        annotations:
          summary: "Low points detected"
          description: "A team has fewer than 10 points."
RULES

cat > /etc/systemd/system/prometheus.service <<'UNIT'
[Unit]
Description=Prometheus
After=network.target

[Service]
User=prometheus
ExecStart=/opt/prometheus/prometheus --config.file=/opt/prometheus/prometheus.yml --storage.tsdb.path=/opt/prometheus/data
Restart=always

[Install]
WantedBy=multi-user.target
UNIT

mkdir -p /opt/prometheus/data
chown -R prometheus:prometheus /opt/prometheus

systemctl daemon-reload
systemctl enable prometheus
systemctl start prometheus
EOF
}



resource "aws_instance" "grafana" {
  ami                         = data.aws_ami.amazon_linux_2.id
  instance_type               = var.instance_type
  subnet_id                  = aws_subnet.public.id
  associate_public_ip_address = true
  vpc_security_group_ids      = [aws_security_group.monitor_sg.id]
  key_name                   = var.key_name == "" ? null : var.key_name
  tags = merge(local.tags, { Name = "grafana" })

  user_data = <<-EOF
    #!/bin/bash
    yum update -y
    yum install -y wget
    wget https://dl.grafana.com/oss/release/grafana-11.2.0-1.x86_64.rpm
    yum install -y ./grafana-11.2.0-1.x86_64.rpm
    systemctl enable grafana-server
    systemctl start grafana-server
  EOF
}


resource "aws_instance" "alertmanager" {
  ami                         = data.aws_ami.amazon_linux_2.id
  instance_type               = var.instance_type
  subnet_id                   = aws_subnet.public.id
  associate_public_ip_address = true
  vpc_security_group_ids      = [aws_security_group.monitor_sg.id]
  key_name                    = var.key_name == "" ? null : var.key_name

  tags = merge(local.tags, { Name = "alertmanager" })

  user_data = <<-EOF
              #!/bin/bash
              set -eux

              # Install dependencies
              yum update -y
              yum install -y wget tar

              # Create directory and download Alertmanager
              cd /opt
              wget https://github.com/prometheus/alertmanager/releases/download/v0.27.0/alertmanager-0.27.0.linux-amd64.tar.gz
              tar xvf alertmanager-0.27.0.linux-amd64.tar.gz
              mv alertmanager-0.27.0.linux-amd64 alertmanager

              # Create Alertmanager configuration
              cat > /opt/alertmanager/alertmanager.yml <<'YAML'
              global:
                smtp_smarthost: "smtp.gmail.com:587"
                smtp_from: "yourgmail@gmail.com"
                smtp_auth_username: "yourgmail@gmail.com"
                smtp_auth_password: "your-app-password"
                smtp_require_tls: true
                resolve_timeout: 5m

              route:
                receiver: "email-alert"
                group_wait: 10s
                group_interval: 5m
                repeat_interval: 1h

              receivers:
                - name: "email-alert"
                  email_configs:
                    - to: "youremail@example.com"
                      send_resolved: true
              YAML

              # Create systemd service
              cat > /etc/systemd/system/alertmanager.service <<'UNIT'
              [Unit]
              Description=Prometheus Alertmanager
              After=network.target

              [Service]
              ExecStart=/opt/alertmanager/alertmanager --config.file=/opt/alertmanager/alertmanager.yml --storage.path=/opt/alertmanager/data
              WorkingDirectory=/opt/alertmanager
              Restart=always
              User=root

              [Install]
              WantedBy=multi-user.target
              UNIT

              mkdir -p /opt/alertmanager/data
              chown -R root:root /opt/alertmanager

              systemctl daemon-reload
              systemctl enable alertmanager
              systemctl start alertmanager
         EOF
}
