/**
 * ARQUITECTURA DE MICROSERVICIOS EN AWS - MAIN CONFIGURATION
 * 
 * Este es el archivo principal que orquesta todos los módulos de la infraestructura.
 * Aquí definimos el proveedor de AWS y llamamos a todos los módulos necesarios.
 */

terraform {
  required_version = ">= 1.0"
  
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.23"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 2.11"
    }
  }

  # Backend para almacenar el estado de Terraform de forma segura y compartida
  # En producción, esto debe estar en S3 con DynamoDB para lock
  backend "s3" {
    bucket         = "mi-empresa-terraform-state"
    key            = "microservices/terraform.tfstate"
    region         = "eu-west-1"
    encrypt        = true
    dynamodb_table = "terraform-state-lock"
  }
}

# Provider principal de AWS
provider "aws" {
  region = var.aws_region
  
  default_tags {
    tags = {
      Project     = var.project_name
      Environment = var.environment
      ManagedBy   = "Terraform"
      Owner       = var.owner
    }
  }
}

# Provider de Kubernetes - se configura después de crear el cluster EKS
provider "kubernetes" {
  host                   = module.eks.cluster_endpoint
  cluster_ca_certificate = base64decode(module.eks.cluster_certificate_authority_data)
  
  exec {
    api_version = "client.authentication.k8s.io/v1beta1"
    command     = "aws"
    args = [
      "eks",
      "get-token",
      "--cluster-name",
      module.eks.cluster_name
    ]
  }
}

# Provider de Helm para instalar aplicaciones en Kubernetes
provider "helm" {
  kubernetes {
    host                   = module.eks.cluster_endpoint
    cluster_ca_certificate = base64decode(module.eks.cluster_certificate_authority_data)
    
    exec {
      api_version = "client.authentication.k8s.io/v1beta1"
      command     = "aws"
      args = [
        "eks",
        "get-token",
        "--cluster-name",
        module.eks.cluster_name
      ]
    }
  }
}

# =============================================================================
# NETWORKING - VPC y componentes de red
# =============================================================================
module "vpc" {
  source = "./modules/vpc"
  
  project_name = var.project_name
  environment  = var.environment
  vpc_cidr     = var.vpc_cidr
  
  # Configuración de availability zones y subnets
  availability_zones = var.availability_zones
  
  # Subnets públicas para Load Balancers y NAT Gateways
  public_subnet_cidrs = var.public_subnet_cidrs
  
  # Subnets privadas para microservicios (aplicaciones)
  private_subnet_cidrs = var.private_subnet_cidrs
  
  # Subnets de base de datos (aisladas, sin acceso directo a internet)
  database_subnet_cidrs = var.database_subnet_cidrs
  
  # Habilitar DNS para resolución de nombres internos
  enable_dns_hostnames = true
  enable_dns_support   = true
  
  # Habilitar NAT Gateway para que las subnets privadas tengan salida a internet
  enable_nat_gateway = true
  single_nat_gateway = var.environment == "dev" ? true : false # Prod usa multi-AZ
}

# =============================================================================
# SECURITY - Security Groups y Network ACLs
# =============================================================================
module "security" {
  source = "./modules/security"
  
  project_name = var.project_name
  environment  = var.environment
  vpc_id       = module.vpc.vpc_id
  vpc_cidr     = var.vpc_cidr
  
  # IPs permitidas para acceso administrativo (ejemplo)
  allowed_admin_ips = var.allowed_admin_ips
}

# =============================================================================
# EKS - Kubernetes Cluster
# =============================================================================
module "eks" {
  source = "./modules/eks"
  
  project_name = var.project_name
  environment  = var.environment
  
  # Configuración de red
  vpc_id             = module.vpc.vpc_id
  private_subnet_ids = module.vpc.private_subnet_ids
  
  # Versión de Kubernetes
  cluster_version = "1.28"
  
  # Node groups para diferentes tipos de cargas de trabajo
  node_groups = {
    # Node group para aplicaciones generales
    general = {
      desired_size = 3
      min_size     = 2
      max_size     = 10
      
      instance_types = ["t3.large"]
      capacity_type  = "ON_DEMAND"
      
      labels = {
        role = "general"
      }
      
      taints = []
    }
    
    # Node group para cargas intensivas (procesamiento, ML, etc)
    compute_intensive = {
      desired_size = 1
      min_size     = 0
      max_size     = 5
      
      instance_types = ["c5.2xlarge"]
      capacity_type  = "SPOT" # Más económico para cargas no críticas
      
      labels = {
        role = "compute"
      }
      
      taints = [{
        key    = "compute"
        value  = "true"
        effect = "NoSchedule"
      }]
    }
  }
  
