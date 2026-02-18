/**
 * EKS MODULE - VARIABLES
 */

variable "project_name" {
  description = "Nombre del proyecto"
  type        = string
}

variable "environment" {
  description = "Entorno (dev, staging, prod)"
  type        = string
}

variable "vpc_id" {
  description = "ID de la VPC"
  type        = string
}

variable "private_subnet_ids" {
  description = "IDs de las subnets privadas para los nodos"
  type        = list(string)
}

variable "cluster_version" {
  description = "Versión de Kubernetes"
  type        = string
  default     = "1.28"
}

variable "node_groups" {
  description = "Configuración de node groups"
  type = map(object({
    desired_size   = number
    min_size       = number
    max_size       = number
    instance_types = list(string)
    capacity_type  = string
    disk_size      = optional(number, 50)
    labels         = map(string)
    taints = list(object({
      key    = string
      value  = string
      effect = string
    }))
  }))
}

variable "enable_cluster_autoscaler" {
  description = "Habilitar Cluster Autoscaler"
  type        = bool
  default     = true
}

variable "enable_aws_load_balancer_controller" {
  description = "Habilitar AWS Load Balancer Controller"
  type        = bool
  default     = true
}

variable "enable_metrics_server" {
  description = "Habilitar Metrics Server"
  type        = bool
  default     = true
}

variable "enable_ebs_csi_driver" {
  description = "Habilitar EBS CSI Driver"
  type        = bool
  default     = true
}
