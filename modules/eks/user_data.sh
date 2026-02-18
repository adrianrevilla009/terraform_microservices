#!/bin/bash
# User Data Script para nodos EKS
# Este script se ejecuta cuando se lanza una nueva instancia EC2

set -ex

# Configurar nombre del cluster
CLUSTER_NAME="${cluster_name}"

# Bootstrapping del nodo - lo une al cluster EKS
/etc/eks/bootstrap.sh $CLUSTER_NAME \
  --b64-cluster-ca '${cluster_ca}' \
  --apiserver-endpoint '${cluster_endpoint}' \
  --kubelet-extra-args '--node-labels=nodegroup-type=custom'

# Instalar herramientas adicionales útiles
yum install -y amazon-ssm-agent
systemctl enable amazon-ssm-agent
systemctl start amazon-ssm-agent

# Configurar CloudWatch para logs del sistema
%{ if enable_monitoring }
yum install -y amazon-cloudwatch-agent
cat > /opt/aws/amazon-cloudwatch-agent/etc/cloudwatch-config.json <<'EOF'
{
  "logs": {
    "logs_collected": {
      "files": {
        "collect_list": [
          {
            "file_path": "/var/log/messages",
            "log_group_name": "/aws/eks/${cluster_name}/system",
            "log_stream_name": "{instance_id}/messages"
          }
        ]
      }
    }
  }
}
EOF
/opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl \
  -a fetch-config \
  -m ec2 \
  -s \
  -c file:/opt/aws/amazon-cloudwatch-agent/etc/cloudwatch-config.json
%{ endif }

# Limpiar paquetes innecesarios
yum clean all