  # Add-ons de EKS
  enable_cluster_autoscaler     = true
  enable_aws_load_balancer_controller = true
  enable_metrics_server         = true
  enable_ebs_csi_driver        = true
}

# =============================================================================
# RDS - Bases de datos relacionales
# =============================================================================
module "rds" {
  source = "./modules/rds"
  
  project_name = var.project_name
  environment  = var.environment
  
  vpc_id              = module.vpc.vpc_id
  database_subnet_ids = module.vpc.database_subnet_ids
  
  # Security group que permite acceso desde EKS
  allowed_security_group_ids = [module.security.eks_node_security_group_id]
  
  # Configuración de PostgreSQL para microservicios
  databases = {
    users_db = {
      engine         = "postgres"
      engine_version = "15.4"
      instance_class = var.environment == "prod" ? "db.r6g.large" : "db.t4g.medium"
      
      allocated_storage     = 100
      max_allocated_storage = 1000
      
      database_name = "usersdb"
      
      # Multi-AZ para alta disponibilidad en producción
      multi_az = var.environment == "prod" ? true : false
      
      backup_retention_period = 7
      backup_window          = "03:00-04:00"
      maintenance_window     = "mon:04:00-mon:05:00"
    }
    
    orders_db = {
      engine         = "postgres"
      engine_version = "15.4"
      instance_class = var.environment == "prod" ? "db.r6g.xlarge" : "db.t4g.medium"
      
      allocated_storage     = 200
      max_allocated_storage = 2000
      
      database_name = "ordersdb"
      multi_az      = var.environment == "prod" ? true : false
      
      backup_retention_period = 7
      backup_window          = "03:00-04:00"
      maintenance_window     = "mon:04:00-mon:05:00"
    }
  }
}

# =============================================================================
# ELASTICACHE - Redis para caché y sesiones
# =============================================================================
module "elasticache" {
  source = "./modules/elasticache"
  
  project_name = var.project_name
  environment  = var.environment
  
  vpc_id             = module.vpc.vpc_id
  private_subnet_ids = module.vpc.private_subnet_ids
  
  allowed_security_group_ids = [module.security.eks_node_security_group_id]
  
  # Redis para caché de aplicación
  redis_clusters = {
    session_cache = {
      node_type            = "cache.t4g.micro"
      num_cache_nodes      = 2
      parameter_group_name = "default.redis7"
      engine_version       = "7.0"
      port                 = 6379
      
      # Habilitar encriptación
      at_rest_encryption_enabled = true
      transit_encryption_enabled = true
      
      # Configuración de cluster mode para escalabilidad
      automatic_failover_enabled = var.environment == "prod" ? true : false
    }
  }
}

# =============================================================================
# MSK - Amazon Managed Streaming for Apache Kafka
# =============================================================================
module "msk" {
  source = "./modules/msk"
  
  project_name = var.project_name
  environment  = var.environment
  
  vpc_id             = module.vpc.vpc_id
  private_subnet_ids = module.vpc.private_subnet_ids
  
  allowed_security_group_ids = [module.security.eks_node_security_group_id]
  
  # Configuración del cluster Kafka
  kafka_version      = "3.5.1"
  number_of_brokers  = 3 # Mínimo recomendado para producción
  instance_type      = var.environment == "prod" ? "kafka.m5.large" : "kafka.t3.small"
  
  # Almacenamiento por broker
  ebs_volume_size = 100
  
  # Configuración de seguridad
  encryption_in_transit_client_broker = "TLS"
  encryption_in_transit_in_cluster    = true
  
  # Logging
  enable_cloudwatch_logs = true
  enable_firehose_logs   = false
  enable_s3_logs         = true
}

# =============================================================================
# SQS - Colas de mensajes para procesamiento asíncrono
# =============================================================================
module "sqs" {
  source = "./modules/sqs"
  
  project_name = var.project_name
  environment  = var.environment
  
