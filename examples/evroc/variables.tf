# Variables a user sets. Everything else keeps the module's default.
# Descriptions are pointers; modules/common/variables-common.tf and
# modules/evroc/variables.tf are the reference.

# --- Placement -----------------------------------------------------------

variable "region" {
  type        = string
  default     = null
  description = "evroc region. Null uses the provider's configured region."
}

variable "zones" {
  type        = list(string)
  default     = []
  description = "Zones the cluster spans. Empty uses a, b and c. Do not reorder on an existing cluster; subnets are numbered by position."
}

variable "project" {
  type        = string
  default     = null
  description = "evroc project. Null uses the provider's configured project."
}

variable "cluster_name" {
  type        = string
  default     = "suse-ai-factory"
  description = "Prefix of resource names and node hostnames."
}

variable "tags" {
  type        = map(string)
  default     = {}
  description = "Extra tags on every resource that supports them. Keys must not use the elemental- prefix or contain \"/\"."
}

# --- Access --------------------------------------------------------------

variable "admin_cidrs" {
  type        = list(string)
  description = "CIDRs allowed to SSH to the jumphost and nodes and to read the build-status relay. Must include the address Terraform runs from."
}

variable "api_cidrs" {
  type        = list(string)
  default     = ["0.0.0.0/0"]
  description = "CIDRs allowed to reach the public Kubernetes API listener on 6443."
}

variable "ingress_cidrs" {
  type        = list(string)
  default     = ["0.0.0.0/0"]
  description = "CIDRs allowed to reach the ingress on 80/443."
}

variable "api_host" {
  type        = string
  default     = null
  description = "DNS name of the RKE2 API. Null uses rke2-<api_vip>.sslip.io."
}

variable "root_password_hash" {
  type        = string
  sensitive   = true
  description = "Crypt hash of the root password (openssl passwd -6)."
}

variable "ssh_authorized_keys" {
  type        = list(string)
  description = "SSH public keys for node_username and the jumphost."
}

variable "node_username" {
  type        = string
  default     = "suse"
  description = "Unprivileged login on every node (no sudo; use su -)."
}

variable "node_user_password_hash" {
  type        = string
  sensitive   = true
  description = "Crypt hash of the node_username password."
}

variable "permit_root_ssh" {
  type        = bool
  default     = false
  description = "Allow SSH logins as root on the nodes. Debug toggle."
}

# --- Sizing and nodes ----------------------------------------------------

variable "deploy_nodes" {
  type        = bool
  default     = true
  description = "false builds the image only and creates no nodes."
}

variable "control_plane_count" {
  type        = number
  default     = 3
  description = "Number of control-plane nodes: 1, or odd and at least 3."
}

variable "control_plane_instance_type" {
  type        = string
  default     = null
  description = "Compute profile of the control-plane nodes. Null uses c1a.m."
}

variable "control_plane_disk_size_gb" {
  type        = number
  default     = null
  description = "Boot disk size in GB of the control-plane nodes. Null uses 200."
}

variable "control_plane_public_ip" {
  type        = bool
  default     = false
  description = "Give control-plane nodes a public IP. Not needed for access or egress; each one uses public-IP quota."
}

variable "jumphost_instance_type" {
  type        = string
  default     = null
  description = "Compute profile of every build host. Null uses a1a.m."
}

variable "jumphost_disk_size_gb" {
  type        = number
  default     = null
  description = "Boot disk size in GB of every build host. Null uses 200."
}

variable "image_target_disk_gb" {
  type        = number
  default     = 32
  description = "Size in GB of the blank disk each build host writes the raw image onto."
}

variable "vpc_name" {
  type        = string
  default     = null
  description = "Name of an existing VPC in region and project to deploy into. Requires subnet_names; null creates a VPC and subnets."
}

variable "subnet_names" {
  type        = map(string)
  default     = {}
  description = "Existing subnets of vpc_name keyed by zone, one per zone in use. Required with vpc_name."
}

variable "gpu_pools" {
  type = map(object({
    instance_type = string
    count         = optional(number, 1)
    disk_size_gb  = optional(number)
    zone          = optional(string)
    public_ip     = optional(bool, false)
    kind          = optional(string, "vm")
    placement     = optional(string)
  }))
  default     = {}
  description = "GPU worker pools by name. evroc accepts kind vm, and placement spread or cluster; the zone must be a GPU zone (a)."
}

variable "worker_pools" {
  type = map(object({
    instance_type = string
    count         = optional(number, 1)
    disk_size_gb  = optional(number)
    zone          = optional(string)
    public_ip     = optional(bool, false)
    kind          = optional(string, "vm")
    placement     = optional(string)
  }))
  default     = {}
  description = "Worker pools without GPUs, keyed by pool name. Same fields and provider limits as gpu_pools."
}

