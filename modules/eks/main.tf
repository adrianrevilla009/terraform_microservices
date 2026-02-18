/**
 * MÓDULO EKS - ELASTIC KUBERNETES SERVICE
 * 
 * Este módulo crea un cluster de Kubernetes completamente gestionado por AWS.
 * Incluye:
 * - Cluster EKS con plano de control gestionado
 * - Node Groups para ejecutar los pods
 * - Add-ons esenciales (CNI, CoreDNS, kube-proxy)
 * - IRSA (IAM Roles for Service Accounts)
 * - Integración con VPC y subnets
 */

# =============================================================================
# EKS CLUSTER - PLANO DE CONTROL
# =============================================================================

# El cluster EKS es el plano de control de Kubernetes (API server, scheduler, controller manager)
# AWS lo gestiona completamente - nosotros solo configuramos
resource "aws_eks_cluster" "main" {
  name     = "${var.project_name}-${var.environment}"
  role_arn = aws_iam_role.cluster.arn
  version  = var.cluster_version
  
  # Configuración de red del cluster
  vpc_config {
    subnet_ids = var.private_subnet_ids
    
    # Endpoint público permite acceso a la API de Kubernetes desde internet
    # En producción crítica, considera hacerlo privado y acceder vía VPN
    endpoint_private_access = true  # Acceso desde dentro de la VPC
    endpoint_public_access  = true  # Acceso desde internet (con restricciones)
    
    # Opcional: Restringir qué IPs pueden acceder al endpoint público
    # public_access_cidrs = ["203.0.113.0/24"]
    
    # Security groups adicionales (además del default del cluster)
    security_group_ids = []
  }
  
  # Habilitar logging del plano de control
  # Útil para debugging y auditoría
  enabled_cluster_log_types = [
    "api",           # Llamadas a la API de Kubernetes
    "audit",         # Eventos de auditoría
    "authenticator", # Autenticación
    "controllerManager",
    "scheduler"
  ]
  
  # Encriptación de secretos en etcd usando KMS
  encryption_config {
    provider {
      key_arn = aws_kms_key.eks.arn
    }
    
    resources = ["secrets"]
  }
  
  # El cluster depende del rol IAM
  depends_on = [
    aws_iam_role_policy_attachment.cluster_AmazonEKSClusterPolicy,
    aws_iam_role_policy_attachment.cluster_AmazonEKSVPCResourceController,
    aws_cloudwatch_log_group.cluster
  ]
  
  tags = {
    Name = "${var.project_name}-${var.environment}-eks-cluster"
  }
}

# =============================================================================
# CLOUDWATCH LOG GROUP PARA CLUSTER LOGS
# =============================================================================

resource "aws_cloudwatch_log_group" "cluster" {
  name              = "/aws/eks/${var.project_name}-${var.environment}/cluster"
  retention_in_days = 30
  
  tags = {
    Name = "${var.project_name}-${var.environment}-eks-logs"
  }
}

# =============================================================================
# KMS KEY PARA ENCRIPTACIÓN DE SECRETOS
# =============================================================================

resource "aws_kms_key" "eks" {
  description             = "EKS Secret Encryption Key for ${var.project_name}-${var.environment}"
  deletion_window_in_days = 10
  enable_key_rotation     = true
  
  tags = {
    Name = "${var.project_name}-${var.environment}-eks-secrets"
  }
}

resource "aws_kms_alias" "eks" {
  name          = "alias/${var.project_name}-${var.environment}-eks"
  target_key_id = aws_kms_key.eks.key_id
}

# =============================================================================
# IAM ROLE PARA EL CLUSTER
# =============================================================================

# El cluster necesita un rol IAM para gestionar recursos de AWS
resource "aws_iam_role" "cluster" {
  name = "${var.project_name}-${var.environment}-eks-cluster-role"
  
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = {
        Service = "eks.amazonaws.com"
      }
    }]
  })
  
  tags = {
    Name = "${var.project_name}-${var.environment}-eks-cluster-role"
  }
}

# Políticas gestionadas por AWS necesarias para el cluster
resource "aws_iam_role_policy_attachment" "cluster_AmazonEKSClusterPolicy" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
  role       = aws_iam_role.cluster.name
}

resource "aws_iam_role_policy_attachment" "cluster_AmazonEKSVPCResourceController" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSVPCResourceController"
  role       = aws_iam_role.cluster.name
}

# =============================================================================
# NODE GROUPS - WORKERS DE KUBERNETES
# =============================================================================

# Los node groups son grupos de instancias EC2 que ejecutan los pods
# Se pueden tener múltiples node groups para diferentes tipos de workloads