  # Definir las colas necesarias
  queues = {
    email_notifications = {
      delay_seconds             = 0
      max_message_size          = 262144 # 256 KB
      message_retention_seconds = 345600 # 4 días
      receive_wait_time_seconds = 10     # Long polling
      
      # Dead Letter Queue para mensajes fallidos
      enable_dlq                = true
      max_receive_count         = 3
      
      # Encriptación con KMS
      enable_encryption = true
    }
    
    order_processing = {
      delay_seconds             = 0
      max_message_size          = 262144
      message_retention_seconds = 1209600 # 14 días
      receive_wait_time_seconds = 10
      
      enable_dlq        = true
      max_receive_count = 5
      enable_encryption = true
      
      # FIFO para garantizar orden
      fifo_queue = true
    }
    
    image_processing = {
      delay_seconds             = 0
      max_message_size          = 262144
      message_retention_seconds = 345600
      receive_wait_time_seconds = 10
      
      enable_dlq        = true
      max_receive_count = 3
      enable_encryption = true
    }
  }
}

# =============================================================================
# SNS - Notificaciones pub/sub
# =============================================================================
module "sns" {
  source = "./modules/sns"
  
  project_name = var.project_name
  environment  = var.environment
  
  topics = {
    user_events = {
      display_name = "User Events Topic"
      
      # Encriptación
      kms_master_key_id = "alias/aws/sns"
      
      # Suscripciones
      subscriptions = [
        {
          protocol = "sqs"
          endpoint = module.sqs.queue_arns["email_notifications"]
        }
      ]
    }
    
    order_events = {
      display_name      = "Order Events Topic"
      kms_master_key_id = "alias/aws/sns"
      
      subscriptions = []
    }
  }
}

# =============================================================================
# S3 - Almacenamiento de objetos
# =============================================================================
module "s3" {
  source = "./modules/s3"
  
  project_name = var.project_name
  environment  = var.environment
  
  buckets = {
    # Bucket para assets estáticos (imágenes, archivos)
    assets = {
      versioning_enabled = true
      
      # Lifecycle para mover objetos antiguos a storage más barato
      lifecycle_rules = [{
        id      = "archive-old-objects"
        enabled = true
        
        transition = [{
          days          = 90
          storage_class = "STANDARD_IA"
        }]
      }]
      
      # Habilitar encriptación por defecto
      enable_encryption = true
      
      # CORS para acceso desde frontend
      cors_rules = [{
        allowed_headers = ["*"]
        allowed_methods = ["GET", "HEAD"]
        allowed_origins = ["*"]
        max_age_seconds = 3000
      }]
    }
    
    # Bucket para backups
    backups = {
      versioning_enabled = true
      
      lifecycle_rules = [{
        id      = "glacier-transition"
        enabled = true
        
        transition = [{
          days          = 30
          storage_class = "GLACIER"
        }]
        
        expiration = {
          days = 365
        }
      }]
      
      enable_encryption = true
    }
    
    # Bucket para logs de aplicación
    application_logs = {
      versioning_enabled = false
      
      lifecycle_rules = [{
        id      = "delete-old-logs"
        enabled = true
        
        expiration = {
          days = 90
        }
      }]
      
      enable_encryption = true
    }
  }
}

# =============================================================================
# ECR - Registro de imágenes Docker
# =============================================================================
module "ecr" {
  source = "./modules/ecr"
  
  project_name = var.project_name
  environment  = var.environment
  
  # Repositorios para cada microservicio
  repositories = [
    "users-service",
    "orders-service",
    "products-service",
    "payments-service",
    "notifications-service",
    "api-gateway"
  ]
  
  # Escaneo automático de vulnerabilidades
  scan_on_push = true
  
  # Encriptación de imágenes
  encryption_type = "KMS"
  
  # Política de retención de imágenes
  image_retention_count = 10
}

# =============================================================================
# CLOUDWATCH - Logs y métricas
# =============================================================================
module "cloudwatch" {
  source = "./modules/cloudwatch"
  
  project_name = var.project_name
  environment  = var.environment
  
  # Log groups para diferentes componentes
  log_groups = {
    eks_cluster = {
      name              = "/aws/eks/${var.project_name}-${var.environment}/cluster"
      retention_in_days = 30
    }
    
    application = {
      name              = "/aws/application/${var.project_name}-${var.environment}"
      retention_in_days = 14
    }
    
    lambda = {
      name              = "/aws/lambda/${var.project_name}-${var.environment}"
      retention_in_days = 7
    }
  }
  
