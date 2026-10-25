locals {
  write_node_ip_script = templatefile("${path.module}/templates/elemental/network/write-node-ip.sh.tftpl", {
    vpc_cidr       = var.vpc_cidr
    pin_single_nic = var.pin_single_nic_node_ip
  })

  extra_units_yaml = length(var.extra_butane_units) == 0 ? "" : trimspace(yamlencode([
    for u in var.extra_butane_units : { for k, v in u : k => v if v != null }
  ]))

  enabled_iscsi_prep      = contains(local.enabled_sysexts, "suse-storage")
  enabled_local_path_prep = contains(local.enabled_components, "local-path-provisioner")
  suse_storage_enabled    = contains(local.enabled_components, "suse-storage")

  # Config dir contents keyed by path relative to it, with comments.
  elemental_files_documented = merge(
    var.extra_config_files,
    {
      "release.yaml" = templatefile("${path.module}/templates/elemental/release.yaml.tftpl", {
        components     = local.enabled_specs
        vip_charts     = var.api_vip_mode == "managed" ? ["metallb", "endpoint-copier-operator"] : []
        sysexts        = local.enabled_sysexts
        appco_set      = local.appco_set
        appco_username = var.appco_username
        appco_password = var.appco_password
      })

      "install.yaml" = templatefile("${path.module}/templates/elemental/install.yaml.tftpl", {
        kernel_cmdline = var.kernel_cmdline
        disk_size      = var.image_disk_size
        fips           = var.fips
      })

      "butane.yaml" = templatefile("${path.module}/templates/elemental/butane.yaml.tftpl", {
        root_password_hash                 = var.root_password_hash
        ssh_authorized_keys                = var.ssh_authorized_keys
        node_username                      = var.node_username
        node_user_password_hash            = var.node_user_password_hash
        permit_root_ssh                    = var.permit_root_ssh
        enable_write_node_ip               = var.enable_write_node_ip
        pin_single_nic_node_ip             = var.pin_single_nic_node_ip
        write_node_ip_script               = local.write_node_ip_script
        local_route_addresses              = var.local_route_addresses
        local_route_addresses_after_server = var.local_route_addresses_after_server
        local_routes_script                = file("${path.module}/templates/elemental/network/local-routes.sh")
        enable_iscsi_prep                  = local.enabled_iscsi_prep
        iscsi_prep_script                  = file("${path.module}/templates/elemental/storage/iscsi-prep.sh")
        enable_local_path_prep             = local.enabled_local_path_prep
        enable_debugfs                     = contains(local.enabled_components, "observability-agent")
        extra_units_yaml                   = local.extra_units_yaml
        extra_files                        = concat(local.registry_butane_files, var.extra_butane_files)
      })

      "kubernetes/cluster.yaml" = templatefile("${path.module}/templates/elemental/kubernetes/cluster.yaml.tftpl", {
        api_vip      = var.api_vip
        api_vip_mode = var.api_vip_mode
        api_host     = var.api_host
      })

      "kubernetes/config/server.yaml" = templatefile("${path.module}/templates/elemental/kubernetes/config/server.yaml.tftpl", {
        token                = var.rke2_token
        ingress_controller   = var.ingress_controller
        tls_san              = var.tls_san
        node_username        = var.node_username
        etcd_unsafe_no_fsync = var.etcd_unsafe_no_fsync
      })

      "kubernetes/config/agent.yaml" = templatefile("${path.module}/templates/elemental/kubernetes/config/agent.yaml.tftpl", {
        token = var.rke2_token
      })
    },
    local.component_values_files,
    local.registry_config_files,
    # -priority: elemental applies these before its HelmCharts; other manifests
    # wait for every chart job (docs/decisions/001-elemental-config-rationale.md).
    local.component_pull_secret_manifests,
    local.addon_manifests,
    var.ingress_controller != "traefik" ? {} : {
      "kubernetes/manifests/traefik-priority.yaml" = templatefile("${path.module}/templates/elemental/kubernetes/manifests/traefik.yaml.tftpl", {
        vpc_cidr    = var.vpc_cidr
        ingress_vip = var.ingress_vip
      })
    },
    var.ingress_vip == null || var.ingress_controller != "ingress-nginx" ? {} : {
      "kubernetes/manifests/ingress-nginx-priority.yaml" = file("${path.module}/templates/elemental/kubernetes/manifests/ingress-nginx.yaml.tftpl")
    },
    # Not -priority: the MetalLB CRDs exist only after the chart jobs.
    var.ingress_vip == null || var.ingress_controller == "none" ? {} : {
      "kubernetes/manifests/ingress-vip.yaml" = templatefile("${path.module}/templates/elemental/kubernetes/manifests/ingress-vip.yaml.tftpl", {
        ingress_vip   = var.ingress_vip
        service_names = var.ingress_controller == "traefik" ? "rke2-traefik, traefik" : "rke2-ingress-nginx, ingress-nginx"
      })
    },
  )

  # Delivered through per-node Ignition, not the image; stripped with the rest.
  canal_manifest_documented = templatefile("${path.module}/templates/elemental/kubernetes/manifests/canal.yaml.tftpl", {
    iface_regex = var.canal_iface_regex
    veth_mtu    = var.pod_veth_mtu
  })

  # Wrapped in slashes, so replace() reads them as regexes. Drops lines whose
  # first non-blank character is "#" (keeping "#!"), then collapses blank runs.
  strip_comment_lines = "/(?m)^[ \\t]*#(?:[^!].*)?\\n/"
  collapse_blank_runs = "/\\n{3,}/"

  # The one comment-stripping pass: every rendered file and Ignition payload.
  stripped = {
    for path, content in merge(local.elemental_files_documented, { "@canal" = local.canal_manifest_documented }) :
    path => replace(replace(content, local.strip_comment_lines, ""), local.collapse_blank_runs, "\n\n")
  }

  canal_manifest = local.stripped["@canal"]

  # The release manifest and extra manifests are shipped as-is: data, not commented templates.
  elemental_files = merge(
    local.extra_manifest_files,
    { for path, content in local.stripped : path => content if path != "@canal" },
    { "release_manifest.yaml" = local.release_manifest },
  )

  # The rebuild counter is mixed in only when > 0, so 0 leaves the hash unchanged.
  build_inputs = merge(
    {
      files                  = local.elemental_files
      manifest               = local.manifest_body
      image                  = var.elemental_image
      core_platform_override = var.core_platform_override
      sysext_overrides       = local.effective_sysext_overrides
      extra                  = var.extra_build_inputs
    },
    var.image_rebuild > 0 ? { rebuild = var.image_rebuild } : {},
  )

  # Hash of every build input: the only rebuild trigger in the providers.
  build_hash = nonsensitive(sha256(jsonencode(local.build_inputs)))
}

# Warns on every plan while etcd runs without fsync (DANGEROUS, see the variable).
check "etcd_unsafe_no_fsync_is_off" {
  assert {
    condition     = !var.etcd_unsafe_no_fsync
    error_message = "DANGEROUS: etcd_unsafe_no_fsync = true. etcd skips fsync on every control plane: a host crash or power loss can corrupt etcd and lose the cluster. Use it only for throwaway clusters on slow disks."
  }
}
