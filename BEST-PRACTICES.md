# Mejores Prácticas y Consejos para Arquitectura de Microservicios en AWS

## 📚 Índice
1. [Terraform Best Practices](#terraform-best-practices)
2. [Kubernetes Best Practices](#kubernetes-best-practices)
3. [Seguridad](#seguridad)
4. [Monitoreo y Observabilidad](#monitoreo-y-observabilidad)
5. [CI/CD](#cicd)
6. [Networking](#networking)
7. [Bases de Datos](#bases-de-datos)
8. [Costos y Optimización](#costos-y-optimización)
9. [Disaster Recovery](#disaster-recovery)
10. [Checklist de Producción](#checklist-de-producción)

---

## Terraform Best Practices

### 1. Estructura de Código

```hcl
# ✅ BIEN - Recursos agrupados lógicamente
resource "aws_vpc" "main" {
  cidr_block = var.vpc_cidr
  
  tags = merge(
    var.common_tags,
    {
      Name = "${var.project_name}-vpc"
    }
  )
}

# ❌ MAL - Todo en un solo archivo main.tf gigante
# Dividir en módulos reutilizables
```

**Recomendaciones:**
- Usar módulos para componentes reutilizables
- Un módulo = una responsabilidad (VPC, EKS, RDS, etc)
- Variables en `variables.tf`, outputs en `outputs.tf`
- Datos sensibles en Secrets Manager/Parameter Store

### 2. State Management

```bash
# ✅ BIEN - State remoto en S3 con locking
terraform {
  backend "s3" {
    bucket         = "terraform-state"
    key            = "prod/terraform.tfstate"
    region         = "eu-west-1"
    encrypt        = true
    dynamodb_table = "terraform-lock"
  }
}

# ❌ MAL - State local (no colaborativo, sin backup)
```

**Recomendaciones:**
- SIEMPRE usar backend remoto en equipo
- Habilitar versionado en bucket S3
- Usar workspaces para múltiples entornos (alternativa)
- Hacer backups regulares del state

### 3. Variables y Outputs

```hcl
# ✅ BIEN - Variables documentadas con validación
variable "environment" {
  description = "Environment name (dev, staging, prod)"
  type        = string
  
  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "Environment must be dev, staging, or prod."
  }
}

# ✅ BIEN - Outputs útiles
output "vpc_id" {
  description = "The ID of the VPC"
  value       = aws_vpc.main.id
}

# ❌ MAL - Sin descripción ni validación
variable "env" {
  type = string
}
```

### 4. Naming Conventions

```hcl
# ✅ BIEN - Nombres descriptivos y consistentes
resource "aws_instance" "web_server" {
  # ...
  tags = {
    Name = "${var.project_name}-${var.environment}-web-server"
  }
}

# ❌ MAL - Nombres genéricos
resource "aws_instance" "server1" {
  # ...
}
```

**Convención recomendada:**
- Recursos: `{proyecto}-{entorno}-{tipo}-{nombre}`
- Ejemplo: `myapp-prod-eks-cluster`

### 5. DRY (Don't Repeat Yourself)

```hcl
# ✅ BIEN - Usar locals para valores repetidos
locals {
  common_tags = {
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "Terraform"
  }
}

resource "aws_vpc" "main" {
  # ...
  tags = local.common_tags
}

# ❌ MAL - Repetir tags en cada recurso
resource "aws_vpc" "main" {
  tags = {
    Project     = "myapp"
    Environment = "prod"
    ManagedBy   = "Terraform"
  }
}
```

---

## Kubernetes Best Practices

### 1. Resource Limits

```yaml
# ✅ BIEN - SIEMPRE definir requests y limits
resources:
  requests:
    cpu: 250m
    memory: 512Mi
  limits:
    cpu: 1000m
    memory: 1Gi

# ❌ MAL - Sin límites (puede consumir todos los recursos del nodo)
# resources: {}
```

**Regla de oro:**
- **Requests**: Lo mínimo que necesita (garantizado)
- **Limits**: Lo máximo que puede usar (evita noisy neighbors)

### 2. Health Checks

```yaml
# ✅ BIEN - Los 3 tipos de probes
livenessProbe:   # ¿Está vivo? Si no, reiniciar
  httpGet:
    path: /health/live
    port: 8080
  initialDelaySeconds: 30
  periodSeconds: 10

readinessProbe:  # ¿Está listo? Si no, sacar del Service
  httpGet:
    path: /health/ready
    port: 8080
  initialDelaySeconds: 5
  periodSeconds: 5

startupProbe:    # ¿Arrancó? Para apps lentas
  httpGet:
    path: /health/startup
    port: 8080
  failureThreshold: 30
  periodSeconds: 10
```

**Diferencias clave:**
- **Liveness**: Detecta apps colgadas (reinicia)
- **Readiness**: Detecta apps sobrecargadas (saca del Service temporalmente)
- **Startup**: Da tiempo a apps lentas en arrancar

### 3. Security Context

```yaml
# ✅ BIEN - Ejecutar como usuario no-root
securityContext:
  runAsNonRoot: true
  runAsUser: 1000
  readOnlyRootFilesystem: true
  allowPrivilegeEscalation: false
  capabilities:
    drop:
      - ALL

# ❌ MAL - Root con filesystem escribible
# securityContext: {}
```

### 4. ConfigMaps vs Secrets

```yaml
# ✅ BIEN - Configuración en ConfigMap
apiVersion: v1
kind: ConfigMap
data:
  DB_HOST: "postgres.example.com"
  LOG_LEVEL: "info"

# ✅ BIEN - Credenciales en Secret
apiVersion: v1
kind: Secret
stringData:
  DB_PASSWORD: "super-secret"

# ❌ MAL - Credenciales en ConfigMap
```

### 5. Labels y Selectors

```yaml
# ✅ BIEN - Labels descriptivos y consistentes
metadata:
  labels:
    app: users-service
    version: v1.2.0
    environment: production
    tier: backend
    component: api

# ❌ MAL - Solo app name
metadata:
  labels:
    app: users
```

**Labels útiles:**
- `app`: Nombre de la aplicación
- `version`: Versión del código
- `environment`: dev/staging/prod
- `tier`: frontend/backend/database
- `component`: api/worker/cache

---

## Seguridad

### 1. Principio de Mínimo Privilegio

```hcl
# ✅ BIEN - Política específica
resource "aws_iam_role_policy" "specific" {
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "s3:GetObject",
        "s3:PutObject"
      ]
      Resource = "arn:aws:s3:::my-bucket/app-data/*"
    }]
  })
}

# ❌ MAL - Permisos amplios
# Action = "s3:*"
# Resource = "*"
```

### 2. Encriptación

**Siempre encriptar:**
- ✅ RDS: Encryption at rest con KMS
- ✅ S3: Default encryption habilitado
- ✅ EBS: Encrypted volumes
- ✅ ElastiCache: Encryption in transit y at rest
- ✅ Secrets Manager: Todo encriptado por defecto
- ✅ MSK: Encryption in transit (TLS)

### 3. Network Segmentation

```
Internet
    ↓
[Public Subnet]  ← Load Balancers, NAT Gateways
    ↓
[Private Subnet] ← Microservicios, workers
    ↓
[Database Subnet] ← RDS, ElastiCache (sin internet)
```

**Reglas:**
- Public subnet: Solo ALB/NLB y NAT
- Private subnet: Aplicaciones
- Database subnet: NUNCA acceso directo a internet

### 4. Secrets Management

```bash
# ✅ BIEN - Secrets en AWS Secrets Manager
aws secretsmanager create-secret \
  --name prod/db/password \
  --secret-string "super-secret"

# Usar en aplicación via IAM role (IRSA)

# ❌ MAL - Hardcoded en código
DB_PASSWORD="super-secret"  # en .env commiteado

# ❌ MAL - En variables de entorno de Dockerfile
ENV DB_PASSWORD=secret
```

### 5. Security Scanning

```bash
# Escanear Terraform
tfsec .
checkov -d .

# Escanear imágenes Docker
trivy image myapp:latest

# Escanear dependencias
npm audit
snyk test
```

---

## Monitoreo y Observabilidad

### 1. Los 3 Pilares

**Logs:**
```yaml
# Centralizar logs en CloudWatch
- FluentBit/Fluentd recolecta logs de pods
- Envía a CloudWatch Logs
- Alerta en patrones de error
```

**Métricas:**
```yaml
# Prometheus + CloudWatch
- Prometheus scrape métricas de /metrics
- CloudWatch Container Insights para infraestructura
- Grafana para visualización
```

**Traces:**
```yaml
# Distributed tracing
- AWS X-Ray o Jaeger
- Instrumentar aplicación con SDK
- Ver latencia end-to-end de requests
```

### 2. Golden Signals

Monitorear en cada microservicio:

1. **Latency**: Tiempo de respuesta
2. **Traffic**: Requests por segundo
3. **Errors**: Tasa de errores
4. **Saturation**: Uso de recursos (CPU, memoria, disco)

### 3. Alarmas Críticas

```hcl
# CPU alto
resource "aws_cloudwatch_metric_alarm" "high_cpu" {
  alarm_name          = "high-cpu"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "CPUUtilization"
  threshold           = 80
  
  alarm_actions = [aws_sns_topic.alerts.arn]
}

# Error rate alto
resource "aws_cloudwatch_metric_alarm" "high_errors" {
  alarm_name          = "high-error-rate"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  metric_name         = "5XXError"
  threshold           = 10
  
  alarm_actions = [aws_sns_topic.alerts.arn]
}
```

### 4. Dashboards

**Dashboard de infraestructura:**
- Uso de CPU/memoria por nodo
- Network in/out
- Disk usage
- Pod count por namespace

**Dashboard por microservicio:**
- Request rate
- Error rate
- Latency (p50, p95, p99)
- Active connections

---

## CI/CD

### 1. Pipeline Stages

```
Source → Build → Test → Scan → Deploy → Verify
```

**Stages detallados:**
1. **Source**: Git push trigger
2. **Build**: Construir imagen Docker
3. **Test**: Unit + integration tests
4. **Scan**: Vulnerability scanning (Trivy, Snyk)
5. **Deploy**: Push a ECR + update EKS
6. **Verify**: Health checks, smoke tests

### 2. Testing Strategy

```
Pirámide de Testing:
       ┌─────┐
       │ E2E │  ← Pocos, lentos, costosos
       ├─────┤
       │ Int │  ← Algunos, medianos
       ├─────┤
       │Unit │  ← Muchos, rápidos, baratos
       └─────┘
```

**Distribución recomendada:**
- 70% Unit tests
- 20% Integration tests
- 10% End-to-end tests

### 3. GitOps

```bash
# Opción 1: ArgoCD
# Sincroniza Git → Kubernetes automáticamente

# Opción 2: FluxCD
# Similar a ArgoCD

# Ventajas:
# - Git como single source of truth
# - Rollback fácil (git revert)
# - Auditoría completa (git log)
```

### 4. Blue-Green Deployments

```yaml
# Mantener 2 versiones simultáneas
# Cambiar tráfico gradualmente

apiVersion: networking.k8s.io/v1
kind: Service
spec:
  selector:
    app: myapp
    version: blue  # Cambiar a green cuando esté listo
```

### 5. Canary Releases

```yaml
# Enviar % pequeño de tráfico a nueva versión
# Monitorear métricas
# Si OK, aumentar % gradualmente

# Usando Istio o AWS App Mesh
```

---

## Networking

### 1. VPC Design

```
VPC: 10.0.0.0/16 (65,536 IPs)

Public Subnets:  10.0.1.0/24 - 10.0.3.0/24   (256 IPs cada una)
Private Subnets: 10.0.11.0/24 - 10.0.13.0/24
DB Subnets:      10.0.21.0/24 - 10.0.23.0/24
```

**Reglas:**
- Reservar espacio para crecimiento
- Una subnet por AZ para HA
- Subnets de DB completamente aisladas

### 2. Service Mesh

**Istio/App Mesh beneficios:**
- Traffic management (canary, A/B testing)
- Security (mTLS automático)
- Observability (métricas, traces)
- Resiliency (circuit breakers, retries)

```bash
# Instalar Istio
istioctl install --set profile=production

# Habilitar en namespace
kubectl label namespace microservices istio-injection=enabled
```

### 3. DNS

```
Interno (Route53 Private Zone):
users-service.microservices.svc.cluster.local

Externo (Route53 Public Zone):
api.miempresa.com → ALB
```

---

## Bases de Datos

### 1. Database per Service

```
✅ BIEN:
users-service → users_db
orders-service → orders_db
products-service → products_db

❌ MAL:
Todos los servicios → shared_db
```

**Por qué?**
- Independencia de despliegues
- Escalado independiente
- Tecnologías diferentes por servicio
- Fallo aislado

### 2. Backup Strategy

```hcl
# RDS automated backups
resource "aws_db_instance" "main" {
  backup_retention_period = 30  # 30 días
  backup_window          = "03:00-04:00"
  
  # Snapshots manuales adicionales
  skip_final_snapshot = false
  final_snapshot_identifier = "final-snapshot-${timestamp()}"
}
```

**Estrategia 3-2-1:**
- 3 copias de datos
- 2 tipos de media diferentes
- 1 copia off-site

### 3. Read Replicas

```hcl
# Read replica para queries pesadas
resource "aws_db_instance" "read_replica" {
  replicate_source_db = aws_db_instance.main.identifier
  instance_class      = "db.t4g.medium"
}
```

**Usar para:**
- Reportes
- Analytics
- Búsquedas complejas
- Reducir carga en master

### 4. Connection Pooling

```javascript
// ✅ BIEN - Connection pool
const pool = new Pool({
  max: 20,
  min: 5,
  idleTimeoutMillis: 30000
});

// ❌ MAL - Nueva conexión por request
app.get('/users', async (req, res) => {
  const client = new Client();
  await client.connect();
  // ...
});
```

---

## Costos y Optimización

### 1. Reserved Instances / Savings Plans

```
Cargas predecibles (producción):
- Reserved Instances: 40-60% ahorro
- Savings Plans: 30-50% ahorro flexible

Cargas variables:
- On-Demand: Sin compromiso
- Spot: Hasta 90% ahorro (para workloads tolerantes a interrupciones)
```

### 2. Right-Sizing

```bash
# Monitorear uso real
kubectl top nodes
kubectl top pods -n microservices

# Ajustar recursos basado en uso real
# Si CPU max = 30%, reducir limits
```

### 3. Auto-Scaling

```yaml
# HPA para pods
# Cluster Autoscaler para nodos

# Escalar DOWN fuera de horas
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
spec:
  minReplicas: 2   # Horas pico
  maxReplicas: 20
  
  # En horario nocturno: minReplicas: 1
```

### 4. S3 Lifecycle Policies

```hcl
resource "aws_s3_bucket_lifecycle_configuration" "logs" {
  rule {
    id     = "archive-old-logs"
    status = "Enabled"
    
    transition {
      days          = 90
      storage_class = "GLACIER"
    }
    
    expiration {
      days = 365
    }
  }
}
```

### 5. Cleanup

```bash
# Eliminar recursos no usados
- AMIs antiguas
- Snapshots viejos
- Imágenes Docker en ECR
- Volúmenes EBS detached
- Elastic IPs no asignadas
- Load Balancers idle
```

---

## Disaster Recovery

### 1. RTO y RPO

**RTO (Recovery Time Objective):**
- Cuánto tiempo podemos estar down?
- Producción crítica: < 1 hora
- Producción normal: < 4 horas

**RPO (Recovery Point Objective):**
- Cuántos datos podemos perder?
- Crítico: < 5 minutos
- Normal: < 1 hora

### 2. Multi-Region Strategy

```
Primary: eu-west-1
Secondary: us-east-1

Datos:
- RDS snapshots → S3 → Cross-region replication
- S3 → Cross-region replication automática

Aplicación:
- Terraform modules reutilizables
- Same code, different region
```

### 3. Backup Automation

```bash
# Script diario de backups
#!/bin/bash

# RDS snapshots
aws rds create-db-snapshot \
  --db-instance-identifier mydb \
  --db-snapshot-identifier mydb-$(date +%Y%m%d)

# EBS snapshots
aws ec2 create-snapshot \
  --volume-id vol-xxxxx \
  --description "Daily backup $(date +%Y%m%d)"

# S3 sync a backup bucket
aws s3 sync s3://production-data s3://backup-data
```

### 4. Restore Testing

```bash
# Probar restore MENSUALMENTE
# No confiar en backups no probados

1. Crear DB desde snapshot
2. Verificar integridad de datos
3. Ejecutar queries de test
4. Documentar proceso
5. Medir tiempo de restore
```

---

## Checklist de Producción

### Pre-Launch

**Infraestructura:**
- [ ] VPC con subnets en múltiples AZs
- [ ] NAT Gateways redundantes (multi-AZ)
- [ ] VPC Flow Logs habilitados
- [ ] Security Groups restrictivos (mínimo privilegio)
- [ ] Network ACLs configurados

**EKS:**
- [ ] Cluster en versión estable (no beta)
- [ ] Node groups en múltiples AZs
- [ ] Cluster Autoscaler instalado
- [ ] Metrics Server instalado
- [ ] AWS Load Balancer Controller instalado
- [ ] Pod Security Standards aplicados
- [ ] Network Policies configuradas

**Bases de Datos:**
- [ ] Multi-AZ habilitado en producción
- [ ] Backups automáticos (mínimo 7 días)
- [ ] Encryption at rest habilitado
- [ ] Encryption in transit (SSL/TLS)
- [ ] Credenciales en Secrets Manager
- [ ] Read replicas para cargas de lectura

**Seguridad:**
- [ ] WAF configurado y activo
- [ ] GuardDuty habilitado
- [ ] CloudTrail en todas las regiones
- [ ] Config rules configuradas
- [ ] Secrets rotation habilitada
- [ ] IMDSv2 obligatorio
- [ ] KMS keys rotando automáticamente

**Monitoreo:**
- [ ] CloudWatch alarmas críticas
- [ ] SNS topics para alertas
- [ ] Container Insights habilitado
- [ ] Dashboards creados
- [ ] Logs centralizados
- [ ] Retention policies configuradas

**CI/CD:**
- [ ] Pipeline configurado
- [ ] Tests automatizados
- [ ] Security scanning en pipeline
- [ ] Aprobación manual para prod
- [ ] Rollback automático en fallos
- [ ] Notificaciones configuradas

**Disaster Recovery:**
- [ ] Backups automatizados
- [ ] Restore testing mensual
- [ ] Cross-region replication (si aplica)
- [ ] Runbook de DR documentado
- [ ] RTO/RPO definidos

**Documentación:**
- [ ] README completo
- [ ] Runbooks operacionales
- [ ] Diagramas de arquitectura
- [ ] Procedimientos de emergencia
- [ ] Contactos de escalamiento

### Post-Launch

**Día 1:**
- [ ] Monitorear dashboards constantemente
- [ ] Verificar que alarmas funcionen
- [ ] Revisar logs de errores
- [ ] Confirmar backups ejecutándose

**Semana 1:**
- [ ] Revisar métricas de rendimiento
- [ ] Optimizar recursos si necesario
- [ ] Documentar incidentes
- [ ] Ajustar alarmas (reducir false positives)

**Mes 1:**
- [ ] Revisar costos reales vs estimados
- [ ] Right-sizing de recursos
- [ ] Evaluar oportunidades de ahorro
- [ ] Ejecutar DR drill
- [ ] Revisar SLAs/SLOs

**Trimestral:**
- [ ] Security audit
- [ ] Actualizar dependencias
- [ ] Revisar y actualizar documentación
- [ ] Disaster recovery testing
- [ ] Cost optimization review

---

## Recursos Adicionales

### Herramientas Recomendadas

**Desarrollo:**
- k9s: Terminal UI para Kubernetes
- Lens: Kubernetes IDE
- kubectl plugins (ctx, ns, tree)

**CI/CD:**
- ArgoCD: GitOps
- Tekton: Kubernetes-native CI/CD
- GitHub Actions: CI/CD simple

**Monitoreo:**
- Prometheus: Métricas
- Grafana: Visualización
- Loki: Log aggregation
- Jaeger: Distributed tracing

**Seguridad:**
- tfsec: Terraform security scanner
- Trivy: Container vulnerability scanner
- Falco: Runtime security
- OPA/Gatekeeper: Policy enforcement

**Costos:**
- Infracost: Terraform cost estimation
- Kubecost: Kubernetes cost monitoring

### Learning Resources

**AWS:**
- AWS Well-Architected Framework
- AWS EKS Best Practices Guide
- AWS Solutions Library

**Kubernetes:**
- Kubernetes.io documentation
- CNCF Landscape
- Kubernetes The Hard Way

**Terraform:**
- Terraform Registry
- HashiCorp Learn
- Terraform Best Practices

### Comunidades

- AWS Community Builders
- CNCF Slack
- Kubernetes Slack
- Reddit: r/kubernetes, r/aws, r/terraform

---

## Conclusión

Esta arquitectura es un punto de partida sólido para microservicios en producción. Personaliza según tus necesidades:

**Para startups:**
- Empieza simple (dev configuration)
- Escala según necesidad
- Monitorea costos de cerca

**Para empresas:**
- Implementa todas las capas de seguridad
- Multi-region desde día 1
- Compliance y auditoría

**Recuerda:**
- La arquitectura evoluciona
- Documenta cambios
- Automatiza todo lo posible
- Monitorea constantemente
- Aprende de incidentes

¡Buena suerte con tu infraestructura! 🚀
