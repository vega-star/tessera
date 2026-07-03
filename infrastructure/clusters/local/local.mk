.PHONY: help init plan apply destroy output status pods services cluster-delete workspace

TF ?= terraform
TFVARS ?= .tfvars
WORKSPACE ?= default
PROJECT_NAME    ?= panoptes
PROJECT_VERSION ?= 1.0
CLUSTER_NAME    ?= $(PROJECT_NAME)-local
KUBE_CONTEXT ?= kind-$(CLUSTER_NAME)
KUBECONFIG ?= $(CURDIR)/.kube/config

# Extra -var flags derived from project identity — override Terraform defaults.
_TF_PROJECT_VARS = -var "general_runner_image=$(PROJECT_NAME)/general-runner:$(PROJECT_VERSION)"

help:
	@echo "Local infrastructure targets"
	@echo ""
	@echo "  make init              Initialize Terraform providers"
	@echo "  make workspace         Create/select the Terraform workspace"
	@echo "  make plan              Show the Terraform plan using $(TFVARS)"
	@echo "  make apply             Create or update the local environment"
	@echo "  make destroy           Destroy Terraform-managed local resources"
	@echo "  make output            Show Terraform outputs"
	@echo "  make status            Show cluster nodes and Helm releases"
	@echo "  make pods              Show all pods in the cluster"
	@echo "  make services          Show services in the $(PROJECT_NAME) namespace"
	@echo "  make cluster-delete    Delete the kind cluster manually"

init:
	$(TF) init -input=false

workspace: init
	$(TF) workspace select $(WORKSPACE) 2>/dev/null || $(TF) workspace new $(WORKSPACE)

plan: workspace
	$(TF) plan -var-file=$(TFVARS) $(_TF_PROJECT_VARS)

apply: workspace
	$(TF) apply -auto-approve -var-file=$(TFVARS) $(_TF_PROJECT_VARS)

destroy: workspace
	$(TF) destroy -auto-approve -var-file=$(TFVARS) $(_TF_PROJECT_VARS)

output:
	$(TF) output

status:
	kubectl --kubeconfig $(KUBECONFIG) --context $(KUBE_CONTEXT) get nodes
	helm --kubeconfig $(KUBECONFIG) --kube-context $(KUBE_CONTEXT) list -A

pods:
	kubectl --kubeconfig $(KUBECONFIG) --context $(KUBE_CONTEXT) get pods -A

services:
	kubectl --kubeconfig $(KUBECONFIG) --context $(KUBE_CONTEXT) -n $(PROJECT_NAME) get svc

cluster-delete:
	kind delete cluster --name $(CLUSTER_NAME)