  # Alarmas críticas
  alarms = {
    high_cpu_eks = {
      metric_name         = "CPUUtilization"
      namespace           = "AWS/ECS"
      comparison_operator = "GreaterThanThreshold"
      threshold           = 80
      evaluation_periods  = 2
      period              = 300
      statistic           = "Average"
    }
    
    high_error_rate = {
      metric_name         = "5XXError"
      namespace           = "AWS/ApiGateway"
      comparison_operator = "GreaterThanThreshold"
      threshold           = 10
      evaluation_periods  = 1
      period              = 60
      statistic           = "Sum"
    }
  }
}

# =============================================================================
# CODEBUILD - Build de aplicaciones
# =============================================================================
module "codebuild" {
  source = "./modules/codebuild"
  
  project_name = var.project_name
  environment  = var.environment
  
  vpc_id             = module.vpc.vpc_id
  private_subnet_ids = module.vpc.private_subnet_ids
  
  # Proyectos de build para cada microservicio
  build_projects = {
    users_service = {
      source_type      = "GITHUB"
      source_location  = "https://github.com/mi-org/users-service.git"
      buildspec        = "buildspec.yml"
      
      environment = {
        compute_type    = "BUILD_GENERAL1_SMALL"
        image           = "aws/codebuild/standard:7.0"
        type            = "LINUX_CONTAINER"
        privileged_mode = true # Necesario para Docker
      }
      
      # Variables de entorno
      environment_variables = {
        AWS_ACCOUNT_ID = data.aws_caller_identity.current.account_id
        ECR_REPO_NAME  = "users-service"
        AWS_REGION     = var.aws_region
      }
    }
    
    orders_service = {
      source_type     = "GITHUB"
      source_location = "https://github.com/mi-org/orders-service.git"
      buildspec       = "buildspec.yml"
      
      environment = {
        compute_type    = "BUILD_GENERAL1_SMALL"
        image           = "aws/codebuild/standard:7.0"
        type            = "LINUX_CONTAINER"
        privileged_mode = true
      }
      
      environment_variables = {
        AWS_ACCOUNT_ID = data.aws_caller_identity.current.account_id
        ECR_REPO_NAME  = "orders-service"
        AWS_REGION     = var.aws_region
      }
    }
  }
  
  # Bucket S3 para artifacts de build
  artifacts_bucket_id = module.s3.bucket_ids["backups"]
}

# =============================================================================
# CODEPIPELINE - CI/CD Pipelines
# =============================================================================
module "codepipeline" {
  source = "./modules/codepipeline"
  
  project_name = var.project_name
  environment  = var.environment
  
  # Pipelines para despliegue automático
  pipelines = {
    users_service = {
      source = {
        provider          = "GitHub"
        repository        = "mi-org/users-service"
        branch            = var.environment == "prod" ? "main" : "develop"
        oauth_token_param = "/codepipeline/github/token"
      }
      
      build = {
        project_name = module.codebuild.project_names["users_service"]
      }
      
      deploy = {
        provider       = "EKS"
        cluster_name   = module.eks.cluster_name
        namespace      = "microservices"
        deployment     = "users-service"
      }
    }
  }
  
  artifacts_bucket_id = module.s3.bucket_ids["backups"]
  
  # SNS para notificaciones de pipeline
  notification_topic_arn = module.sns.topic_arns["order_events"]
}

# =============================================================================
# ROUTE53 - DNS
# =============================================================================
module "route53" {
  source = "./modules/route53"
  
  project_name = var.project_name
  environment  = var.environment
  
  # Zona DNS privada para resolución interna
  private_zone = {
    name   = "${var.environment}.internal"
    vpc_id = module.vpc.vpc_id
  }
  
  # Zona DNS pública (si tienes un dominio)
  public_zone = var.domain_name != "" ? {
    name = var.domain_name
  } : null
}

# =============================================================================
# WAF - Web Application Firewall
# =============================================================================
module "waf" {
  source = "./modules/waf"
  
  project_name = var.project_name
  environment  = var.environment
  
  # Reglas de seguridad
  rules = {
    rate_limit = {
      priority = 1
      
      rate_based_statement = {
        limit              = 2000
        aggregate_key_type = "IP"
      }
    }
    
    geo_blocking = {
      priority = 2
      
      # Bloquear países específicos si es necesario
      geo_match_statement = {
        country_codes = var.blocked_countries
      }
    }
    
    sql_injection = {
      priority = 3
      
      sqli_match_statement = {
        field_to_match = {
          all_query_arguments = {}
        }
      }
    }
    
    xss_protection = {
      priority = 4
      
      xss_match_statement = {
        field_to_match = {
          body = {}
        }
      }
    }
  }
}

