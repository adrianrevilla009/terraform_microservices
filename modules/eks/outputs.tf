/**
 * EKS MODULE - OUTPUTS
 */

output "cluster_id" {
  description = "ID del cluster EKS"
  value       = aws_eks_cluster.main.id
}

output "cluster_name" {
  description = "Nombre del cluster EKS"
  value       = aws_eks_cluster.main.name
}

output "cluster_endpoint" {
  description = "Endpoint del API server de Kubernetes"
  value       = aws_eks_cluster.main.endpoint
}

output "cluster_certificate_authority_data" {
  description = "Certificado CA del cluster"
  value       = aws_eks_cluster.main.certificate_authority[0].data
  sensitive   = true
}

output "cluster_security_group_id" {
  description = "Security group del cluster"
  value       = aws_eks_cluster.main.vpc_config[0].cluster_security_group_id
}

output "cluster_role_arn" {
  description = "ARN del rol IAM del cluster"
  value       = aws_iam_role.cluster.arn
}

output "node_role_arn" {
  description = "ARN del rol IAM de los nodos"
  value       = aws_iam_role.node.arn
}

output "node_security_group_id" {
  description = "Security group de los nodos"
  value       = aws_security_group.node.id
}

output "oidc_provider_arn" {
  description = "ARN del OIDC provider para IRSA"
  value       = aws_iam_openid_connect_provider.cluster.arn
}

output "oidc_provider_url" {
  description = "URL del OIDC provider"
  value       = aws_iam_openid_connect_provider.cluster.url
}

output "node_group_ids" {
  description = "IDs de los node groups"
  value       = { for k, v in aws_eks_node_group.main : k => v.id }
}

output "node_group_arns" {
  description = "ARNs de los node groups"
  value       = { for k, v in aws_eks_node_group.main : k => v.arn }
}

output "cluster_version" {
  description = "Versión de Kubernetes del cluster"
  value       = aws_eks_cluster.main.version
}
