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

run "no_override_ships_manifest_verbatim" {
  command = plan

  assert {
    condition     = output.release_manifest == file("tests/fixtures/release_manifest.yaml")
    error_message = "Without overrides the manifest must be shipped byte for byte."
  }

  assert {
    condition     = output.elemental_files["release_manifest.yaml"] == output.release_manifest
    error_message = "release_manifest.yaml in elemental_files must equal the release_manifest output."
  }
}

run "core_platform_image_rewrites_core_only" {
  command = plan

  variables {
    core_platform_image = "registry.example.test/rke2-manifest:1.36.6-1"
  }

  assert {
    condition     = yamldecode(output.release_manifest).corePlatform.image == "registry.example.test/rke2-manifest:1.36.6-1"
    error_message = "core_platform_image must replace corePlatform.image."
  }

  assert {
    condition = (
      yamldecode(output.release_manifest).components == yamldecode(file("tests/fixtures/release_manifest.yaml")).components
      && yamldecode(output.release_manifest).metadata == yamldecode(file("tests/fixtures/release_manifest.yaml")).metadata
    )
    error_message = "core_platform_image must keep metadata and components unchanged."
  }

  assert {
    condition     = output.elemental_files["release_manifest.yaml"] == output.release_manifest
    error_message = "release_manifest.yaml in elemental_files must equal the release_manifest output."
  }
}

run "core_platform_image_rejects_whitespace" {
  command = plan

  variables {
    core_platform_image = "registry.example.test/rke2 manifest:1"
  }

  expect_failures = [var.core_platform_image]
}