# =============================================================================
# SECRETS MANAGER - Gestión de secretos
# =============================================================================
module "secrets" {
  source = "./modules/secrets"
  
  project_name = var.project_name
  environment  = var.environment
  
  # Secretos para microservicios
  secrets = {
    db_credentials = {
      description = "Database credentials for microservices"
      
      # Los valores reales se deben establecer manualmente o via CLI
      secret_string = jsonencode({
        username = "admin"
        password = "CHANGE_ME" # Esto se debe cambiar
      })
    }
    
    api_keys = {
      description = "External API keys"
      
      secret_string = jsonencode({
        stripe_key    = "CHANGE_ME"
        sendgrid_key  = "CHANGE_ME"
        google_oauth  = "CHANGE_ME"
      })
    }
  }
  
  # Rotación automática de secretos
  enable_rotation        = true
  rotation_days          = 30
  rotation_lambda_arn    = "" # Se necesita crear una Lambda para rotación
}

# =============================================================================
# KMS - Gestión de claves de encriptación
# =============================================================================
module "kms" {
  source = "./modules/kms"
  
  project_name = var.project_name
  environment  = var.environment
  
  # Claves de encriptación para diferentes servicios
  keys = {
    rds = {
      description             = "KMS key for RDS encryption"
      deletion_window_in_days = 10
      enable_key_rotation     = true
      
      # Política de acceso
      policy_statements = [
        {
          sid    = "Enable IAM User Permissions"
          effect = "Allow"
          
          principals = {
            type        = "AWS"
            identifiers = ["arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"]
          }
          
          actions   = ["kms:*"]
          resources = ["*"]
        }
      ]
    }
    
    s3 = {
      description             = "KMS key for S3 encryption"
      deletion_window_in_days = 10
      enable_key_rotation     = true
    }
    
    secrets = {
      description             = "KMS key for Secrets Manager"
      deletion_window_in_days = 10
      enable_key_rotation     = true
    }
  }
}

# =============================================================================
# IAM - Roles y políticas
# =============================================================================
module "iam" {
  source = "./modules/iam"
  
  project_name = var.project_name
  environment  = var.environment
  
  # Roles para diferentes componentes
  eks_cluster_role_arn        = module.eks.cluster_role_arn
  eks_node_role_arn           = module.eks.node_role_arn
  
  # Service accounts para Kubernetes
  oidc_provider_arn = module.eks.oidc_provider_arn
  
  # Roles para microservicios
  service_roles = {
    users_service = {
      dynamodb_tables = []
      s3_buckets      = [module.s3.bucket_arns["assets"]]
      sqs_queues      = []
      sns_topics      = [module.sns.topic_arns["user_events"]]
    }
    
    orders_service = {
      dynamodb_tables = []
      s3_buckets      = []
      sqs_queues      = [module.sqs.queue_arns["order_processing"]]
      sns_topics      = [module.sns.topic_arns["order_events"]]
    }
  }
}

# Data sources
data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

# =============================================================================
# OUTPUTS
# =============================================================================
output "vpc_id" {
  description = "ID de la VPC creada"
  value       = module.vpc.vpc_id
}

output "eks_cluster_endpoint" {
  description = "Endpoint del cluster EKS"
  value       = module.eks.cluster_endpoint
  sensitive   = true
}

output "eks_cluster_name" {
  description = "Nombre del cluster EKS"
  value       = module.eks.cluster_name
}

output "rds_endpoints" {
  description = "Endpoints de las bases de datos RDS"
  value       = module.rds.db_endpoints
  sensitive   = true
}

output "redis_endpoints" {
  description = "Endpoints de Redis"
  value       = module.elasticache.redis_endpoints
  sensitive   = true
}

output "msk_bootstrap_brokers" {
  description = "Bootstrap brokers de Kafka"
  value       = module.msk.bootstrap_brokers
  sensitive   = true
}

output "ecr_repository_urls" {
  description = "URLs de los repositorios ECR"
  value       = module.ecr.repository_urls
}

output "s3_bucket_names" {
  description = "Nombres de los buckets S3"
  value       = module.s3.bucket_names
}
