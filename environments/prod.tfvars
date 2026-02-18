/**
 * CONFIGURACIÓN PARA ENTORNO DE PRODUCCIÓN
 * 
 * Este archivo contiene valores específicos para producción.
 * En producción priorizamos: alta disponibilidad, seguridad, y escalabilidad.
 */

# Configuración general
project_name = "microservices"
environment  = "prod"
aws_region   = "eu-west-1"
owner        = "platform-team"

# Networking - Multi-AZ para alta disponibilidad
availability_zones = ["eu-west-1a", "eu-west-1b", "eu-west-1c"]

# Seguridad - MUY RESTRICTIVO
allowed_admin_ips = [
  "203.0.113.0/24", # IP de la oficina (ejemplo)
  "198.51.100.0/24" # IP de VPN corporativa (ejemplo)
]

# Bloquear países con alto riesgo de ataques (opcional)
blocked_countries = [] # Ejemplo: ["CN", "RU", "KP"]

# Dominio de producción
domain_name = "api.miempresa.com"

# EKS - Configuración robusta con múltiples node groups
eks_node_groups = {
  # Node group para aplicaciones críticas
  general = {
    desired_size   = 6  # Más nodos para manejar carga
    min_size       = 3  # Mínimo 3 para alta disponibilidad
    max_size       = 20 # Permite escalar significativamente
    instance_types = ["t3.xlarge", "t3.2xlarge"]
    capacity_type  = "ON_DEMAND" # ON_DEMAND para producción crítica
    disk_size      = 100
    
    labels = {
      role        = "general"
      environment = "prod"
      critical    = "true"
    }
    taints = []
  }
  
  # Node group spot para cargas no críticas (ahorro de costos)
  compute = {
    desired_size   = 2
    min_size       = 0
    max_size       = 10
    instance_types = ["c5.2xlarge", "c5.4xlarge"]
    capacity_type  = "SPOT" # SPOT para procesamiento batch
    disk_size      = 100
    
    labels = {
      role        = "compute"
      environment = "prod"
      workload    = "batch"
    }
    
    taints = [{
      key    = "compute"
      value  = "true"
      effect = "NoSchedule"
    }]
  }
  
  # Node group para bases de datos stateful
  stateful = {
    desired_size   = 3
    min_size       = 2
    max_size       = 6
    instance_types = ["r5.xlarge"] # Optimizado para memoria
    capacity_type  = "ON_DEMAND"
    disk_size      = 200
    
    labels = {
      role        = "stateful"
      environment = "prod"
      storage     = "local"
    }
    
    taints = [{
      key    = "stateful"
      value  = "true"
      effect = "NoSchedule"
    }]
  }
}

# RDS - Alta disponibilidad y backups extensos
rds_backup_retention_days        = 30 # 30 días de backups
rds_preferred_backup_window      = "03:00-04:00"
rds_preferred_maintenance_window = "sun:04:00-sun:05:00" # Domingo para menos tráfico

# Kafka - Cluster completo con 3 brokers mínimo
kafka_number_of_brokers    = 3 # Replicación y alta disponibilidad
kafka_broker_instance_type = "kafka.m5.large"
kafka_ebs_volume_size      = 500

# Redis - Cluster con failover automático
redis_node_type       = "cache.r6g.large"
redis_num_cache_nodes = 3 # Cluster mode con réplicas

# Logs - Retención larga para auditoría
log_retention_days = {
  application = 90  # 3 meses
  eks_cluster = 180 # 6 meses
  lambda      = 30  # 1 mes
}

# Container Insights - Habilitado para métricas detalladas
enable_container_insights = true

# CI/CD - Con aprobación manual obligatoria
enable_approval_stage = true

github_org = "mi-organizacion"

github_repositories = {
  users_service = {
    name   = "users-service"
    branch = "main" # Solo main en producción
  }
  orders_service = {
    name   = "orders-service"
    branch = "main"
  }
  products_service = {
    name   = "products-service"
    branch = "main"
  }
  payments_service = {
    name   = "payments-service"
    branch = "main"
  }
  notifications_service = {
    name   = "notifications-service"
    branch = "main"
  }
}

# Presupuesto mensual para producción
budget_amount = 5000
budget_notification_emails = [
  "devops@miempresa.com",
  "cto@miempresa.com",
  "finanzas@miempresa.com"
]

# Disaster Recovery - Habilitado
enable_cross_region_backup = true
backup_region              = "us-east-1"

# Features de seguridad - TODAS habilitadas
enable_waf       = true
enable_shield    = false # Shield Advanced cuesta $3000/mes - evaluar necesidad
enable_guardduty = true
enable_config    = true

# Autoscaling agresivo para manejar picos de tráfico
autoscaling_target_cpu    = 60 # Escalar antes de saturar
autoscaling_target_memory = 70
