# Release manifest for the build host: the AIF manifest as fetched, or with its
# corePlatform image replaced when core_platform_image is set.

locals {
  manifest_body = data.http.aif_release_manifest.response_body

  # jsondecode(string) keeps both branches the same type; nothing is decoded
  # without an override.
  aif_manifest = jsondecode(var.core_platform_image == null ? "{}" : jsonencode(yamldecode(local.manifest_body)))

  release_manifest = var.core_platform_image == null ? local.manifest_body : yamlencode(merge(
    local.aif_manifest,
    { corePlatform = merge(try(local.aif_manifest.corePlatform, {}), { image = var.core_platform_image }) },
  ))
}
