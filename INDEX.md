# Proyecto Terraform - Arquitectura de Microservicios en AWS

## 📦 Estructura del Proyecto

```
terraform-microservices/
│
├── 📄 main.tf                          # Archivo principal - orquesta todos los módulos
├── 📄 variables.tf                     # Definición de variables globales
├── 📄 README.md                        # Documentación completa del proyecto
├── 📄 BEST-PRACTICES.md               # Mejores prácticas y consejos
├── 📄 Makefile                         # Comandos útiles para operaciones comunes
├── 📄 buildspec.yml                    # Configuración de CodeBuild (CI/CD)
├── 📄 k8s-example-deployment.yaml     # Ejemplo completo de deployment en Kubernetes
│
├── 📁 environments/                    # Configuraciones por entorno
│   ├── dev.tfvars                     # Configuración de desarrollo
│   └── prod.tfvars                    # Configuración de producción
│
└── 📁 modules/                         # Módulos reutilizables
    ├── vpc/                           # Networking (VPC, subnets, NAT, etc)
    │   ├── main.tf
    │   ├── variables.tf
    │   └── outputs.tf
    │
    ├── eks/                           # Kubernetes cluster
    │   ├── main.tf
    │   ├── variables.tf
    │   ├── outputs.tf
    │   └── user_data.sh
    │
    ├── rds/                           # Bases de datos PostgreSQL
    ├── elasticache/                   # Redis para caché
    ├── msk/                           # Apache Kafka
    ├── sqs/                           # Colas de mensajes
    ├── sns/                           # Sistema de notificaciones
    ├── s3/                            # Almacenamiento de objetos
    ├── ecr/                           # Registro de imágenes Docker
    ├── codebuild/                     # Build de aplicaciones
    ├── codepipeline/                  # Pipelines de CI/CD
    ├── security/                      # Security Groups
    ├── waf/                           # Web Application Firewall
    ├── secrets/                       # Gestión de secretos
    ├── kms/                           # Claves de encriptación
    ├── iam/                           # Roles y políticas
    ├── cloudwatch/                    # Logs y métricas
    └── route53/                       # DNS
```

## 🚀 Inicio Rápido

### 1. Leer la Documentación

Empieza leyendo estos archivos en orden:

1. **README.md** - Documentación completa de la arquitectura
2. **BEST-PRACTICES.md** - Mejores prácticas y consejos
3. **environments/dev.tfvars** - Configuración de ejemplo

### 2. Requisitos Previos

```bash
# Instalar Terraform
terraform --version  # >= 1.0

# Configurar AWS CLI
aws configure

# Verificar acceso
aws sts get-caller-identity
```

### 3. Crear Backend

```bash
# Usar el Makefile
make setup-backend
```

### 4. Desplegar Desarrollo

```bash
# Inicializar
terraform init

# Planificar
make plan ENV=dev

# Aplicar
make apply ENV=dev
```

### 5. Ver Resultados

```bash
# Listar recursos creados
make state-list

# Ver outputs
make output
```

## 📚 Componentes Principales

### Networking (VPC)
- VPC con CIDR 10.0.0.0/16
- Subnets públicas, privadas y de base de datos
- NAT Gateways para salida a internet
- VPC Endpoints para servicios AWS

### Kubernetes (EKS)
- Cluster EKS gestionado
- Node groups con auto-scaling
- Add-ons: CNI, CoreDNS, kube-proxy, EBS CSI
- IRSA para permisos AWS

### Bases de Datos
- RDS PostgreSQL con Multi-AZ
- ElastiCache Redis para caché
- Backups automáticos

### Mensajería
- MSK (Kafka) para event streaming
- SQS para colas
- SNS para pub/sub

### CI/CD
- CodeBuild para builds
- CodePipeline para deployments
- ECR para imágenes Docker

### Seguridad
- WAF para protección web
- Secrets Manager para credenciales
- KMS para encriptación
- Security Groups configurados

### Monitoreo
- CloudWatch Logs
- CloudWatch Metrics
- Alarmas configuradas
- Container Insights

## 💡 Casos de Uso

### Desarrollo
```bash
make plan ENV=dev
make apply ENV=dev
```
- Costos minimizados
- Configuración simplificada
- Ideal para pruebas

### Producción
```bash
make plan ENV=prod
make apply ENV=prod
```
- Alta disponibilidad
- Multi-AZ
- Backups extensos
- Seguridad completa