resource "aws_eks_node_group" "main" {
  for_each = var.node_groups
  
  cluster_name    = aws_eks_cluster.main.name
  node_group_name = "${var.project_name}-${var.environment}-${each.key}"
  node_role_arn   = aws_iam_role.node.arn
  subnet_ids      = var.private_subnet_ids
  
  # Configuración de escalado
  scaling_config {
    desired_size = each.value.desired_size
    max_size     = each.value.max_size
    min_size     = each.value.min_size
  }
  
  # Configuración de actualización
  # max_unavailable: cuántos nodos pueden estar inactivos durante una actualización
  update_config {
    max_unavailable = 1
  }
  
  # Tipo de instancias
  instance_types = each.value.instance_types
  
  # ON_DEMAND o SPOT
  capacity_type = each.value.capacity_type
  
  # Tamaño del disco de cada nodo
  disk_size = lookup(each.value, "disk_size", 50)
  
  # AMI type (Amazon Linux 2, Bottlerocket, Ubuntu)
  ami_type = "AL2_x86_64"
  
  # Labels de Kubernetes que se aplican a los nodos
  # Útiles para node selectors y affinity
  labels = each.value.labels
  
  # Taints - evitan que pods se programen en estos nodos
  # a menos que tengan la toleración correspondiente
  dynamic "taint" {
    for_each = each.value.taints
    content {
      key    = taint.value.key
      value  = taint.value.value
      effect = taint.value.effect
    }
  }
  
  # Launch template para personalización adicional
  launch_template {
    id      = aws_launch_template.node[each.key].id
    version = "$Latest"
  }
  
  # Dependencias - asegurar que IAM esté configurado antes
  depends_on = [
    aws_iam_role_policy_attachment.node_AmazonEKSWorkerNodePolicy,
    aws_iam_role_policy_attachment.node_AmazonEKS_CNI_Policy,
    aws_iam_role_policy_attachment.node_AmazonEC2ContainerRegistryReadOnly,
  ]
  
  tags = {
    Name = "${var.project_name}-${var.environment}-${each.key}-node-group"
  }
  
  # Ciclo de vida - ignorar cambios en desired_size
  # porque el Cluster Autoscaler lo modifica dinámicamente
  lifecycle {
    ignore_changes = [scaling_config[0].desired_size]
  }
}

# =============================================================================
# LAUNCH TEMPLATES PARA NODE GROUPS
# =============================================================================

# Launch template permite personalizar la configuración de las instancias
resource "aws_launch_template" "node" {
  for_each = var.node_groups
  
  name_prefix = "${var.project_name}-${var.environment}-${each.key}-"
  
  # Configuración de red
  vpc_security_group_ids = [aws_security_group.node.id]
  
  # Monitoring detallado (tiene costo adicional pero muy útil)
  monitoring {
    enabled = true
  }
  
  # Metadatos de instancia (IMDSv2 para mayor seguridad)
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"  # Requiere IMDSv2
    http_put_response_hop_limit = 1
    instance_metadata_tags      = "enabled"
  }
  
  # Script de user data para configuración adicional
  user_data = base64encode(templatefile("${path.module}/user_data.sh", {
    cluster_name        = aws_eks_cluster.main.name
    cluster_endpoint    = aws_eks_cluster.main.endpoint
    cluster_ca          = aws_eks_cluster.main.certificate_authority[0].data
    enable_monitoring   = true
  }))
  
  tag_specifications {
    resource_type = "instance"
    
    tags = {
      Name = "${var.project_name}-${var.environment}-${each.key}-node"
    }
  }
  
  tag_specifications {
    resource_type = "volume"
    
    tags = {
      Name = "${var.project_name}-${var.environment}-${each.key}-volume"
    }
  }
}

# =============================================================================
# IAM ROLE PARA NODOS
# =============================================================================

resource "aws_iam_role" "node" {
  name = "${var.project_name}-${var.environment}-eks-node-role"
  
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = {
        Service = "ec2.amazonaws.com"
      }
    }]
  })
  
  tags = {
    Name = "${var.project_name}-${var.environment}-eks-node-role"
  }
}

# Políticas necesarias para los nodos
resource "aws_iam_role_policy_attachment" "node_AmazonEKSWorkerNodePolicy" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy"
  role       = aws_iam_role.node.name
}

resource "aws_iam_role_policy_attachment" "node_AmazonEKS_CNI_Policy" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy"
  role       = aws_iam_role.node.name
}

resource "aws_iam_role_policy_attachment" "node_AmazonEC2ContainerRegistryReadOnly" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly"
  role       = aws_iam_role.node.name
}

# Política adicional para SSM (permite conectarse a los nodos sin SSH)
resource "aws_iam_role_policy_attachment" "node_AmazonSSMManagedInstanceCore" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
  role       = aws_iam_role.node.name
}

# =============================================================================
# SECURITY GROUP PARA NODOS
# =============================================================================

resource "aws_security_group" "node" {
  name        = "${var.project_name}-${var.environment}-eks-node-sg"
  description = "Security group for EKS worker nodes"
  vpc_id      = var.vpc_id
  
  # Permitir todo el tráfico entre nodos
  ingress {
    from_port = 0
    to_port   = 0
    protocol  = "-1"
    self      = true
    description = "Allow nodes to communicate with each other"
  }
  
  # Permitir tráfico desde el cluster (API server a nodos)
  ingress {
    from_port       = 1025
    to_port         = 65535
    protocol        = "tcp"
    security_groups = [aws_eks_cluster.main.vpc_config[0].cluster_security_group_id]
    description     = "Allow worker Kubelets and pods to receive communication from the cluster control plane"
  }
  
  # Permitir HTTPS desde el cluster
  ingress {
    from_port       = 443
    to_port         = 443
    protocol        = "tcp"
    security_groups = [aws_eks_cluster.main.vpc_config[0].cluster_security_group_id]
    description     = "Allow pods to communicate with the cluster API Server"
  }
  
  # Permitir todo el tráfico saliente
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Allow all outbound traffic"
  }
  
  tags = {
    Name                                                    = "${var.project_name}-${var.environment}-eks-node-sg"
    "kubernetes.io/cluster/${var.project_name}-${var.environment}" = "owned"
  }
}

