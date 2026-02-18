/**
 * VARIABLES - Definición de todas las variables de entrada
 * 
 * Este archivo define todas las variables que se pueden personalizar
 * para adaptar la infraestructura a diferentes entornos (dev, staging, prod)
 */

# =============================================================================
# VARIABLES GENERALES
# =============================================================================

variable "project_name" {
  description = "Nombre del proyecto - se usa como prefijo en todos los recursos"
  type        = string
  default     = "microservices"
  
  validation {
    condition     = length(var.project_name) <= 20
    error_message = "El nombre del proyecto debe tener máximo 20 caracteres."
  }
}

variable "environment" {
  description = "Entorno de despliegue (dev, staging, prod)"
  type        = string
  
  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "El entorno debe ser dev, staging o prod."
  }
}

variable "aws_region" {
  description = "Región de AWS donde se desplegará la infraestructura"
  type        = string
  default     = "eu-west-1"
}

variable "owner" {
  description = "Propietario o equipo responsable de la infraestructura"
  type        = string
  default     = "platform-team"
}

# =============================================================================
# VARIABLES DE NETWORKING
# =============================================================================

variable "vpc_cidr" {
  description = "CIDR block para la VPC - define el rango de IPs disponibles"
  type        = string
  default     = "10.0.0.0/16" # Permite 65,536 IPs
  
  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "Debe ser un CIDR válido."
  }
}

variable "availability_zones" {
  description = "Lista de zonas de disponibilidad a usar - importante para alta disponibilidad"
  type        = list(string)
  default     = ["eu-west-1a", "eu-west-1b", "eu-west-1c"]
}

variable "public_subnet_cidrs" {
  description = <<-EOT
    CIDRs para subnets públicas - aquí van load balancers y NAT gateways.
    Tienen acceso directo a internet vía Internet Gateway.
  EOT
  type        = list(string)
  default     = ["10.0.1.0/24", "10.0.2.0/24", "10.0.3.0/24"]
}

variable "private_subnet_cidrs" {
  description = <<-EOT
    CIDRs para subnets privadas - aquí van los microservicios en EKS.
    Tienen acceso a internet solo a través de NAT Gateway (para descargas, updates, etc).
  EOT
  type        = list(string)
  default     = ["10.0.11.0/24", "10.0.12.0/24", "10.0.13.0/24"]
}

variable "database_subnet_cidrs" {
  description = <<-EOT
    CIDRs para subnets de base de datos - completamente aisladas.
    NO tienen acceso a internet, solo accesibles desde subnets privadas.
  EOT
  type        = list(string)
  default     = ["10.0.21.0/24", "10.0.22.0/24", "10.0.23.0/24"]
}

# =============================================================================
# VARIABLES DE SEGURIDAD
# =============================================================================

variable "allowed_admin_ips" {
  description = <<-EOT
    Lista de IPs o rangos CIDR permitidos para acceso administrativo.
    IMPORTANTE: Restringe esto a las IPs de tu oficina o VPN.
  EOT
  type        = list(string)
  default     = ["0.0.0.0/0"] # ⚠️ CAMBIAR en producción
}

variable "blocked_countries" {
  description = "Códigos de países a bloquear en WAF (ISO 3166-1 alpha-2)"
  type        = list(string)
  default     = [] # Ejemplo: ["CN", "RU"] para bloquear China y Rusia
}

# =============================================================================
# VARIABLES DE DOMINIO
# =============================================================================

variable "domain_name" {
  description = <<-EOT
    Nombre de dominio para la aplicación (ej: miapp.com).
    Si se proporciona, se creará una zona DNS pública en Route53.
  EOT
  type        = string
  default     = ""
}

# =============================================================================
# VARIABLES DE KUBERNETES/EKS
# =============================================================================

variable "eks_cluster_version" {
  description = "Versión de Kubernetes para el cluster EKS"
  type        = string
  default     = "1.28"
}

variable "eks_node_groups" {
  description = "Configuración de los node groups de EKS"
  type = map(object({
    desired_size   = number
    min_size       = number
    max_size       = number
    instance_types = list(string)
    capacity_type  = string # ON_DEMAND o SPOT
    disk_size      = number
    
    labels = map(string)
    taints = list(object({
      key    = string
      value  = string
      effect = string # NoSchedule, PreferNoSchedule, NoExecute
    }))
  }))
  
  default = {
    general = {
      desired_size   = 3
      min_size       = 2
      max_size       = 10
      instance_types = ["t3.large"]
      capacity_type  = "ON_DEMAND"
      disk_size      = 50
      
      labels = {
        role = "general"
      }
      taints = []
    }
  }
}

# =============================================================================
# VARIABLES DE BASE DE DATOS
# =============================================================================

variable "rds_backup_retention_days" {
  description = "Días de retención de backups de RDS"
  type        = number
  default     = 7
  
  validation {
    condition     = var.rds_backup_retention_days >= 1 && var.rds_backup_retention_days <= 35
    error_message = "El periodo de retención debe estar entre 1 y 35 días."
  }
}

variable "rds_preferred_backup_window" {
  description = "Ventana de tiempo para backups automáticos (UTC)"
  type        = string
  default     = "03:00-04:00" # 3-4 AM UTC
}