# --- AI Factory and credentials ------------------------------------------

variable "components" {
  type        = list(string)
  default     = ["rancher", "gpu-operator", "local-path-provisioner", "aif-operator"]
  description = "AI Factory Helm charts to enable. Changing this rebuilds the image."
}

variable "suse_storage_nodes" {
  type        = list(string)
  default     = ["control_plane"]
  description = "Where the suse-storage disks live: roles (control_plane, worker, gpu) and/or worker_pools / gpu_pools keys. At least three such nodes."
}

variable "aif_release" {
  type        = string
  default     = "2.4.0"
  description = "AI Factory version (X.Y.Z, resolved to tag aif-operator-<version>) or a manifest URL."
}

variable "extra_manifests_dir" {
  type        = string
  default     = null
  description = "Directory of Kubernetes manifests (*.yaml, *.yml) to bundle into the Elemental image. Applied once at first boot. A relative path resolves against the cluster directory (clusters/<name>/)."
}

variable "rancher_hostname" {
  type        = string
  default     = null
  description = "Rancher ingress hostname. Null uses rancher-<api_vip>.sslip.io."
}

variable "ingress_domain" {
  type        = string
  default     = null
  description = "A domain with a wildcard DNS record (`*.<domain>`) pointing at the ingress: a CNAME to the load balancer DNS name on aws, an A record to the ingress IP elsewhere. Hostnames become rancher.<domain>, obs.<domain> and neuvector.<domain>; null keeps the defaults."

  validation {
    condition     = var.ingress_domain == null || can(regex("^([a-z0-9]([a-z0-9-]*[a-z0-9])?\\.)+[a-z]{2,}$", var.ingress_domain))
    error_message = "ingress_domain must be a lowercase DNS name without scheme, leading \"*.\" or trailing dot."
  }
}

variable "rancher_bootstrap_password" {
  type        = string
  default     = null
  sensitive   = true
  description = "Rancher initial admin password. Null generates one."
}

variable "security_admin_password" {
  type        = string
  default     = null
  sensitive   = true
  description = "NeuVector admin password for the security-management and security-downstream components; a random one is generated when null."
}

variable "security_hostname" {
  type        = string
  default     = null
  description = "Hostname of the NeuVector Manager ingress (security-management). Null selects an sslip.io name from the ingress address."
}

variable "security_join_token" {
  type        = string
  default     = null
  sensitive   = true
  description = "NeuVector federation join token (a lowercase UUID). Required with security-downstream; generated when null with security-management."
}

variable "security_primary_endpoint" {
  type        = string
  default     = null
  description = "Federation endpoint of the primary NeuVector cluster as host or host:port (port defaults to 443). Required with security-downstream."
}

variable "security_rancher_url" {
  type        = string
  default     = null
  description = "Rancher URL (https://...) used for NeuVector Rancher SSO. Null uses the local Rancher when rancher is enabled, otherwise SSO is off."
}

variable "observability_license_key" {
  type        = string
  default     = null
  sensitive   = true
  description = "SUSE Observability license key. Required with observability-server."
}

variable "observability_admin_password" {
  type        = string
  default     = null
  sensitive   = true
  description = "SUSE Observability admin password; a random one is generated when null."
}

variable "observability_sizing_profile" {
  type        = string
  default     = "trial"
  description = "SUSE Observability sizing profile (trial, 10-nonha, 20-nonha, 50-nonha, 100-nonha, 150-ha, 250-ha, 500-ha or 4000-ha). Used with observability-server."
}

variable "observability_hostname" {
  type        = string
  default     = null
  description = "Hostname of the SUSE Observability ingress (observability-server). Null selects an sslip.io name from the ingress address."
}

variable "observability_bootstrap_token" {
  type        = string
  default     = null
  sensitive   = true
  description = "SUSE Observability service token used by agents and the Rancher plugin. Generated when null with observability-server; required for observability-agent and observability-plugin without a local server."
}

variable "observability_server_url" {
  type        = string
  default     = null
  description = "HTTPS URL of a remote SUSE Observability server. Required for observability-agent and observability-plugin without observability-server; must be null with it."
}

variable "observability_ca_pem" {
  type        = string
  default     = null
  description = "PEM CA certificate of the remote SUSE Observability server (the observability output ca_pem). Required with observability_server_url."
}

variable "observability_allowed_origins" {
  type        = list(string)
  default     = []
  description = "Extra CORS origins allowed by the SUSE Observability server, for example remote Rancher URLs. The local Rancher URL is added automatically."
}

variable "observability_suse_ai_namespace" {
  type        = string
  default     = "suse-private-ai"
  description = "Namespace of the SUSE AI workloads whose metrics the observability-agent collector scrapes."
}

