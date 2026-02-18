# Makefile para operaciones comunes de Terraform y Kubernetes
# Uso: make <comando>

# Variables
PROJECT_NAME := microservices
AWS_REGION := eu-west-1
ENV ?= dev
TF_VAR_FILE := environments/$(ENV).tfvars

# Colores para output
RED := \033[0;31m
GREEN := \033[0;32m
YELLOW := \033[0;33m
NC := \033[0m # No Color

.PHONY: help
help: ## Mostrar esta ayuda
	@echo "$(GREEN)Comandos disponibles:$(NC)"
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | sort | awk 'BEGIN {FS = ":.*?## "}; {printf "  $(YELLOW)%-20s$(NC) %s\n", $$1, $$2}'

# =============================================================================
# TERRAFORM - COMANDOS BÁSICOS
# =============================================================================

.PHONY: init
init: ## Inicializar Terraform
	@echo "$(GREEN)Inicializando Terraform...$(NC)"
	terraform init

.PHONY: validate
validate: ## Validar configuración de Terraform
	@echo "$(GREEN)Validando configuración...$(NC)"
	terraform validate
	terraform fmt -check -recursive

.PHONY: format
format: ## Formatear archivos de Terraform
	@echo "$(GREEN)Formateando archivos...$(NC)"
	terraform fmt -recursive

.PHONY: plan
plan: ## Ver plan de cambios (usar ENV=prod para producción)
	@echo "$(GREEN)Generando plan para entorno: $(ENV)$(NC)"
	terraform plan -var-file=$(TF_VAR_FILE) -out=tfplan-$(ENV)

.PHONY: apply
apply: ## Aplicar cambios (usar ENV=prod para producción)
	@echo "$(YELLOW)¿Estás seguro de aplicar cambios en $(ENV)? [y/N]$(NC)" && read ans && [ $${ans:-N} = y ]
	@echo "$(GREEN)Aplicando cambios en $(ENV)...$(NC)"
	terraform apply -var-file=$(TF_VAR_FILE)

.PHONY: destroy
destroy: ## Destruir infraestructura (CUIDADO!)
	@echo "$(RED)⚠️  ADVERTENCIA: Esto eliminará TODA la infraestructura de $(ENV)!$(NC)"
	@echo "$(RED)Escribe 'DESTROY' para confirmar:$(NC)" && read ans && [ $$ans = DESTROY ]
	terraform destroy -var-file=$(TF_VAR_FILE)

.PHONY: output
output: ## Mostrar outputs de Terraform
	@terraform output

# =============================================================================
# TERRAFORM - OPERACIONES ESPECÍFICAS
# =============================================================================

.PHONY: plan-target
plan-target: ## Plan solo para un recurso (use TARGET=module.vpc)
	@echo "$(GREEN)Plan para: $(TARGET)$(NC)"
	terraform plan -var-file=$(TF_VAR_FILE) -target=$(TARGET)

.PHONY: apply-target
apply-target: ## Apply solo para un recurso (use TARGET=module.vpc)
	@echo "$(YELLOW)Aplicando solo: $(TARGET)$(NC)"
	terraform apply -var-file=$(TF_VAR_FILE) -target=$(TARGET)

.PHONY: refresh
refresh: ## Refrescar estado de Terraform
	@echo "$(GREEN)Refrescando estado...$(NC)"
	terraform refresh -var-file=$(TF_VAR_FILE)

.PHONY: import
import: ## Importar recurso existente (use RESOURCE=module.vpc.aws_vpc.main RESOURCE_ID=vpc-xxxxx)
	@echo "$(GREEN)Importando: $(RESOURCE) = $(RESOURCE_ID)$(NC)"
	terraform import -var-file=$(TF_VAR_FILE) $(RESOURCE) $(RESOURCE_ID)

.PHONY: state-list
state-list: ## Listar recursos en el estado
	@terraform state list

.PHONY: graph
graph: ## Generar grafo de dependencias
	@echo "$(GREEN)Generando grafo...$(NC)"
	terraform graph | dot -Tpng > infrastructure-graph.png
	@echo "$(GREEN)Grafo guardado en infrastructure-graph.png$(NC)"

# =============================================================================
# TERRAFORM - DEBUGGING Y VALIDACIÓN
# =============================================================================

.PHONY: console
console: ## Abrir consola interactiva de Terraform
	terraform console -var-file=$(TF_VAR_FILE)

.PHONY: tfsec
tfsec: ## Escanear seguridad con tfsec
	@echo "$(GREEN)Escaneando seguridad...$(NC)"
	@command -v tfsec >/dev/null 2>&1 || { echo "$(RED)Error: tfsec no está instalado$(NC)"; exit 1; }
	tfsec .

.PHONY: checkov
checkov: ## Escanear con checkov
	@echo "$(GREEN)Escaneando con checkov...$(NC)"
	@command -v checkov >/dev/null 2>&1 || { echo "$(RED)Error: checkov no está instalado$(NC)"; exit 1; }
	checkov -d . --framework terraform

.PHONY: cost
cost: ## Estimar costos con infracost
	@echo "$(GREEN)Estimando costos...$(NC)"
	@command -v infracost >/dev/null 2>&1 || { echo "$(RED)Error: infracost no está instalado$(NC)"; exit 1; }
	terraform plan -var-file=$(TF_VAR_FILE) -out=tfplan.binary
	terraform show -json tfplan.binary > plan.json
	infracost breakdown --path plan.json

# =============================================================================
# AWS - SETUP INICIAL
# =============================================================================

.PHONY: setup-backend
setup-backend: ## Crear S3 bucket y DynamoDB table para backend
	@echo "$(GREEN)Creando backend de Terraform...$(NC)"
	@aws s3api create-bucket \
		--bucket $(PROJECT_NAME)-terraform-state \
		--region $(AWS_REGION) \
		--create-bucket-configuration LocationConstraint=$(AWS_REGION) || true
	@aws s3api put-bucket-versioning \
		--bucket $(PROJECT_NAME)-terraform-state \
		--versioning-configuration Status=Enabled
	@aws s3api put-bucket-encryption \
		--bucket $(PROJECT_NAME)-terraform-state \
		--server-side-encryption-configuration '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'
	@aws dynamodb create-table \
		--table-name terraform-state-lock \
		--attribute-definitions AttributeName=LockID,AttributeType=S \
		--key-schema AttributeName=LockID,KeyType=HASH \
		--billing-mode PAY_PER_REQUEST \
		--region $(AWS_REGION) || true
	@echo "$(GREEN)✓ Backend creado$(NC)"

.PHONY: aws-whoami
aws-whoami: ## Ver identidad de AWS actual
	@echo "$(GREEN)Identidad de AWS:$(NC)"
	@aws sts get-caller-identity

.PHONY: aws-regions
aws-regions: ## Listar regiones de AWS disponibles
	@aws ec2 describe-regions --query 'Regions[].RegionName' --output table

# =============================================================================
# KUBERNETES - CONFIGURACIÓN
# =============================================================================

.PHONY: kubeconfig
kubeconfig: ## Actualizar kubeconfig para el cluster EKS
	@echo "$(GREEN)Actualizando kubeconfig...$(NC)"
	aws eks update-kubeconfig \
		--region $(AWS_REGION) \
		--name $(PROJECT_NAME)-$(ENV)

.PHONY: k8s-context
k8s-context: ## Mostrar contexto actual de kubectl
	@kubectl config current-context

.PHONY: k8s-nodes
k8s-nodes: ## Listar nodos del cluster
	@kubectl get nodes -o wide

.PHONY: k8s-pods
k8s-pods: ## Listar todos los pods
	@kubectl get pods --all-namespaces

# =============================================================================
# KUBERNETES - DESPLIEGUE DE MICROSERVICIOS
# =============================================================================

.PHONY: k8s-deploy-namespace
k8s-deploy-namespace: ## Crear namespace de microservicios
	@kubectl create namespace microservices --dry-run=client -o yaml | kubectl apply -f -

.PHONY: k8s-deploy-example
k8s-deploy-example: ## Desplegar microservicio de ejemplo
	@kubectl apply -f k8s-example-deployment.yaml

.PHONY: k8s-delete-example
k8s-delete-example: ## Eliminar microservicio de ejemplo
	@kubectl delete -f k8s-example-deployment.yaml

.PHONY: k8s-logs
k8s-logs: ## Ver logs de un pod (use POD=nombre-del-pod)
	@kubectl logs -f $(POD) -n microservices

.PHONY: k8s-exec
k8s-exec: ## Ejecutar shell en un pod (use POD=nombre-del-pod)
	@kubectl exec -it $(POD) -n microservices -- /bin/sh

.PHONY: k8s-port-forward
k8s-port-forward: ## Port forward a un servicio (use SVC=users-service PORT=8080)
	@kubectl port-forward -n microservices service/$(SVC) $(PORT):$(PORT)

# =============================================================================
# KUBERNETES - MONITOREO
# =============================================================================

.PHONY: k8s-top-nodes
k8s-top-nodes: ## Ver uso de recursos de nodos
	@kubectl top nodes

.PHONY: k8s-top-pods
k8s-top-pods: ## Ver uso de recursos de pods
	@kubectl top pods -n microservices

.PHONY: k8s-events
k8s-events: ## Ver eventos del cluster
	@kubectl get events -n microservices --sort-by='.lastTimestamp'

.PHONY: k8s-describe
k8s-describe: ## Describir un recurso (use RESOURCE=pod/nombre-pod)
	@kubectl describe $(RESOURCE) -n microservices

# =============================================================================
# DOCKER / ECR
# =============================================================================

.PHONY: ecr-login
ecr-login: ## Login a ECR
	@echo "$(GREEN)Login a ECR...$(NC)"
	@aws ecr get-login-password --region $(AWS_REGION) | \
		docker login --username AWS --password-stdin \
		$(shell aws sts get-caller-identity --query Account --output text).dkr.ecr.$(AWS_REGION).amazonaws.com

.PHONY: ecr-list
ecr-list: ## Listar repositorios ECR
	@aws ecr describe-repositories --region $(AWS_REGION) --output table

.PHONY: docker-build
docker-build: ## Build imagen Docker (use SERVICE=users-service TAG=v1.0.0)
	@echo "$(GREEN)Building Docker image: $(SERVICE):$(TAG)$(NC)"
	docker build -t $(SERVICE):$(TAG) ./services/$(SERVICE)

.PHONY: docker-push
docker-push: ## Push imagen a ECR (use SERVICE=users-service TAG=v1.0.0)
	@echo "$(GREEN)Pushing to ECR...$(NC)"
	$(eval ACCOUNT_ID := $(shell aws sts get-caller-identity --query Account --output text))
	docker tag $(SERVICE):$(TAG) $(ACCOUNT_ID).dkr.ecr.$(AWS_REGION).amazonaws.com/$(SERVICE):$(TAG)
	docker push $(ACCOUNT_ID).dkr.ecr.$(AWS_REGION).amazonaws.com/$(SERVICE):$(TAG)

# =============================================================================
# BASES DE DATOS
# =============================================================================

.PHONY: db-list
db-list: ## Listar instancias RDS
	@aws rds describe-db-instances --region $(AWS_REGION) --query 'DBInstances[].DBInstanceIdentifier' --output table

.PHONY: db-endpoint
db-endpoint: ## Obtener endpoint de RDS (use DB=users-db)
	@aws rds describe-db-instances \
		--db-instance-identifier $(PROJECT_NAME)-$(ENV)-$(DB) \
		--region $(AWS_REGION) \
		--query 'DBInstances[0].Endpoint.Address' \
		--output text

.PHONY: redis-endpoint
redis-endpoint: ## Obtener endpoint de Redis
	@aws elasticache describe-cache-clusters \
		--cache-cluster-id $(PROJECT_NAME)-$(ENV)-redis \
		--region $(AWS_REGION) \
		--show-cache-node-info \
		--query 'CacheClusters[0].CacheNodes[0].Endpoint.Address' \
		--output text

.PHONY: kafka-brokers
kafka-brokers: ## Obtener brokers de Kafka
	@aws kafka get-bootstrap-brokers \
		--cluster-arn $(shell aws kafka list-clusters --region $(AWS_REGION) --query "ClusterInfoList[?ClusterName=='$(PROJECT_NAME)-$(ENV)'].ClusterArn" --output text) \
		--region $(AWS_REGION)

# =============================================================================
# LIMPIEZA Y MANTENIMIENTO
# =============================================================================

.PHONY: clean
clean: ## Limpiar archivos temporales
	@echo "$(GREEN)Limpiando archivos temporales...$(NC)"
	@rm -f tfplan-* plan.json tfplan.binary *.png
	@find . -name '.terraform' -type d -exec rm -rf {} + 2>/dev/null || true
	@find . -name '.terraform.lock.hcl' -exec rm -f {} + 2>/dev/null || true

.PHONY: clean-k8s
clean-k8s: ## Limpiar recursos de Kubernetes en estado Failed/Evicted
	@echo "$(GREEN)Limpiando pods en estado Failed/Evicted...$(NC)"
	@kubectl get pods --all-namespaces --field-selector status.phase=Failed -o json | kubectl delete -f - --ignore-not-found=true
	@kubectl get pods --all-namespaces --field-selector status.phase=Evicted -o json | kubectl delete -f - --ignore-not-found=true

.PHONY: clean-ecr
clean-ecr: ## Limpiar imágenes antiguas de ECR (use REPO=users-service KEEP=5)
	@echo "$(GREEN)Limpiando imágenes antiguas de ECR...$(NC)"
	@aws ecr list-images --repository-name $(REPO) --region $(AWS_REGION) \
		--query 'imageIds[?type(imageTag)==`string`]|sort_by(@, &imageTag)|[0:-$(KEEP)]' \
		--output json | jq -r '.[] | .imageDigest' | \
		xargs -I {} aws ecr batch-delete-image --repository-name $(REPO) --region $(AWS_REGION) --image-ids imageDigest={}

# =============================================================================
# DOCUMENTACIÓN
# =============================================================================

.PHONY: docs
docs: ## Generar documentación con terraform-docs
	@echo "$(GREEN)Generando documentación...$(NC)"
	@command -v terraform-docs >/dev/null 2>&1 || { echo "$(RED)Error: terraform-docs no está instalado$(NC)"; exit 1; }
	@terraform-docs markdown table --output-file README-GENERATED.md .

.PHONY: diagram
diagram: ## Generar diagrama de arquitectura
	@echo "$(GREEN)Generando diagrama...$(NC)"
	@terraform graph | dot -Tsvg > architecture.svg
	@echo "$(GREEN)Diagrama guardado en architecture.svg$(NC)"

# =============================================================================
# TESTING
# =============================================================================

.PHONY: test
test: validate tfsec ## Ejecutar tests de validación

.PHONY: test-integration
test-integration: ## Tests de integración post-deploy
	@echo "$(GREEN)Ejecutando tests de integración...$(NC)"
	@kubectl run test-runner --image=curlimages/curl:latest --rm -it --restart=Never -- \
		curl -f http://users-service.microservices.svc.cluster.local:8080/health || \
		(echo "$(RED)✗ Health check falló$(NC)" && exit 1)
	@echo "$(GREEN)✓ Tests pasaron$(NC)"

# =============================================================================
# BACKUP Y RESTORE
# =============================================================================

.PHONY: backup-state
backup-state: ## Backup del estado de Terraform
	@echo "$(GREEN)Haciendo backup del estado...$(NC)"
	@mkdir -p backups
	@aws s3 cp s3://$(PROJECT_NAME)-terraform-state/$(ENV)/terraform.tfstate \
		backups/terraform.tfstate.$(shell date +%Y%m%d-%H%M%S)

.PHONY: backup-db
backup-db: ## Crear snapshot de RDS (use DB=users-db)
	@echo "$(GREEN)Creando snapshot de $(DB)...$(NC)"
	@aws rds create-db-snapshot \
		--db-instance-identifier $(PROJECT_NAME)-$(ENV)-$(DB) \
		--db-snapshot-identifier $(PROJECT_NAME)-$(ENV)-$(DB)-$(shell date +%Y%m%d-%H%M%S) \
		--region $(AWS_REGION)

# =============================================================================
# TROUBLESHOOTING
# =============================================================================

.PHONY: debug
debug: ## Mostrar información de debugging
	@echo "$(YELLOW)=== Información de Debug ===$(NC)"
	@echo "$(GREEN)Entorno:$(NC) $(ENV)"
	@echo "$(GREEN)Región AWS:$(NC) $(AWS_REGION)"
	@echo "$(GREEN)Identidad AWS:$(NC)"
	@aws sts get-caller-identity
	@echo "$(GREEN)Terraform version:$(NC)"
	@terraform version
	@echo "$(GREEN)kubectl version:$(NC)"
	@kubectl version --client --short 2>/dev/null || echo "kubectl no disponible"

.PHONY: logs-cloudwatch
logs-cloudwatch: ## Ver logs de CloudWatch (use LOG_GROUP=/aws/eks/cluster)
	@aws logs tail $(LOG_GROUP) --follow --region $(AWS_REGION)

.PHONY: troubleshoot-pod
troubleshoot-pod: ## Troubleshoot de un pod (use POD=nombre-pod)
	@echo "$(YELLOW)=== Estado del Pod ===$(NC)"
	@kubectl describe pod $(POD) -n microservices
	@echo ""
	@echo "$(YELLOW)=== Logs del Pod ===$(NC)"
	@kubectl logs $(POD) -n microservices --tail=50
	@echo ""
	@echo "$(YELLOW)=== Eventos Recientes ===$(NC)"
	@kubectl get events -n microservices --field-selector involvedObject.name=$(POD) --sort-by='.lastTimestamp'