## 🎯 Próximos Pasos

1. **Personalizar Variables**
   - Edita `environments/*.tfvars`
   - Ajusta según tus necesidades

2. **Crear Módulos Faltantes**
   - Los módulos en `main.tf` que referencian carpetas no creadas
   - Sigue la estructura de VPC y EKS

3. **Configurar CI/CD**
   - Conecta con tu repositorio GitHub
   - Configura webhooks

4. **Desplegar Microservicios**
   - Usa `k8s-example-deployment.yaml` como plantilla
   - Adapta para tus servicios

5. **Monitorear y Optimizar**
   - Revisa métricas en CloudWatch
   - Ajusta recursos según uso real

## 📖 Archivos Clave para Aprender

### Para entender la arquitectura:
1. `README.md` - Arquitectura completa explicada
2. `main.tf` - Cómo se conectan todos los módulos
3. `modules/vpc/main.tf` - Networking detallado
4. `modules/eks/main.tf` - Kubernetes en profundidad

### Para aprender Kubernetes:
1. `k8s-example-deployment.yaml` - Deployment completo comentado
2. `modules/eks/main.tf` - Configuración del cluster

### Para aprender CI/CD:
1. `buildspec.yml` - Build pipeline explicado
2. `Makefile` - Comandos útiles

### Para mejores prácticas:
1. `BEST-PRACTICES.md` - Guía completa de mejores prácticas

## ⚙️ Comandos Útiles (Makefile)

```bash
make help                    # Ver todos los comandos disponibles
make init                    # Inicializar Terraform
make plan ENV=dev           # Ver cambios antes de aplicar
make apply ENV=dev          # Aplicar cambios
make destroy ENV=dev        # Destruir infraestructura
make kubeconfig             # Actualizar kubeconfig de EKS
make k8s-nodes              # Ver nodos de Kubernetes
make ecr-login              # Login a ECR
make cost                   # Estimar costos
make tfsec                  # Escanear seguridad
```

## 🔧 Troubleshooting

### Error común 1: VPC Limit Exceeded
```bash
# Listar VPCs existentes
aws ec2 describe-vpcs

# Eliminar VPCs no usadas o solicitar aumento de límite
```

### Error común 2: Pods Pending
```bash
# Ver eventos
kubectl describe pod <pod-name>

# Verificar nodos
kubectl get nodes
kubectl top nodes
```

### Error común 3: Cannot connect to RDS
```bash
# Verificar security groups
# Verificar que pods están en subnets privadas
# Usar el comando de troubleshooting del Makefile
make troubleshoot-pod POD=nombre-del-pod
```

## 💰 Estimación de Costos

### Desarrollo: ~$200-300/mes
- EKS: $73
- EC2: $60
- RDS: $30
- Otros: $50

### Producción: ~$1,500-2,500/mes
- EKS: $73
- EC2: $350
- RDS: $500
- ElastiCache: $250
- MSK: $450
- Otros: $200

## 🛡️ Seguridad

### Antes de ir a producción:
- [ ] Cambiar `allowed_admin_ips` en variables
- [ ] Rotar secretos en Secrets Manager
- [ ] Habilitar MFA en AWS
- [ ] Revisar Security Groups
- [ ] Habilitar GuardDuty
- [ ] Configurar WAF
- [ ] Escanear con tfsec y checkov

## 📝 Licencia

MIT License - ver archivo LICENSE

## 🤝 Contribuciones

Las contribuciones son bienvenidas! Por favor:
1. Fork el proyecto
2. Crea una rama para tu feature
3. Commit tus cambios
4. Push a la rama
5. Abre un Pull Request

## 📧 Contacto

Para preguntas o soporte, abre un issue en GitHub.

---

## 🎓 Recursos de Aprendizaje

### AWS
- [AWS Well-Architected Framework](https://aws.amazon.com/architecture/well-architected/)
- [EKS Best Practices](https://aws.github.io/aws-eks-best-practices/)

### Terraform
- [Terraform Registry](https://registry.terraform.io/)
- [HashiCorp Learn](https://learn.hashicorp.com/terraform)

### Kubernetes
- [Kubernetes Documentation](https://kubernetes.io/docs/)
- [CNCF Landscape](https://landscape.cncf.io/)

---

**¡Importante!** Este proyecto es educativo y debe personalizarse para producción. 
No uses contraseñas por defecto, revisa costos, y adapta a tus necesidades específicas.

**Happy coding! 🚀**