variable "observability_opensearch_credentials" {
  type = object({
    username = string
    password = string
  })
  default     = null
  sensitive   = true
  description = "OpenSearch username and password for the collector elasticsearch receiver. Null disables the receiver."
}

variable "appco_username" {
  type        = string
  default     = null
  sensitive   = true
  description = "Application Collection username. Required with local-path-provisioner or suse-storage; recommended with aif-operator so it can pull its workloads right after deployment."
}

variable "appco_password" {
  type        = string
  default     = null
  sensitive   = true
  description = "Application Collection password or token, paired with appco_username."
}

variable "appco_registry" {
  type        = string
  default     = "dp.apps.rancher.io"
  description = "Registry host the Application Collection pull secret authenticates against."
}

variable "registry_mirrors" {
  type = map(object({
    endpoints = list(string)
    rewrite   = optional(map(string), {})
  }))
  default     = {}
  nullable    = false
  description = "Containerd mirrors written to /etc/rancher/rke2/registries.yaml, keyed by upstream registry host (\"*\" matches every host). For private or air-gapped registries; Helm chart repositories are not redirected."

  validation {
    condition     = alltrue([for host, m in var.registry_mirrors : length(m.endpoints) > 0 && alltrue([for e in m.endpoints : can(regex("^https?://[^[:space:]/]+", e))])])
    error_message = "Every registry_mirrors entry needs at least one endpoint, each an http:// or https:// URL."
  }

  validation {
    condition     = alltrue([for host in keys(var.registry_mirrors) : host == "*" || can(regex("^[a-z0-9.-]+(:[0-9]+)?$", host))])
    error_message = "registry_mirrors keys must be registry hosts (optionally host:port) without scheme or path, or \"*\"."
  }
}

variable "registry_configs" {
  type = map(object({
    username             = optional(string)
    password             = optional(string)
    ca_pem               = optional(string)
    insecure_skip_verify = optional(bool, false)
  }))
  default     = {}
  nullable    = false
  sensitive   = true
  description = "Per-registry auth and TLS for registries.yaml, keyed by the mirror host (host or host:port). ca_pem is written next to the file and referenced as its ca_file."

  validation {
    condition     = alltrue([for host, c in var.registry_configs : (c.username == null) == (c.password == null)])
    error_message = "registry_configs username and password must be set together."
  }

  validation {
    condition     = alltrue([for host, c in var.registry_configs : !strcontains(c.username == null ? "" : c.username, "\n") && !strcontains(c.password == null ? "" : c.password, "\n")])
    error_message = "registry_configs username and password must be single-line."
  }

  validation {
    condition     = alltrue([for host in keys(var.registry_configs) : can(regex("^[a-z0-9.-]+(:[0-9]+)?$", host))])
    error_message = "registry_configs keys must be registry hosts (optionally host:port) without scheme or path."
  }
}

variable "suse_registry_username" {
  type        = string
  default     = null
  sensitive   = true
  description = "SUSE registry username. Optional, set together with suse_registry_password; recommended with aif-operator."
}

variable "suse_registry_password" {
  type        = string
  default     = null
  sensitive   = true
  description = "SUSE registry password, paired with suse_registry_username."
}

variable "nvidia_api_key" {
  type        = string
  default     = null
  sensitive   = true
  description = "NVIDIA NGC API key. Optional, recommended with aif-operator; unset omits the nvidia credentials block."
}

variable "nvidia_username" {
  type        = string
  default     = "$oauthtoken"
  description = "NGC username paired with nvidia_api_key."
}

variable "gpu_driver_repository" {
  type        = string
  default     = null
  description = "GPU driver container registry path. Null uses the module's experimental default."
}

variable "gpu_driver_version" {
  type        = string
  default     = null
  description = "GPU driver branch. Null uses the module's default."
}

# --- Deploy-script controlled --------------------------------------------

variable "image_ready" {
  type        = bool
  default     = false
  description = "Set by deploy.sh through pass2.auto.tfvars.json once the image builds are done."
}

variable "image_ids" {
  type        = map(string)
  default     = {}
  description = "Existing snapshots by zone to boot instead of building. Never the module's own image output."
}

variable "keep_build_artifacts" {
  type        = bool
  default     = false
  description = "Keep the image-target disks after the snapshots exist. Set by deploy.sh through pass2.auto.tfvars.json."
}

variable "image_rebuild" {
  type        = number
  default     = 0
  description = "Rebuild counter mixed into the image build hash. deploy.sh --rebuild bumps it in rebuild.auto.tfvars.json; do not set it by hand or in terraform.tfvars."
}

variable "etcd_unsafe_no_fsync" {
  type        = bool
  default     = false
  description = "DANGEROUS: disables fsync in etcd (etcd --unsafe-no-fsync), so a host crash or power loss can corrupt etcd and lose the cluster. Only for throwaway clusters on disks too slow for etcd."
}
