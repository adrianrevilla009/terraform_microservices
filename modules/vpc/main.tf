/**
 * MÓDULO VPC - NETWORKING
 * 
 * Este módulo crea toda la infraestructura de red:
 * - VPC (Virtual Private Cloud)
 * - Subnets públicas, privadas y de base de datos
 * - Internet Gateway (para acceso a internet desde subnets públicas)
 * - NAT Gateways (para acceso a internet desde subnets privadas)
 * - Route Tables (tablas de enrutamiento)
 * - Network ACLs (firewalls a nivel de subnet)
 */

# =============================================================================
# VPC - Virtual Private Cloud
# =============================================================================

# La VPC es la red virtual aislada en AWS donde vivirán todos nuestros recursos
resource "aws_vpc" "main" {
  cidr_block = var.vpc_cidr
  
  # Habilitar DNS es crucial para que los servicios se puedan encontrar por nombre
  enable_dns_hostnames = var.enable_dns_hostnames
  enable_dns_support   = var.enable_dns_support
  
  # Habilitar ClassicLink solo si necesitas compatibilidad con EC2-Classic (legacy)
  enable_classiclink             = false
  enable_classiclink_dns_support = false
  
  tags = {
    Name = "${var.project_name}-${var.environment}-vpc"
  }
}

# =============================================================================
# INTERNET GATEWAY
# =============================================================================

# El Internet Gateway permite que recursos en subnets públicas se comuniquen con internet
resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id
  
  tags = {
    Name = "${var.project_name}-${var.environment}-igw"
  }
}

# =============================================================================
# SUBNETS PÚBLICAS
# =============================================================================

# Las subnets públicas tienen acceso directo a internet vía Internet Gateway
# Aquí ponemos: Load Balancers, Bastions, NAT Gateways
resource "aws_subnet" "public" {
  count = length(var.public_subnet_cidrs)
  
  vpc_id            = aws_vpc.main.id
  cidr_block        = var.public_subnet_cidrs[count.index]
  availability_zone = var.availability_zones[count.index]
  
  # Auto-asignar IP pública a instancias lanzadas aquí
  map_public_ip_on_launch = true
  
  tags = {
    Name = "${var.project_name}-${var.environment}-public-${var.availability_zones[count.index]}"
    Type = "public"
    
    # Tags especiales para que EKS pueda descubrir estas subnets
    "kubernetes.io/role/elb" = "1" # Para load balancers públicos
    "kubernetes.io/cluster/${var.project_name}-${var.environment}" = "shared"
  }
}

# =============================================================================
# SUBNETS PRIVADAS
# =============================================================================

# Las subnets privadas NO tienen acceso directo a internet
# Pueden salir a internet solo a través de NAT Gateway
# Aquí ponemos: Pods de Kubernetes, instancias de aplicación, workers
resource "aws_subnet" "private" {
  count = length(var.private_subnet_cidrs)
  
  vpc_id            = aws_vpc.main.id
  cidr_block        = var.private_subnet_cidrs[count.index]
  availability_zone = var.availability_zones[count.index]
  
  # NO asignar IPs públicas - estas instancias son privadas
  map_public_ip_on_launch = false
  
  tags = {
    Name = "${var.project_name}-${var.environment}-private-${var.availability_zones[count.index]}"
    Type = "private"
    
    # Tags para que EKS pueda usar estas subnets para los pods
    "kubernetes.io/role/internal-elb" = "1" # Para load balancers internos
    "kubernetes.io/cluster/${var.project_name}-${var.environment}" = "shared"
  }
}

# =============================================================================
# SUBNETS DE BASE DE DATOS
# =============================================================================

# Las subnets de base de datos están completamente aisladas
# NO tienen salida a internet, solo pueden comunicarse dentro de la VPC
# Aquí ponemos: RDS, ElastiCache, bases de datos en general
resource "aws_subnet" "database" {
  count = length(var.database_subnet_cidrs)
  
  vpc_id            = aws_vpc.main.id
  cidr_block        = var.database_subnet_cidrs[count.index]
  availability_zone = var.availability_zones[count.index]
  
  map_public_ip_on_launch = false
  
  tags = {
    Name = "${var.project_name}-${var.environment}-database-${var.availability_zones[count.index]}"
    Type = "database"
  }
}

# =============================================================================
# ELASTIC IPs PARA NAT GATEWAYS
# =============================================================================

