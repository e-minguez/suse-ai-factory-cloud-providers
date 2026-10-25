locals {
  # Applied to every resource either provider creates; the module's own tags
  # (var.tags) take precedence on conflicts. Adjust to your organization.
  default_tags = {
    Example   = "aws"
    ManagedBy = "terraform"
  }
}

provider "aws" {
  region = var.region

  default_tags {
    tags = local.default_tags
  }
}

# Node instances only. The SDK retries InsufficientInstanceCapacity (HTTP 500)
# up to max_retries and ignores resource timeouts (docs/workarounds.md).
provider "aws" {
  alias       = "nodes"
  region      = var.region
  max_retries = 3

  default_tags {
    tags = local.default_tags
  }
}

module "ai_factory" {
  source = "../../modules/aws"

  providers = {
    aws       = aws
    aws.nodes = aws.nodes
  }

  region       = var.region
  zones        = var.zones
  cluster_name = var.cluster_name

  admin_cidrs   = var.admin_cidrs
  api_cidrs     = var.api_cidrs
  ingress_cidrs = var.ingress_cidrs
  api_host      = var.api_host
  tags          = var.tags

  deploy_nodes                = var.deploy_nodes
  control_plane_count         = var.control_plane_count
  control_plane_instance_type = var.control_plane_instance_type
  control_plane_disk_size_gb  = var.control_plane_disk_size_gb
  gpu_pools                   = var.gpu_pools
  worker_pools                = var.worker_pools

  jumphost_instance_type = var.jumphost_instance_type
  jumphost_disk_size_gb  = var.jumphost_disk_size_gb
  image_id               = var.image_id
  keep_build_artifacts   = var.keep_build_artifacts

  vmimport_role_name             = var.vmimport_role_name
  jumphost_instance_profile_name = var.jumphost_instance_profile_name

  vpc_id             = var.vpc_id
  public_subnet_ids  = var.public_subnet_ids
  private_subnet_ids = var.private_subnet_ids

  image_rebuild        = var.image_rebuild
  aif_release          = var.aif_release
  extra_manifests_dir  = var.extra_manifests_dir
  etcd_unsafe_no_fsync = var.etcd_unsafe_no_fsync
  components           = var.components
  suse_storage_nodes   = var.suse_storage_nodes

  root_password_hash      = var.root_password_hash
  node_username           = var.node_username
  node_user_password_hash = var.node_user_password_hash
  ssh_authorized_keys     = var.ssh_authorized_keys
  permit_root_ssh         = var.permit_root_ssh

  appco_username         = var.appco_username
  appco_password         = var.appco_password
  appco_registry         = var.appco_registry
  registry_mirrors       = var.registry_mirrors
  registry_configs       = var.registry_configs
  suse_registry_username = var.suse_registry_username
  suse_registry_password = var.suse_registry_password
  nvidia_api_key         = var.nvidia_api_key
  nvidia_username        = var.nvidia_username
  gpu_driver_repository  = var.gpu_driver_repository
  gpu_driver_version     = var.gpu_driver_version

  rancher_hostname           = var.rancher_hostname
  ingress_domain             = var.ingress_domain
  rancher_bootstrap_password = var.rancher_bootstrap_password

  security_admin_password              = var.security_admin_password
  security_hostname                    = var.security_hostname
  security_join_token                  = var.security_join_token
  security_primary_endpoint            = var.security_primary_endpoint
  security_rancher_url                 = var.security_rancher_url
  observability_license_key            = var.observability_license_key
  observability_admin_password         = var.observability_admin_password
  observability_sizing_profile         = var.observability_sizing_profile
  observability_hostname               = var.observability_hostname
  observability_bootstrap_token        = var.observability_bootstrap_token
  observability_server_url             = var.observability_server_url
  observability_ca_pem                 = var.observability_ca_pem
  observability_allowed_origins        = var.observability_allowed_origins
  observability_suse_ai_namespace      = var.observability_suse_ai_namespace
  observability_opensearch_credentials = var.observability_opensearch_credentials
}