# =============================================================================
# OIDC PROVIDER - PARA IRSA (IAM ROLES FOR SERVICE ACCOUNTS)
# =============================================================================

# IRSA permite que pods de Kubernetes asuman roles IAM
# Esto es más seguro que usar credenciales estáticas
data "tls_certificate" "cluster" {
  url = aws_eks_cluster.main.identity[0].oidc[0].issuer
}

resource "aws_iam_openid_connect_provider" "cluster" {
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = [data.tls_certificate.cluster.certificates[0].sha1_fingerprint]
  url             = aws_eks_cluster.main.identity[0].oidc[0].issuer
  
  tags = {
    Name = "${var.project_name}-${var.environment}-eks-oidc"
  }
}

# =============================================================================
# EKS ADD-ONS
# =============================================================================

# VPC CNI - Networking plugin para asignar IPs a pods
resource "aws_eks_addon" "vpc_cni" {
  cluster_name = aws_eks_cluster.main.name
  addon_name   = "vpc-cni"
  
  # Usar la versión más reciente compatible
  addon_version = data.aws_eks_addon_version.vpc_cni.version
  
  # Resolver conflictos sobrescribiendo
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "PRESERVE"
  
  tags = {
    Name = "${var.project_name}-${var.environment}-vpc-cni"
  }
}

# CoreDNS - DNS interno de Kubernetes
resource "aws_eks_addon" "coredns" {
  cluster_name = aws_eks_cluster.main.name
  addon_name   = "coredns"
  
  addon_version = data.aws_eks_addon_version.coredns.version
  
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "PRESERVE"
  
  # CoreDNS necesita que haya al menos un nodo activo
  depends_on = [aws_eks_node_group.main]
  
  tags = {
    Name = "${var.project_name}-${var.environment}-coredns"
  }
}

# kube-proxy - Mantiene reglas de red en los nodos
resource "aws_eks_addon" "kube_proxy" {
  cluster_name = aws_eks_cluster.main.name
  addon_name   = "kube-proxy"
  
  addon_version = data.aws_eks_addon_version.kube_proxy.version
  
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "PRESERVE"
  
  tags = {
    Name = "${var.project_name}-${var.environment}-kube-proxy"
  }
}

# EBS CSI Driver - Para usar volúmenes EBS con Kubernetes
resource "aws_eks_addon" "ebs_csi_driver" {
  count = var.enable_ebs_csi_driver ? 1 : 0
  
  cluster_name = aws_eks_cluster.main.name
  addon_name   = "aws-ebs-csi-driver"
  
  addon_version = data.aws_eks_addon_version.ebs_csi_driver.version
  
  service_account_role_arn = aws_iam_role.ebs_csi_driver[0].arn
  
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "PRESERVE"
  
  tags = {
    Name = "${var.project_name}-${var.environment}-ebs-csi-driver"
  }
}

# Data sources para obtener versiones de add-ons
data "aws_eks_addon_version" "vpc_cni" {
  addon_name         = "vpc-cni"
  kubernetes_version = aws_eks_cluster.main.version
  most_recent        = true
}

data "aws_eks_addon_version" "coredns" {
  addon_name         = "coredns"
  kubernetes_version = aws_eks_cluster.main.version
  most_recent        = true
}

data "aws_eks_addon_version" "kube_proxy" {
  addon_name         = "kube-proxy"
  kubernetes_version = aws_eks_cluster.main.version
  most_recent        = true
}

data "aws_eks_addon_version" "ebs_csi_driver" {
  addon_name         = "aws-ebs-csi-driver"
  kubernetes_version = aws_eks_cluster.main.version
  most_recent        = true
}

# =============================================================================
# IAM ROLE PARA EBS CSI DRIVER
# =============================================================================

resource "aws_iam_role" "ebs_csi_driver" {
  count = var.enable_ebs_csi_driver ? 1 : 0
  
  name = "${var.project_name}-${var.environment}-ebs-csi-driver"
  
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRoleWithWebIdentity"
      Effect = "Allow"
      Principal = {
        Federated = aws_iam_openid_connect_provider.cluster.arn
      }
      Condition = {
        StringEquals = {
          "${replace(aws_iam_openid_connect_provider.cluster.url, "https://", "")}:sub": "system:serviceaccount:kube-system:ebs-csi-controller-sa"
        }
      }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "ebs_csi_driver" {
  count = var.enable_ebs_csi_driver ? 1 : 0
  
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonEBSCSIDriverPolicy"
  role       = aws_iam_role.ebs_csi_driver[0].name
}