# IPs públicas estáticas para los NAT Gateways
# En producción, queremos una IP estática para cada NAT Gateway
resource "aws_eip" "nat" {
  count = var.enable_nat_gateway ? (var.single_nat_gateway ? 1 : length(var.availability_zones)) : 0
  
  domain = "vpc"
  
  # El NAT Gateway debe existir antes de poder asociar la EIP
  depends_on = [aws_internet_gateway.main]
  
  tags = {
    Name = "${var.project_name}-${var.environment}-nat-eip-${count.index + 1}"
  }
}

# =============================================================================
# NAT GATEWAYS
# =============================================================================

# NAT Gateway permite que instancias en subnets privadas inicien conexiones a internet
# (por ejemplo, para descargar paquetes, llamar APIs externas)
# pero BLOQUEA conexiones entrantes desde internet
resource "aws_nat_gateway" "main" {
  count = var.enable_nat_gateway ? (var.single_nat_gateway ? 1 : length(var.availability_zones)) : 0
  
  # El NAT Gateway debe estar en una subnet pública
  subnet_id = aws_subnet.public[count.index].id
  
  # Asociar la Elastic IP
  allocation_id = aws_eip.nat[count.index].id
  
  tags = {
    Name = "${var.project_name}-${var.environment}-nat-${var.availability_zones[count.index]}"
  }
  
  depends_on = [aws_internet_gateway.main]
}

# =============================================================================
# ROUTE TABLES - SUBNETS PÚBLICAS
# =============================================================================

# Tabla de rutas para subnets públicas: el tráfico va directamente al Internet Gateway
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id
  
  tags = {
    Name = "${var.project_name}-${var.environment}-public-rt"
    Type = "public"
  }
}

# Ruta por defecto: todo el tráfico (0.0.0.0/0) va al Internet Gateway
resource "aws_route" "public_internet_gateway" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.main.id
}

# Asociar la route table a cada subnet pública
resource "aws_route_table_association" "public" {
  count = length(var.public_subnet_cidrs)
  
  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

# =============================================================================
# ROUTE TABLES - SUBNETS PRIVADAS
# =============================================================================

# Tabla de rutas para subnets privadas: el tráfico sale a través del NAT Gateway
resource "aws_route_table" "private" {
  # Si tenemos single NAT, solo una route table
  # Si tenemos múltiples NATs (HA), una route table por AZ
  count = var.enable_nat_gateway ? (var.single_nat_gateway ? 1 : length(var.availability_zones)) : 0
  
  vpc_id = aws_vpc.main.id
  
  tags = {
    Name = "${var.project_name}-${var.environment}-private-rt-${count.index + 1}"
    Type = "private"
  }
}

# Ruta por defecto: todo el tráfico va al NAT Gateway
resource "aws_route" "private_nat_gateway" {
  count = var.enable_nat_gateway ? (var.single_nat_gateway ? 1 : length(var.availability_zones)) : 0
  
  route_table_id         = aws_route_table.private[count.index].id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.main[count.index].id
}

# Asociar route tables a subnets privadas
resource "aws_route_table_association" "private" {
  count = length(var.private_subnet_cidrs)
  
  subnet_id = aws_subnet.private[count.index].id
  
  # Si single NAT, todas las subnets usan la misma route table
  # Si multi NAT, cada subnet usa la route table de su AZ
  route_table_id = var.single_nat_gateway ? aws_route_table.private[0].id : aws_route_table.private[count.index].id
}

# =============================================================================
# ROUTE TABLES - SUBNETS DE BASE DE DATOS
# =============================================================================

# Subnets de base de datos NO tienen salida a internet
# Solo comunicación dentro de la VPC
resource "aws_route_table" "database" {
  vpc_id = aws_vpc.main.id
  
  tags = {
    Name = "${var.project_name}-${var.environment}-database-rt"
    Type = "database"
  }
}

resource "aws_route_table_association" "database" {
  count = length(var.database_subnet_cidrs)
  
  subnet_id      = aws_subnet.database[count.index].id
  route_table_id = aws_route_table.database.id
}

# =============================================================================
# VPC FLOW LOGS
# =============================================================================

# Flow Logs capturan información sobre el tráfico IP en la VPC
# Útil para troubleshooting, análisis de seguridad, y detección de anomalías
resource "aws_flow_log" "main" {
  iam_role_arn    = aws_iam_role.vpc_flow_log.arn
  log_destination = aws_cloudwatch_log_group.vpc_flow_log.arn
  traffic_type    = "ALL" # Capturar ACCEPT, REJECT, y ALL
  vpc_id          = aws_vpc.main.id
  
  tags = {
    Name = "${var.project_name}-${var.environment}-vpc-flow-log"
  }
}

resource "aws_cloudwatch_log_group" "vpc_flow_log" {
  name              = "/aws/vpc/${var.project_name}-${var.environment}"
  retention_in_days = 7 # Ajustar según necesidades de auditoría
  
  tags = {
    Name = "${var.project_name}-${var.environment}-vpc-flow-log"
  }
}

# IAM Role para que VPC Flow Logs pueda escribir en CloudWatch
resource "aws_iam_role" "vpc_flow_log" {
  name = "${var.project_name}-${var.environment}-vpc-flow-log-role"
  
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "vpc-flow-logs.amazonaws.com"
        }
      }
    ]
  })
}