variable "rds_preferred_maintenance_window" {
  description = "Ventana de tiempo para mantenimiento (UTC)"
  type        = string
  default     = "mon:04:00-mon:05:00" # Lunes 4-5 AM UTC
}

# =============================================================================
# VARIABLES DE KAFKA/MSK
# =============================================================================

variable "kafka_version" {
  description = "Versión de Apache Kafka"
  type        = string
  default     = "3.5.1"
}

variable "kafka_number_of_brokers" {
  description = "Número de brokers de Kafka - mínimo 3 recomendado para producción"
  type        = number
  default     = 3
  
  validation {
    condition     = var.kafka_number_of_brokers >= 1
    error_message = "Debe haber al menos 1 broker."
  }
}

variable "kafka_broker_instance_type" {
  description = "Tipo de instancia para brokers de Kafka"
  type        = string
  default     = "kafka.t3.small"
}

variable "kafka_ebs_volume_size" {
  description = "Tamaño del volumen EBS por broker (GB)"
  type        = number
  default     = 100
}

# =============================================================================
# VARIABLES DE CACHE (REDIS)
# =============================================================================

variable "redis_node_type" {
  description = "Tipo de nodo para Redis"
  type        = string
  default     = "cache.t4g.micro"
}

variable "redis_num_cache_nodes" {
  description = "Número de nodos de caché"
  type        = number
  default     = 2
}

variable "redis_engine_version" {
  description = "Versión de Redis"
  type        = string
  default     = "7.0"
}

# =============================================================================
# VARIABLES DE MONITOREO Y LOGS
# =============================================================================

variable "log_retention_days" {
  description = "Días de retención de logs en CloudWatch"
  type = object({
    application = number
    eks_cluster = number
    lambda      = number
  })
  
  default = {
    application = 14
    eks_cluster = 30
    lambda      = 7
  }
}

variable "enable_container_insights" {
  description = "Habilitar Container Insights para métricas detalladas de EKS"
  type        = bool
  default     = true
}

# =============================================================================
# VARIABLES DE CI/CD
# =============================================================================

variable "github_org" {
  description = "Organización o usuario de GitHub"
  type        = string
  default     = "mi-organizacion"
}

variable "github_repositories" {
  description = "Repositorios de GitHub para cada microservicio"
  type = map(object({
    name   = string
    branch = string
  }))
  
  default = {
    users_service = {
      name   = "users-service"
      branch = "main"
    }
    orders_service = {
      name   = "orders-service"
      branch = "main"
    }
    products_service = {
      name   = "products-service"
      branch = "main"
    }
  }
}

variable "enable_approval_stage" {
  description = "Requerir aprobación manual antes de desplegar a producción"
  type        = bool
  default     = true
}

# =============================================================================
# VARIABLES DE COSTOS
# =============================================================================

variable "enable_cost_allocation_tags" {
  description = "Habilitar tags para seguimiento de costos"
  type        = bool
  default     = true
}

variable "budget_amount" {
  description = "Presupuesto mensual en USD - crea una alarma si se supera"
  type        = number
  default     = 1000
}

variable "budget_notification_emails" {
  description = "Emails para notificaciones de presupuesto"
  type        = list(string)
  default     = []
}

# =============================================================================
# VARIABLES DE DISASTER RECOVERY
# =============================================================================

variable "enable_cross_region_backup" {
  description = "Habilitar backups en otra región para disaster recovery"
  type        = bool
  default     = false
}

variable "backup_region" {
  description = "Región secundaria para backups"
  type        = string
  default     = "us-east-1"
}

# =============================================================================
# VARIABLES DE FEATURE FLAGS
# =============================================================================

variable "enable_waf" {
  description = "Habilitar Web Application Firewall"
  type        = bool
  default     = true
}

variable "enable_shield" {
  description = "Habilitar AWS Shield para protección DDoS"
  type        = bool
  default     = false # Shield Advanced tiene costo adicional
}

variable "enable_guardduty" {
  description = "Habilitar GuardDuty para detección de amenazas"
  type        = bool
  default     = true
}

variable "enable_config" {
  description = "Habilitar AWS Config para auditoría de configuración"
  type        = bool
  default     = true
}

# =============================================================================
# VARIABLES DE ESCALADO
# =============================================================================

variable "autoscaling_target_cpu" {
  description = "Porcentaje de CPU objetivo para autoscaling de pods"
  type        = number
  default     = 70
  
  validation {
    condition     = var.autoscaling_target_cpu > 0 && var.autoscaling_target_cpu <= 100
    error_message = "El CPU target debe estar entre 1 y 100."
  }
}

variable "autoscaling_target_memory" {
  description = "Porcentaje de memoria objetivo para autoscaling de pods"
  type        = number
  default     = 80
  
  validation {
    condition     = var.autoscaling_target_memory > 0 && var.autoscaling_target_memory <= 100
    error_message = "El memory target debe estar entre 1 y 100."
  }
}

# =============================================================================
# OUTPUTS DE INFORMACIÓN
# =============================================================================

output "configuration_summary" {
  description = "Resumen de la configuración"
  value = {
    project     = var.project_name
    environment = var.environment
    region      = var.aws_region
    vpc_cidr    = var.vpc_cidr
    azs         = var.availability_zones
  }
}
