variable "project_key" {
  description = "Project identifier used for release naming and labels."
  type        = string
}

variable "namespace" {
  description = "Kubernetes namespace for the workload."
  type        = string
  default     = "panoptes"
}

variable "release_name" {
  description = "Helm release name."
  type        = string
}

variable "image_repository" {
  description = "Container image repository."
  type        = string
}

variable "image_tag" {
  description = "Container image tag."
  type        = string
}

variable "cluster_name" {
  description = "Name of the local kind cluster."
  type        = string
  default     = "panoptes-local"
}

variable "host_port" {
  description = "Host port mapped to Kubernetes NodePort."
  type        = number
}

variable "node_port" {
  description = "Kubernetes NodePort for the service."
  type        = number
}

variable "chart_path" {
  description = "Path to the Helm chart in this repository."
  type        = string
  default     = "../chart"
}

variable "kubeconfig_path" {
  description = "Path to the kubeconfig file used by kind, kubectl, and Helm."
  type        = string
  default     = ".kube/config"
}

variable "kind_node_image" {
  description = "Kind node image used when creating the cluster."
  type        = string
  default     = "kindest/node:v1.30.0"
}

variable "cluster_image_build_enabled" {
  description = "Whether to build the custom kind node image before cluster creation."
  type        = bool
  default     = false
}

variable "cluster_image_dockerfile" {
  description = "Path to Dockerfile used to build the custom kind node image."
  type        = string
  default     = "../images/cluster/Dockerfile"
}

variable "cluster_image_context" {
  description = "Build context path for the custom kind node image."
  type        = string
  default     = "../images/cluster"
}

variable "general_runner_image" {
  description = "General runner image used as fallback base during local provisioning."
  type        = string
  default     = "panoptes/general-runner:1.0"
}
