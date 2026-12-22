mock_provider "http" {}

override_data {
  target = data.http.aif_release_manifest
  values = {
    status_code   = 200
    response_body = file("tests/fixtures/release_manifest.yaml")
  }
}

variables {
  cluster_name        = "test"
  api_vip             = "203.0.113.10"
  api_host            = "rke2-203.0.113.10.sslip.io"
  vpc_cidr            = "10.20.0.0/16"
  rke2_token          = "TOKEN"
  user_data_max_bytes = 786432
  kernel_cmdline      = "console=ttyS0 ignition.platform.id=test"
  nodes = [
    { hostname = "test-cp-01", type = "server", init = true },
    { hostname = "test-cp-02", type = "server" },
    { hostname = "test-cp-03", type = "server", node_ip = "10.20.0.7" },
    { hostname = "test-gpu-01", type = "agent" },
  ]
  root_password_hash         = "$6$SALT$ROOT"
  node_user_password_hash    = "$6$SALT$NODE"
  ssh_authorized_keys        = ["ssh-ed25519 AAAADUMMY test"]
  appco_username             = "appco-user"
  appco_password             = "appco-pass"
  suse_registry_username     = "REGCODE"
  suse_registry_password     = "regpass"
  nvidia_api_key             = "nvkey"
  rancher_hostname           = "rancher.example.test"
  rancher_bootstrap_password = "bootstrap"
}

run "baseline" {
  command = plan
}

run "core_platform_image_changes_hash" {
  command = plan

  variables {
    core_platform_image = "registry.example.test/rke2-manifest:1"
  }

  assert {
    condition     = output.build_hash != run.baseline.build_hash
    error_message = "Setting core_platform_image must change build_hash."
  }
}

run "core_platform_image_value_changes_hash" {
  command = plan

  variables {
    core_platform_image = "registry.example.test/rke2-manifest:2"
  }

  assert {
    condition     = output.build_hash != run.core_platform_image_changes_hash.build_hash
    error_message = "Changing core_platform_image must change build_hash."
  }
}

run "elemental_image_changes_hash" {
  command = plan

  variables {
    elemental_image = "registry.example.test/elemental:other"
  }

  assert {
    condition     = output.build_hash != run.baseline.build_hash
    error_message = "Changing elemental_image must change build_hash."
  }
}

