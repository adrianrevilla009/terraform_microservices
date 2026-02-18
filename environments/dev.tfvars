/**
 * CONFIGURACIÓN PARA ENTORNO DE DESARROLLO
 * 
 * Este archivo contiene valores específicos para el entorno de desarrollo.
 * En desarrollo priorizamos: costos bajos, iteración rápida, y facilidad de debugging.
 */

# Configuración general
project_name = "microservices"
environment  = "dev"
aws_region   = "eu-west-1"
owner        = "development-team"

# Networking - Usamos menos AZs en dev para ahorrar costos
availability_zones = ["eu-west-1a", "eu-west-1b"]

# Seguridad - Más permisivo en dev (pero nunca en producción)
allowed_admin_ips = [
  "0.0.0.0/0" # ⚠️ Solo para dev - permitir acceso desde cualquier IP
]

# EKS - Configuración mínima para desarrollo
eks_node_groups = {
  general = {
    desired_size   = 2  # Menos nodos que en producción
    min_size       = 1
    max_size       = 4
    instance_types = ["t3.medium"] # Instancias más pequeñas
    capacity_type  = "ON_DEMAND"
    disk_size      = 30
    
    labels = {
      role        = "general"
      environment = "dev"
    }
    taints = []
  }
}

# RDS - Instancias pequeñas sin multi-AZ
rds_backup_retention_days        = 1 # Backups mínimos en dev
rds_preferred_backup_window      = "03:00-04:00"
rds_preferred_maintenance_window = "mon:04:00-mon:05:00"

# Kafka - Configuración mínima
kafka_number_of_brokers     = 1 # Solo 1 broker en dev
kafka_broker_instance_type  = "kafka.t3.small"
kafka_ebs_volume_size       = 50

# Redis - Nodo único
redis_node_type       = "cache.t4g.micro"
redis_num_cache_nodes = 1

# Logs - Retención corta para ahorrar costos
log_retention_days = {
  application = 7
  eks_cluster = 14
  lambda      = 3
}

# Container Insights - Deshabilitado en dev para ahorrar
enable_container_insights = false

# CI/CD - Sin aprobación manual en dev
enable_approval_stage = false

github_org = "mi-organizacion"

github_repositories = {
  users_service = {
    name   = "users-service"
    branch = "develop" # Branch de desarrollo
  }
  orders_service = {
    name   = "orders-service"
    branch = "develop"
  }
}

# Presupuesto mensual para dev
budget_amount = 300
budget_notification_emails = [
  "devops@miempresa.com"
]

# Disaster Recovery - Deshabilitado en dev
enable_cross_region_backup = false

# Features de seguridad - Básicas en dev
enable_waf       = false # WAF puede ser costoso
enable_shield    = false
enable_guardduty = false
enable_config    = false

# Autoscaling conservador
autoscaling_target_cpu    = 80
autoscaling_target_memory = 85
