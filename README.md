# Arquitectura de Microservicios en AWS con Terraform

Este proyecto contiene una infraestructura completa de microservicios en AWS, totalmente gestionada con Terraform.

## 📋 Índice

- [Arquitectura](#arquitectura)
- [Componentes](#componentes)
- [Estructura del Proyecto](#estructura-del-proyecto)
- [Prerequisitos](#prerequisitos)
- [Guía de Uso](#guía-de-uso)
- [Entornos](#entornos)
- [Seguridad](#seguridad)
- [Costos Estimados](#costos-estimados)
- [Troubleshooting](#troubleshooting)

## 🏗️ Arquitectura

Esta infraestructura implementa una arquitectura de microservicios moderna con los siguientes principios:

### Diseño Multi-Capa

```
┌─────────────────────────────────────────────────────────────┐
│                        Internet                              │
└─────────────────────┬───────────────────────────────────────┘
                      │
              ┌───────▼────────┐
              │   Route 53     │  DNS
              │   CloudFront   │  CDN
              │   WAF          │  Firewall
              └───────┬────────┘
                      │
┌─────────────────────▼───────────────────────────────────────┐
│                    VPC (10.0.0.0/16)                        │
│                                                              │
│  ┌─────────────────────────────────────────────────────┐   │
│  │        SUBNETS PÚBLICAS (10.0.1.0/24, etc)          │   │
│  │  - Application Load Balancers                       │   │
│  │  - NAT Gateways                                     │   │
│  └──────────────────┬──────────────────────────────────┘   │
│                     │                                       │
│  ┌──────────────────▼─────────────────────────────────┐   │
│  │      SUBNETS PRIVADAS (10.0.11.0/24, etc)          │   │
│  │  ┌──────────────────────────────────────────────┐  │   │
│  │  │           EKS CLUSTER                        │  │   │
│  │  │  ┌────────────────────────────────────────┐  │  │   │
│  │  │  │  Microservicios (Pods)                 │  │  │   │
│  │  │  │  - users-service                       │  │  │   │
│  │  │  │  - orders-service                      │  │  │   │
│  │  │  │  - products-service                    │  │  │   │
│  │  │  │  - payments-service                    │  │  │   │
│  │  │  │  - notifications-service               │  │  │   │
│  │  │  └────────────────────────────────────────┘  │  │   │
│  │  └──────────────────────────────────────────────┘  │   │
│  │  - MSK (Kafka)                                     │   │
│  │  - ElastiCache (Redis)                             │   │
│  └──────────────────┬──────────────────────────────────┘   │
│                     │                                       │
│  ┌──────────────────▼─────────────────────────────────┐   │
│  │    SUBNETS DE BASE DE DATOS (10.0.21.0/24, etc)   │   │
│  │  - RDS (PostgreSQL)                                │   │
│  │  - DynamoDB (via VPC endpoint)                     │   │
│  └────────────────────────────────────────────────────┘   │
│                                                              │
└──────────────────────────────────────────────────────────────┘

┌──────────────────────────────────────────────────────────────┐
│                    SERVICIOS EXTERNOS                         │
│  - S3 (via VPC endpoint)                                     │
│  - ECR (Docker Registry)                                     │
│  - CloudWatch (Logs & Metrics)                               │
│  - CodePipeline / CodeBuild (CI/CD)                          │
│  - SNS / SQS (Mensajería)                                    │
│  - Secrets Manager                                           │
└──────────────────────────────────────────────────────────────┘
```

### Patrones de Diseño Implementados

1. **Multi-Tenancy por Entorno**: Infraestructura separada para dev, staging, y prod
2. **High Availability**: Despliegue en múltiples Availability Zones
3. **Auto-Scaling**: Escalado automático basado en métricas
4. **Service Mesh Ready**: Preparado para Istio/Linkerd
5. **Event-Driven**: Comunicación asíncrona con Kafka y SQS
6. **Observability**: Logging, métricas y trazas centralizadas

## 🔧 Componentes

### Networking (VPC Module)

**¿Qué es?** Una red virtual privada que aísla tus recursos en AWS.

**Componentes:**
- **VPC**: Red virtual con CIDR 10.0.0.0/16 (65,536 IPs)
- **Subnets Públicas**: Para recursos con acceso directo a internet
- **Subnets Privadas**: Para microservicios (sin acceso directo a internet)
- **Subnets de BD**: Completamente aisladas
- **NAT Gateway**: Permite a subnets privadas salir a internet
- **Internet Gateway**: Puerta de enlace a internet
- **VPC Endpoints**: Conexión privada a servicios AWS (S3, ECR, etc)

**¿Por qué?** Seguridad en capas - cada tipo de recurso en su propia subnet con reglas específicas.

### Kubernetes (EKS Module)

**¿Qué es?** Cluster de Kubernetes gestionado por AWS.

**Componentes:**
- **Control Plane**: API server, scheduler, controller manager (gestionado por AWS)
- **Node Groups**: Grupos de instancias EC2 que ejecutan los contenedores
  - General: Para microservicios normales
  - Compute: Para procesamiento intensivo (con Spot instances)
  - Stateful: Para apps con estado (bases de datos in-pod)
- **Add-ons**:
  - VPC CNI: Networking de pods
  - CoreDNS: DNS interno
  - kube-proxy: Reglas de red
  - EBS CSI Driver: Volúmenes persistentes

**¿Por qué?** Kubernetes permite desplegar, escalar y gestionar contenedores de forma declarativa.

### Bases de Datos (RDS Module)

**¿Qué es?** Bases de datos relacionales gestionadas.

**Configuración:**
- PostgreSQL 15.4
- Multi-AZ en producción (alta disponibilidad)
- Backups automáticos diarios
- Encriptación en reposo y en tránsito
- Read replicas (opcional)

**Bases de datos por microservicio:**
- `users_db`: Usuarios y autenticación
- `orders_db`: Pedidos y transacciones
- `products_db`: Catálogo de productos

**¿Por qué?** Cada microservicio tiene su propia BD (database-per-service pattern).

### Caché (ElastiCache Module)

**¿Qué es?** Redis en memoria para caché.

**Usos:**
- Sesiones de usuario
- Caché de consultas frecuentes
- Rate limiting
- Pub/Sub para eventos en tiempo real

**Configuración:**
- Redis 7.0
- Cluster mode con réplicas en producción
- Encriptación en reposo y tránsito

### Message Broker (MSK Module)

**¿Qué es?** Apache Kafka gestionado para streaming de eventos.

**Usos:**
- Event sourcing
- Comunicación asíncrona entre microservicios
- Procesamiento de streams
- Logs agregados

**Configuración:**
- 3 brokers en producción (replicación)
- Topics particionados
- Retención configurable
- Monitoreo con CloudWatch

### Colas (SQS Module)

**¿Qué es?** Colas de mensajes para procesamiento asíncrono.

**Colas implementadas:**
- `email_notifications`: Envío de emails
- `order_processing`: Procesamiento de pedidos
- `image_processing`: Redimensionado de imágenes

**Características:**
- Dead Letter Queues (DLQ) para mensajes fallidos
- Long polling para eficiencia
- Encriptación con KMS
- FIFO queues donde se requiere orden

### Registro de Imágenes (ECR Module)

**¿Qué es?** Registro privado de imágenes Docker.

**Repositorios:**
- `users-service`
- `orders-service`
- `products-service`
- `payments-service`
- `notifications-service`
- `api-gateway`

**Características:**
- Escaneo automático de vulnerabilidades
- Lifecycle policies (limpiar imágenes antiguas)
- Encriptación con KMS
- Replicación entre regiones (opcional)

### CI/CD (CodePipeline/CodeBuild Modules)

**¿Qué es?** Pipeline de integración y despliegue continuo.

**Flujo:**
1. **Source**: GitHub detecta cambios en rama
2. **Build**: CodeBuild construye imagen Docker
3. **Test**: Ejecuta pruebas unitarias e integración
4. **Scan**: Escanea vulnerabilidades
5. **Push**: Sube imagen a ECR
6. **Deploy**: Despliega a EKS
7. **Verify**: Health checks post-despliegue
8. **Notify**: SNS notifica resultado

**Características:**
- Aprobación manual en producción
- Rollback automático si falla
- Ambiente de staging para testing

### Almacenamiento (S3 Module)

**Buckets:**
- `assets`: Imágenes, archivos estáticos
- `backups`: Backups de bases de datos
- `application_logs`: Logs de aplicación
- `codepipeline-artifacts`: Artifacts de CI/CD

**Características:**
- Versionado habilitado
- Lifecycle policies (mover a Glacier)
- Encriptación por defecto
- CORS configurado para assets

### Seguridad (Security, WAF, Secrets Modules)

**Security Groups:**
- Control de tráfico a nivel de instancia
- Reglas específicas por tipo de recurso

**WAF (Web Application Firewall):**
- Protección contra SQL injection
- Protección contra XSS
- Rate limiting por IP
- Geo-blocking

**Secrets Manager:**
- Credenciales de BD
- API keys de terceros
- Rotación automática de secretos

**KMS (Key Management Service):**
- Claves de encriptación para RDS, S3, EBS
- Rotación automática de claves

### Monitoring (CloudWatch Module)

**Logs:**
- Logs de aplicación centralizados
- Logs de EKS cluster
- Logs de VPC Flow
- Logs de Lambda

**Métricas:**
- CPU, memoria, disco de instancias
- Latencia de APIs
- Errores 4xx/5xx
- Throughput de Kafka

**Alarmas:**
- CPU > 80% en EKS nodes
- Error rate > 5%
- Disk utilization > 85%
- Presupuesto mensual excedido

**Dashboards:**
- Overview de infraestructura
- Métricas por microservicio
- Health checks

## 📁 Estructura del Proyecto

```
.
├── main.tf                      # Orquestación principal
├── variables.tf                 # Variables globales
├── outputs.tf                   # Outputs principales
├── terraform.tfvars            # Valores por defecto (no commitear)
│
├── environments/                # Configuraciones por entorno
│   ├── dev.tfvars              # Desarrollo
│   ├── staging.tfvars          # Staging
│   └── prod.tfvars             # Producción
│
└── modules/                     # Módulos reutilizables
    ├── vpc/                    # Networking
    │   ├── main.tf
    │   ├── variables.tf
    │   └── outputs.tf
    │
    ├── eks/                    # Kubernetes
    │   ├── main.tf
    │   ├── variables.tf
    │   ├── outputs.tf
    │   └── user_data.sh
    │
    ├── rds/                    # Bases de datos
    ├── elasticache/            # Redis
    ├── msk/                    # Kafka
    ├── sqs/                    # Colas
    ├── sns/                    # Pub/Sub
    ├── s3/                     # Almacenamiento
    ├── ecr/                    # Registro Docker
    ├── codebuild/              # Build
    ├── codepipeline/           # CI/CD
    ├── security/               # Security Groups
    ├── waf/                    # Firewall
    ├── secrets/                # Secrets Manager
    ├── kms/                    # Encriptación
    ├── iam/                    # Roles y políticas
    ├── cloudwatch/             # Monitoring
    └── route53/                # DNS
```

## 🔐 Prerequisitos

### Software Requerido

```bash
# Terraform >= 1.0
terraform --version

# AWS CLI configurado
aws configure

# kubectl para interactuar con EKS
kubectl version --client

# Opcional: helm para instalar charts
helm version
```

### Configuración de AWS CLI

```bash
aws configure
# AWS Access Key ID: TU_ACCESS_KEY
# AWS Secret Access Key: TU_SECRET_KEY
# Default region: eu-west-1
# Default output format: json
```

### Permisos IAM Necesarios

Tu usuario/rol de AWS necesita permisos para crear:
- VPC, Subnets, Route Tables, NAT Gateways
- EKS clusters y Node Groups
- RDS instances
- ElastiCache clusters
- MSK clusters
- IAM roles y policies
- S3 buckets
- CloudWatch logs y alarmas
- ECR repositories
- CodeBuild projects
- CodePipeline pipelines

**Recomendación:** Usa el rol `AdministratorAccess` solo en desarrollo.

## 🚀 Guía de Uso

### 1. Inicializar Terraform

```bash
# Inicializar providers y módulos
terraform init

# Ver qué providers se instalaron
terraform version
```

### 2. Crear Backend para Estado

**Importante:** El estado de Terraform debe estar en S3 para trabajo en equipo.

```bash
# Crear bucket S3 para el estado
aws s3api create-bucket \
  --bucket mi-empresa-terraform-state \
  --region eu-west-1 \
  --create-bucket-configuration LocationConstraint=eu-west-1

# Habilitar versionado
aws s3api put-bucket-versioning \
  --bucket mi-empresa-terraform-state \
  --versioning-configuration Status=Enabled

# Habilitar encriptación
aws s3api put-bucket-encryption \
  --bucket mi-empresa-terraform-state \
  --server-side-encryption-configuration '{
    "Rules": [{
      "ApplyServerSideEncryptionByDefault": {
        "SSEAlgorithm": "AES256"
      }
    }]
  }'

# Crear tabla DynamoDB para lock
aws dynamodb create-table \
  --table-name terraform-state-lock \
  --attribute-definitions AttributeName=LockID,AttributeType=S \
  --key-schema AttributeName=LockID,KeyType=HASH \
  --billing-mode PAY_PER_REQUEST \
  --region eu-west-1
```

### 3. Planificar Cambios

```bash
# Para desarrollo
terraform plan -var-file=environments/dev.tfvars

# Para producción
terraform plan -var-file=environments/prod.tfvars
```

### 4. Aplicar Infraestructura

```bash
# DESARROLLO - cuidado, esto crea recursos reales con costos
terraform apply -var-file=environments/dev.tfvars

# PRODUCCIÓN - requiere confirmación explícita
terraform apply -var-file=environments/prod.tfvars
```

**Tiempo estimado:** 15-25 minutos (EKS cluster tarda ~10-15 minutos)

### 5. Configurar kubectl

```bash
# Obtener kubeconfig del cluster EKS
aws eks update-kubeconfig \
  --region eu-west-1 \
  --name microservices-dev

# Verificar conexión
kubectl get nodes
kubectl get pods --all-namespaces
```

### 6. Desplegar Microservicios

```bash
# Crear namespace
kubectl create namespace microservices

# Desplegar un microservicio (ejemplo)
kubectl apply -f k8s/users-service/ -n microservices

# Verificar despliegue
kubectl get deployments -n microservices
kubectl get services -n microservices
kubectl get pods -n microservices
```

### 7. Destruir Infraestructura

```bash
# CUIDADO: Esto elimina TODO
terraform destroy -var-file=environments/dev.tfvars
```

## 🌍 Entornos

### Development (dev)

**Propósito:** Desarrollo y pruebas rápidas

**Características:**
- Costos minimizados
- 1 NAT Gateway (no HA)
- Instancias pequeñas (t3.medium)
- 1 broker Kafka
- Backups mínimos (1 día)
- Sin WAF ni GuardDuty

**Comando:**
```bash
terraform apply -var-file=environments/dev.tfvars
```

### Staging

**Propósito:** Testing pre-producción

**Características:**
- Similar a producción pero más pequeño
- Multi-AZ para bases de datos
- 2 NAT Gateways
- Instancias medianas
- CI/CD con aprobación automática

### Production (prod)

**Propósito:** Ambiente de producción

**Características:**
- Alta disponibilidad (Multi-AZ)
- 3 NAT Gateways
- Instancias grandes con auto-scaling
- 3 brokers Kafka
- Backups de 30 días
- WAF, GuardDuty, Config habilitados
- CI/CD con aprobación manual
- Cross-region disaster recovery

**Comando:**
```bash
terraform apply -var-file=environments/prod.tfvars
```

## 🔒 Seguridad

### Capas de Seguridad

1. **Perimetral**
   - WAF: Protección contra ataques web
   - CloudFront: Caché y protección DDoS básica
   - Shield: Protección DDoS avanzada (opcional)

2. **Red**
   - Security Groups: Firewall a nivel de instancia
   - Network ACLs: Firewall a nivel de subnet
   - VPC Flow Logs: Auditoría de tráfico

3. **Aplicación**
   - IRSA: Roles IAM para pods de Kubernetes
   - Secrets Manager: Credenciales nunca en código
   - Parameter Store: Configuración centralizada

4. **Datos**
   - Encriptación en reposo (KMS)
   - Encriptación en tránsito (TLS)
   - Backups automáticos cifrados

### Mejores Prácticas Implementadas

✅ **Principio de mínimo privilegio**: Cada recurso tiene solo los permisos necesarios
✅ **Defensa en profundidad**: Múltiples capas de seguridad
✅ **Secretos nunca en código**: Uso de Secrets Manager
✅ **Encriptación por defecto**: Todos los datos cifrados
✅ **Auditoría completa**: CloudTrail + Config + Flow Logs
✅ **Segregación de red**: Subnets públicas/privadas/database
✅ **IMDSv2**: Metadatos de instancia seguros
✅ **MFA para operaciones críticas**: Recomendado para producción

### Checklist de Seguridad Pre-Producción

- [ ] Cambiar `allowed_admin_ips` de `0.0.0.0/0` a IPs específicas
- [ ] Rotar secretos en Secrets Manager
- [ ] Configurar MFA para usuarios IAM
- [ ] Habilitar GuardDuty
- [ ] Configurar AWS Config
- [ ] Revisar Security Groups (principio de mínimo acceso)
- [ ] Habilitar CloudTrail en todas las regiones
- [ ] Configurar SNS para alertas de seguridad
- [ ] Implementar backup y disaster recovery plan
- [ ] Escanear imágenes Docker en ECR

## 💰 Costos Estimados

### Desarrollo (~$200-300/mes)

- **EKS Control Plane**: $73/mes (cluster)
- **EC2 (2x t3.medium)**: ~$60/mes
- **RDS (1x db.t4g.medium)**: ~$30/mes
- **ElastiCache (1x cache.t4g.micro)**: ~$12/mes
- **MSK (1x kafka.t3.small)**: ~$80/mes
- **NAT Gateway**: ~$32/mes
- **Data Transfer**: ~$10/mes
- **Otros (S3, CloudWatch, ECR)**: ~$10/mes

### Producción (~$1,500-2,500/mes)

- **EKS Control Plane**: $73/mes
- **EC2 (6x t3.xlarge + Spot)**: ~$350/mes
- **RDS (2x db.r6g.large Multi-AZ)**: ~$500/mes
- **ElastiCache (cluster r6g.large)**: ~$250/mes
- **MSK (3x kafka.m5.large)**: ~$450/mes
- **NAT Gateways (3x)**: ~$96/mes
- **Data Transfer**: ~$100/mes
- **S3, CloudWatch, ECR**: ~$50/mes
- **WAF**: ~$20/mes
- **GuardDuty**: ~$30/mes
- **Backups (S3 + Snapshots)**: ~$100/mes

**Nota**: Los costos varían según uso real. Usa [AWS Calculator](https://calculator.aws/) para estimaciones precisas.

### Optimización de Costos

1. **Usar Spot Instances**: 70% descuento para cargas no críticas
2. **Reserved Instances**: 40-60% descuento para recursos predecibles
3. **Savings Plans**: Descuentos por compromiso de uso
4. **S3 Lifecycle Policies**: Mover datos antiguos a Glacier
5. **Right-sizing**: Ajustar tamaños de instancias según métricas
6. **Auto-scaling**: Escalar down fuera de horas pico
7. **Apagar dev/staging por la noche**: Scripts de automatización

## 🐛 Troubleshooting

### Error: "Error creating VPC: VpcLimitExceeded"

**Problema**: Has alcanzado el límite de VPCs en la región (default: 5).

**Solución:**
```bash
# Listar VPCs
aws ec2 describe-vpcs --region eu-west-1

# Eliminar VPCs no usadas
aws ec2 delete-vpc --vpc-id vpc-xxxxx

# O solicitar aumento de límite en AWS Support
```

### Error: "cluster is in FAILED state"

**Problema**: El cluster EKS falló al crearse.

**Solución:**
```bash
# Ver logs del cluster
aws eks describe-cluster --name microservices-dev --region eu-west-1

# Causas comunes:
# 1. Subnets en < 2 AZs
# 2. IAM role sin permisos
# 3. Security groups mal configurados

# Eliminar y recrear
terraform destroy -target=module.eks
terraform apply -var-file=environments/dev.tfvars
```

### Error: "Pods en estado Pending"

**Problema**: Pods no se programan en nodos.

**Diagnóstico:**
```bash
kubectl describe pod <pod-name> -n microservices

# Causas comunes:
# 1. Sin nodos suficientes
kubectl get nodes

# 2. Recursos insuficientes
kubectl top nodes

# 3. Taints sin tolerations
kubectl describe nodes | grep Taints

# 4. Node selector incorrecto
kubectl describe pod <pod-name> | grep Node-Selectors
```

### Error: "Can't connect to RDS"

**Problema**: Microservicios no pueden conectar a base de datos.

**Checklist:**
```bash
# 1. Verificar security groups
aws ec2 describe-security-groups --group-ids sg-xxxxx

# 2. Verificar que pods están en subnets privadas
kubectl get pods -o wide

# 3. Verificar DNS
kubectl run -it --rm debug --image=busybox --restart=Never -- nslookup mydb.xxxxx.eu-west-1.rds.amazonaws.com

# 4. Verificar conectividad
kubectl run -it --rm debug --image=postgres --restart=Never -- psql -h mydb.xxxxx.eu-west-1.rds.amazonaws.com -U admin -d postgres
```

### Error: "terraform state lock"

**Problema**: El estado de Terraform está bloqueado.

**Solución:**
```bash
# Ver quién tiene el lock
aws dynamodb get-item \
  --table-name terraform-state-lock \
  --key '{"LockID":{"S":"mi-empresa-terraform-state/microservices/terraform.tfstate"}}'

# Forzar unlock (SOLO si estás seguro que nadie más está trabajando)
terraform force-unlock <LOCK_ID>
```

### Error: "No space left on device" en nodos

**Problema**: Disco lleno en nodos de EKS.

**Solución:**
```bash
# SSH al nodo (via SSM)
aws ssm start-session --target <instance-id>

# Limpiar imágenes Docker no usadas
sudo docker system prune -a -f

# Ver uso de disco
df -h
du -sh /var/lib/docker/*

# Aumentar tamaño de disco en node group
terraform apply -var-file=environments/dev.tfvars
```

## 📚 Recursos Adicionales

### Documentación

- [Terraform AWS Provider](https://registry.terraform.io/providers/hashicorp/aws/latest/docs)
- [AWS EKS Best Practices](https://aws.github.io/aws-eks-best-practices/)
- [Kubernetes Documentation](https://kubernetes.io/docs/)
- [AWS Well-Architected Framework](https://aws.amazon.com/architecture/well-architected/)

### Herramientas Útiles

- [k9s](https://k9scli.io/): Terminal UI para Kubernetes
- [Lens](https://k8slens.dev/): IDE para Kubernetes
- [terraform-docs](https://terraform-docs.io/): Generar documentación
- [tfsec](https://github.com/aquasecurity/tfsec): Security scanner para Terraform
- [checkov](https://www.checkov.io/): Policy-as-code scanner

### Comandos Útiles

```bash
# Terraform
terraform fmt -recursive          # Formatear código
terraform validate                # Validar sintaxis
terraform graph | dot -Tpng > graph.png  # Visualizar dependencias

# kubectl
kubectl config get-contexts       # Ver contextos
kubectl config use-context <ctx>  # Cambiar contexto
kubectl get all --all-namespaces  # Ver todos los recursos
kubectl logs -f <pod-name>        # Ver logs en tiempo real

# AWS CLI
aws eks list-clusters             # Listar clusters
aws ecr list-images --repository-name users-service  # Listar imágenes
aws rds describe-db-instances     # Listar RDS
```

## 🤝 Contribuir

1. Fork el repositorio
2. Crea una rama: `git checkout -b feature/nueva-funcionalidad`
3. Commit cambios: `git commit -am 'Añadir nueva funcionalidad'`
4. Push: `git push origin feature/nueva-funcionalidad`
5. Crea un Pull Request

## 📄 Licencia

MIT License - ver archivo LICENSE para detalles.

## ✍️ Autor

Tu nombre / equipo de plataforma

## 🙏 Agradecimientos

- AWS por la documentación excelente
- Comunidad de Terraform
- Comunidad de Kubernetes