resource "aws_iam_role_policy" "vpc_flow_log" {
  name = "${var.project_name}-${var.environment}-vpc-flow-log-policy"
  role = aws_iam_role.vpc_flow_log.id
  
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents",
          "logs:DescribeLogGroups",
          "logs:DescribeLogStreams"
        ]
        Effect   = "Allow"
        Resource = "*"
      }
    ]
  })
}

# =============================================================================
# VPC ENDPOINTS
# =============================================================================

# VPC Endpoints permiten conexión privada a servicios de AWS sin usar internet
# Esto mejora seguridad y reduce costos de transferencia de datos

# S3 Gateway Endpoint (gratis)
resource "aws_vpc_endpoint" "s3" {
  vpc_id       = aws_vpc.main.id
  service_name = "com.amazonaws.${data.aws_region.current.name}.s3"
  
  # Gateway endpoint se asocia a route tables
  route_table_ids = concat(
    [aws_route_table.public.id],
    aws_route_table.private[*].id,
    [aws_route_table.database.id]
  )
  
  tags = {
    Name = "${var.project_name}-${var.environment}-s3-endpoint"
  }
}

# DynamoDB Gateway Endpoint (gratis)
resource "aws_vpc_endpoint" "dynamodb" {
  vpc_id       = aws_vpc.main.id
  service_name = "com.amazonaws.${data.aws_region.current.name}.dynamodb"
  
  route_table_ids = concat(
    [aws_route_table.public.id],
    aws_route_table.private[*].id
  )
  
  tags = {
    Name = "${var.project_name}-${var.environment}-dynamodb-endpoint"
  }
}

# ECR Interface Endpoint (tiene costo pero mejora seguridad)
resource "aws_vpc_endpoint" "ecr_api" {
  vpc_id              = aws_vpc.main.id
  service_name        = "com.amazonaws.${data.aws_region.current.name}.ecr.api"
  vpc_endpoint_type   = "Interface"
  
  # Interface endpoints se asocian a subnets
  subnet_ids = aws_subnet.private[*].id
  
  security_group_ids = [aws_security_group.vpc_endpoints.id]
  
  private_dns_enabled = true
  
  tags = {
    Name = "${var.project_name}-${var.environment}-ecr-api-endpoint"
  }
}

resource "aws_vpc_endpoint" "ecr_dkr" {
  vpc_id              = aws_vpc.main.id
  service_name        = "com.amazonaws.${data.aws_region.current.name}.ecr.dkr"
  vpc_endpoint_type   = "Interface"
  
  subnet_ids         = aws_subnet.private[*].id
  security_group_ids = [aws_security_group.vpc_endpoints.id]
  
  private_dns_enabled = true
  
  tags = {
    Name = "${var.project_name}-${var.environment}-ecr-dkr-endpoint"
  }
}

# Security Group para VPC Endpoints
resource "aws_security_group" "vpc_endpoints" {
  name        = "${var.project_name}-${var.environment}-vpc-endpoints-sg"
  description = "Security group for VPC endpoints"
  vpc_id      = aws_vpc.main.id
  
  ingress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
    description = "Allow HTTPS from VPC"
  }
  
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Allow all outbound"
  }
  
  tags = {
    Name = "${var.project_name}-${var.environment}-vpc-endpoints-sg"
  }
}

# Data source para obtener la región actual
data "aws_region" "current" {}
