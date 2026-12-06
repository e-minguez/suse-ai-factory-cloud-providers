# `modules/aws`

Terraform module for a SUSE AI Factory cluster on AWS: private-subnet
control-plane and GPU nodes behind network load balancers, with the elemental
image built and imported as an AMI. To run it, see
[`examples/aws`](../../examples/aws/README.md); platform behaviour is in
[docs/providers/aws.md](../../docs/providers/aws.md).

> Before the first apply, accept the openSUSE Leap 16 Marketplace listing for
> the account (the jumphost's OS). See [aws.md](../../docs/providers/aws.md#jumphost-ami-marketplace-listing).

## What it builds

- A VPC with one public and one private subnet per zone (`zones`, default the
  first three zones of `region`), one NAT gateway and an S3 gateway endpoint;
  or none of these with `vpc_id` (see [Existing VPC](#existing-vpc)).
- A **jumphost** instance in a public subnet. It builds the image and stays as
  the SSH bastion (output `jumphost`).
- An **internal NLB** with a static private address that is the RKE2 API VIP
  (6443, and 9345 for node joins).
- An **internet-facing NLB** for ingress on 80/443 and `kubectl` on 6443 from
  `api_cidrs`.
- `control_plane_count` (1, or odd and at least 3) control-plane nodes spread across the
  zones, workers from `worker_pools` and GPU workers from `gpu_pools`, all in private subnets.
- IAM roles for the snapshot import and the jumphost, created by the module or
  pre-created with `vmimport_role_name` and `jumphost_instance_profile_name`
  ([aws.md](../../docs/providers/aws.md#pre-created-iam)).
- Everything from one `deploy.sh` run: [one pass](../../docs/providers/aws.md#passes-one).

## Existing VPC

With `vpc_id`, `public_subnet_ids` and `private_subnet_ids` the module creates
no `aws_vpc`, subnets, internet or NAT gateway, Elastic IP, route tables or
`aws_vpc_endpoint.s3`: it reads the VPC and subnets with data sources, and
destroy leaves them in place. Each subnet's route table (its explicit
association, else the VPC main table) is read too. The plan fails when the VPC
has DNS support off, its primary CIDR differs from a non-null `vpc_cidr` or
overlaps `10.42.0.0/16` or `10.43.0.0/16`, a subnet is in another VPC or zone
or outside the primary CIDR, a public subnet has no `0.0.0.0/0` route to an
internet gateway, a private subnet has no `0.0.0.0/0` route other than an
internet gateway, or a private subnet has no room for host 10 (API VIP) and
hosts 20+ (control planes). `vpc_cidr` follows the primary CIDR, so every
address in it reaches the internal NLB. `egress_ips` lists the public IPs of
the NAT gateways the private route tables use (empty for a transit gateway or
appliance). With `zones` unset, the subnet keys become the zones. Setting or
clearing `vpc_id` on a deployed cluster replaces the nodes and load balancers.

## Image pipeline

The image is rebuilt only when `build_hash` changes; every build input feeds
it, including `image_rebuild`. `deploy.sh --rebuild` bumps that counter
(`rebuild.auto.tfvars.json`), see [ADR 003](../../docs/decisions/003-rebuild-counter.md).
The AMI name is `<cluster_name>-<build_id>`.

```
jumphost instance (cloud-init writes script + config from user_data)
  -> podman run ... elemental customize --type raw
  -> raw image uploaded to S3 (images/)
  -> aws_ebs_snapshot_import
  -> aws_ami
  -> control-plane and GPU nodes launched from the AMI
  -> RKE2 bootstraps, the charts in release.yaml install
```

`terraform_data.raw_ready` blocks the apply (90 minutes at most) until the raw
image is in S3, using `modules/aws/scripts/wait-for-raw.sh` on the
workstation. Follow the build with `scripts/build-logs.sh` (see
[conventions](../../docs/conventions.md#following-a-build) for remote backends). The snapshot
import and AMI registration show in the `terraform apply` output, not in the
build log.

Details and limits: [aws.md](../../docs/providers/aws.md#image-import),
[ADR 002](../../docs/decisions/002-aws-factory-hooks.md).

## Security

- SSH: only the jumphost has a public IP, with 22/tcp from `admin_cidrs`. Nodes
  accept SSH from the jumphost's security group.
- Ports between nodes and from the NLBs are opened security-group to
  security-group, never by CIDR. The ingress NLB allows 80/443 from
  `ingress_cidrs` and 6443 from `api_cidrs`.
- Nodes have no instance profile and call no AWS API.
- The jumphost role writes `images/*` in the build bucket and has no EC2
  access. The `<cluster_name>-vmimport` role reads `images/*`. With
  pre-created IAM, the roles named by `vmimport_role_name` and
  `jumphost_instance_profile_name` carry the same permissions.
- Node login is `node_username` with `su -`; the image has no sudo.
- `rke2_token` lives in state through `user_data`: treat state as secret.
- The `build_bucket` output is as sensitive as state.

## Cost notes

- One NAT gateway plus per-GB processing; S3 traffic bypasses it.
- Two NLBs, billed hourly plus per-GB and per-connection processing.
- GPU instance types are expensive and need a vCPU quota increase first
  ([aws.md](../../docs/providers/aws.md#gpu-quota-and-drivers)).

## Scripts

- `modules/aws/scripts/wait-for-raw.sh`: blocks the apply until the raw image is in S3
  (see above).
- `modules/aws/scripts/check-and-reserve.sh`: reserves GPU capacity before an apply
  ([aws.md](../../docs/providers/aws.md#gpu-quota-and-drivers)).
- `tools/leftovers/aws.sh <cluster_name> --region <region>`: read-only check after a
  destroy; `deploy.sh --destroy` prints the command
  ([aws.md](../../docs/providers/aws.md#tags-and-leftovers)).

## Inputs and outputs

Generated by `make docs`; do not edit between the markers.

<!-- BEGIN_TF_DOCS -->
## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| admin\_cidrs | CIDRs allowed to reach the jumphost and nodes over SSH. No default: an empty list locks everyone out. | `list(string)` | n/a | yes |
| aif\_release | AI Factory release: a manifest URL (http:// or https://), or a version X.Y.Z[-pre] resolved to the SUSE/aif tag aif-operator-<version>. | `string` | `"2.4.0"` | no |
| api\_cidrs | CIDRs allowed to reach the public Kubernetes API listener on 6443. Narrow it to keep kubectl access off the internet. | `list(string)` | <pre>[<br/>  "0.0.0.0/0"<br/>]</pre> | no |
| api\_host | DNS name of the RKE2 API, added to the API server certificate SANs. Null derives a provider default. | `string` | `null` | no |
| appco\_password | Application Collection password or token, paired with appco\_username. | `string` | `null` | no |
| appco\_registry | Registry host used by the Application Collection image pull secret. | `string` | `"dp.apps.rancher.io"` | no |
| appco\_username | Application Collection username. Required with local-path-provisioner or suse-storage; recommended with aif-operator so it can pull its workloads right after deployment. | `string` | `null` | no |
| cluster\_name | Prefix of resource names and node hostnames (<cluster\_name>-cp-NN, <cluster\_name>-<pool>-NN). | `string` | `"suse-ai-factory"` | no |
| components | AI Factory Helm charts to enable. Rendered in canonical order, not the order given. | `list(string)` | <pre>[<br/>  "rancher",<br/>  "gpu-operator",<br/>  "local-path-provisioner",<br/>  "aif-operator"<br/>]</pre> | no |
| control\_plane\_count | Number of control-plane nodes: 1 (single node, no etcd quorum) or odd and at least 3. Growing from 1 only adds nodes. | `number` | `3` | no |
| control\_plane\_disk\_size\_gb | Root disk size in GB of the control-plane nodes. Null uses the provider default; providers whose plans fix the disk reject a value. | `number` | `null` | no |
| control\_plane\_instance\_type | Machine type, flavor or plan of the control-plane nodes. Null uses the provider default (about 4 vCPU / 16 GiB). | `string` | `null` | no |
| control\_plane\_public\_ip | Give control-plane nodes a public IP. Not needed for access or egress on providers with NAT; providers that never assign one reject true. | `bool` | `false` | no |
| core\_platform\_override | Beta workaround: flatten the release manifest into a core platform manifest pinning these images; null disables it. See docs/workarounds.md. | <pre>object({<br/>    os_image_base      = string<br/>    os_image_iso       = string<br/>    kubernetes_version = string<br/>    kubernetes_image   = string<br/>  })</pre> | <pre>{<br/>  "kubernetes_image": "registry.suse.com/elemental/rke2/rke2-tar:1.35.6_rke2r1-9.1",<br/>  "kubernetes_version": "v1.35.6+rke2r1",<br/>  "os_image_base": "registry.suse.com/beta/uc/base-os-kernel-default:16.1-73.2",<br/>  "os_image_iso": "registry.suse.com/beta/uc/base-os-kernel-default-iso:16.1-73.3"<br/>}</pre> | no |
| deploy\_nodes | Provision control-plane, worker and GPU nodes. false builds the image only and creates no nodes. | `bool` | `true` | no |
| elemental\_image | Container image that runs `elemental customize` on the build host. | `string` | `"registry.suse.com/beta/uc/elemental:3.1.0-6.5"` | no |
| etcd\_unsafe\_no\_fsync | DANGEROUS: disables fsync in etcd (etcd --unsafe-no-fsync), so a host crash or power loss can corrupt etcd and lose the cluster. Only for throwaway clusters on disks too slow for etcd. | `bool` | `false` | no |
| extra\_manifests\_dir | Directory of Kubernetes manifests (*.yaml, *.yml) to bundle into the Elemental image. Applied once at first boot. | `string` | `null` | no |
| fips | Set cryptoPolicy: fips in install.yaml. Every node must be FIPS-ready. | `bool` | `false` | no |
| gpu\_driver\_repository | Registry path of the precompiled NVIDIA driver container. Experimental default; see docs/workarounds.md. | `string` | `"registry.opensuse.org/home/eminguez/branches/home/avicenzi/nvidia-for-bci-161/containerfile/third-party/nvidia"` | no |
| gpu\_driver\_version | NVIDIA driver branch of the precompiled driver container; must exist under gpu\_driver\_repository. | `string` | `"615"` | no |
| gpu\_pools | GPU worker pools keyed by pool name. instance\_type is the provider's type, flavor or plan; kind is vm or bare\_metal; fields a provider does not support must be null. | <pre>map(object({<br/>    instance_type = string<br/>    count         = optional(number, 1)<br/>    disk_size_gb  = optional(number)<br/>    zone          = optional(string)<br/>    public_ip     = optional(bool, false)<br/>    kind          = optional(string, "vm")<br/>    placement     = optional(string)<br/>  }))</pre> | `{}` | no |
| image\_disk\_size | Size of the raw image elemental builds (install.yaml raw.diskSize). | `string` | `"8G"` | no |
| image\_id | Existing image (AMI or snapshot) to boot instead of building one. Null builds the image. Providers with per-zone images use image\_ids. | `string` | `null` | no |
| image\_rebuild | Rebuild counter mixed into the image build hash. deploy.sh --rebuild bumps it in rebuild.auto.tfvars.json; do not set it by hand unless you know why. | `number` | `0` | no |
| ingress\_cidrs | CIDRs allowed to reach the ingress on 80/443, which serves the Rancher UI. Narrow it for clusters that are not public. | `list(string)` | <pre>[<br/>  "0.0.0.0/0"<br/>]</pre> | no |
| ingress\_controller | RKE2 ingress-controller setting. Only traefik adds a HelmChartConfig. | `string` | `"traefik"` | no |
| ingress\_domain | A domain with a wildcard DNS record (`*.<domain>`) pointing at the ingress: a CNAME to the load balancer DNS name on aws, an A record to the ingress IP elsewhere. Hostnames become rancher.<domain>, obs.<domain> and neuvector.<domain>; null keeps the defaults. | `string` | `null` | no |
| jumphost\_disk\_size\_gb | Root disk size in GB of the jumphost. Null uses the provider default; providers whose plans fix the disk reject a value. | `number` | `null` | no |
| jumphost\_image | OS image (AMI, image name or OS ID) of the jumphost. Null uses the provider default (an openSUSE Leap image). | `string` | `null` | no |
| jumphost\_instance\_profile\_name | Name of a pre-created instance profile for the build host. Set together with vmimport\_role\_name; null makes the module create both. | `string` | `null` | no |
| jumphost\_instance\_type | Machine type, flavor or plan of the jumphost that builds the image and serves as SSH bastion. Null uses the provider default. | `string` | `null` | no |
| jumphost\_username | Login user of the jumphost. Empty makes the jumphost root-only. | `string` | `"suse"` | no |
| keep\_build\_artifacts | Keep the intermediate build artifacts (raw image, build disks) after the image is registered. No effect on vultr, which builds on the jumphost, nor on gcp, which keeps the build disk and snapshot until the next build or destroy. | `bool` | `false` | no |
| node\_user\_password\_hash | Crypt hash for node\_username. | `string` | n/a | yes |
| node\_username | Unprivileged login account created on every node. | `string` | `"suse"` | no |
| nvidia\_api\_key | NVIDIA NGC API key. Optional, recommended with aif-operator; unset omits the nvidia credentials block. | `string` | `null` | no |
| nvidia\_username | NGC username paired with nvidia\_api\_key; NGC uses the literal $oauthtoken for API-key auth. | `string` | `"$oauthtoken"` | no |
| observability\_admin\_password | SUSE Observability admin password; a random one is generated when null. | `string` | `null` | no |
| observability\_allowed\_origins | Extra CORS origins allowed by the SUSE Observability server, for example remote Rancher URLs. The local Rancher URL is added automatically. | `list(string)` | `[]` | no |
| observability\_bootstrap\_token | SUSE Observability service token used by agents and the Rancher plugin. Generated when null with observability-server; required for observability-agent and observability-plugin without a local server. | `string` | `null` | no |
| observability\_ca\_pem | PEM CA certificate of the remote SUSE Observability server (the observability output ca\_pem). Required with observability\_server\_url. | `string` | `null` | no |
| observability\_hostname | Hostname of the SUSE Observability ingress (observability-server). Null selects an sslip.io name from the ingress address. | `string` | `null` | no |
| observability\_license\_key | SUSE Observability license key. Required with observability-server. | `string` | `null` | no |
| observability\_opensearch\_credentials | OpenSearch username and password for the collector elasticsearch receiver. Null disables the receiver. | <pre>object({<br/>    username = string<br/>    password = string<br/>  })</pre> | `null` | no |
| observability\_server\_url | HTTPS URL of a remote SUSE Observability server. Required for observability-agent and observability-plugin without observability-server; must be null with it. | `string` | `null` | no |
| observability\_sizing\_profile | SUSE Observability sizing profile (trial, 10-nonha, 20-nonha, 50-nonha, 100-nonha, 150-ha, 250-ha, 500-ha or 4000-ha). Used with observability-server. | `string` | `"trial"` | no |
| observability\_suse\_ai\_namespace | Namespace of the SUSE AI workloads whose metrics the observability-agent collector scrapes. | `string` | `"suse-private-ai"` | no |
| permit\_root\_ssh | Allow SSH logins as root and install ssh\_authorized\_keys for it. Debug toggle. | `bool` | `false` | no |
| private\_subnet\_ids | Existing private subnets of vpc\_id keyed by zone suffix, with a default route that is not an internet gateway (NAT gateway, transit gateway): nodes and internal NLB. Required with vpc\_id; empty zones defaults to its keys. | `map(string)` | `{}` | no |
| public\_subnet\_ids | Existing public subnets of vpc\_id keyed by zone suffix ("a", "b"), routed to an internet gateway: jumphost and public NLB. Required with vpc\_id. | `map(string)` | `{}` | no |
| rancher\_bootstrap\_password | Rancher initial admin password; a random one is generated when null. | `string` | `null` | no |
| rancher\_hostname | Hostname of the Rancher ingress. Null selects a provider-specific default. | `string` | `null` | no |
| region | Provider region or location. Required by providers that have no region default; the provider module checks it. | `string` | `null` | no |
| registry\_configs | Per-registry auth and TLS for registries.yaml, keyed by the mirror host (host or host:port). ca\_pem is written next to the file and referenced as its ca\_file. | <pre>map(object({<br/>    username             = optional(string)<br/>    password             = optional(string)<br/>    ca_pem               = optional(string)<br/>    insecure_skip_verify = optional(bool, false)<br/>  }))</pre> | `{}` | no |
| registry\_mirrors | Containerd mirrors written to /etc/rancher/rke2/registries.yaml, keyed by upstream registry host ("*" matches every host). For private or air-gapped registries; Helm chart repositories are not redirected. | <pre>map(object({<br/>    endpoints = list(string)<br/>    rewrite   = optional(map(string), {})<br/>  }))</pre> | `{}` | no |
| root\_password\_hash | Crypt hash for the root account (for example from `openssl passwd -6`). | `string` | n/a | yes |
| security\_admin\_password | NeuVector admin password for the security-management and security-downstream components; a random one is generated when null. | `string` | `null` | no |
| security\_hostname | Hostname of the NeuVector Manager ingress (security-management). Null selects an sslip.io name from the ingress address. | `string` | `null` | no |
| security\_join\_token | NeuVector federation join token (a lowercase UUID). Required with security-downstream; generated when null with security-management. | `string` | `null` | no |
| security\_primary\_endpoint | Federation endpoint of the primary NeuVector cluster as host or host:port (port defaults to 443). Required with security-downstream. | `string` | `null` | no |
| security\_rancher\_url | Rancher URL (https://...) used for NeuVector Rancher SSO. Null uses the local Rancher when rancher is enabled, otherwise SSO is off. | `string` | `null` | no |
| ssh\_authorized\_keys | SSH public keys for node\_username, and for root when permit\_root\_ssh is set. | `list(string)` | n/a | yes |
| suse\_registry\_password | SUSE registry password, paired with suse\_registry\_username. | `string` | `null` | no |
| suse\_registry\_username | SUSE registry username. Optional, set together with suse\_registry\_password; recommended with aif-operator. | `string` | `null` | no |
| suse\_storage\_nodes | Where the suse-storage (Longhorn) disks live: roles (control\_plane, worker for all worker\_pools, gpu for all gpu\_pools) and/or pool names, e.g. ["control\_plane", "storage"]. At least three such nodes are required. | `list(string)` | <pre>[<br/>  "control_plane"<br/>]</pre> | no |
| sysext\_image\_overrides | Beta workaround: per-extension OCI image overrides written into the release manifest, keyed by extension name. See docs/workarounds.md. | `map(string)` | <pre>{<br/>  "suse-storage": "registry.suse.com/beta/uc/longhorn:5.279-4.13"<br/>}</pre> | no |
| tags | Extra tags or labels on every resource that supports them. Keys must not use the elemental- prefix, which the module manages. | `map(string)` | `{}` | no |
| vmimport\_role\_name | Name of a pre-created IAM role for the snapshot import (docs/providers/aws.md#pre-created-iam). Set together with jumphost\_instance\_profile\_name; null makes the module create both. | `string` | `null` | no |
| vpc\_cidr | IPv4 CIDR of the cluster network, from which subnets are derived; null uses the provider default. Must not overlap the RKE2 cluster (10.42.0.0/16) or service (10.43.0.0/16) CIDRs. | `string` | `null` | no |
| vpc\_id | ID of an existing VPC in region to deploy into instead of creating one. Requires public\_subnet\_ids and private\_subnet\_ids; vpc\_cidr must be null or equal to the VPC primary CIDR. | `string` | `null` | no |
| vpc\_mtu | MTU of the cluster network interfaces; the pod MTU is derived from it. Null uses the provider default. | `number` | `null` | no |
| worker\_pools | Worker pools without GPUs keyed by pool name, with the same fields as gpu\_pools. Hostnames are <cluster\_name>-<pool>-NN, so keys must not collide with gpu\_pools keys. | <pre>map(object({<br/>    instance_type = string<br/>    count         = optional(number, 1)<br/>    disk_size_gb  = optional(number)<br/>    zone          = optional(string)<br/>    public_ip     = optional(bool, false)<br/>    kind          = optional(string, "vm")<br/>    placement     = optional(string)<br/>  }))</pre> | `{}` | no |
| zones | Zones the cluster spans, suffixes or full names as the provider expects (for example ["a", "b"] or ["europe-west4-a"]); control planes are spread round-robin. Empty uses the provider default; providers without zones accept at most one entry. | `list(string)` | `[]` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| api\_host | Hostname of the Kubernetes API for kubectl: api\_host when set, else the public NLB DNS name (6443 open to api\_cidrs). |
| api\_vip | Static private IPv4 of the internal NLB, baked into every node's config as network.apiVIP. |
| build\_status | Where the image build is followed while it runs; null once the AMI exists or when image\_id is set. |
| cluster\_name | Cluster name, the prefix of resource names and node hostnames. |
| egress\_ips | Public source IPs of cluster egress: the NAT gateway Elastic IP. With vpc\_id, the public IPs of the NAT gateways the private subnets route through (empty for other egress paths). |
| image | Image build\_id and the AMI ID keyed by region. The map is empty while the AMI does not exist. |
| ingress\_endpoint | HTTPS URL of the public ingress NLB. Null when ingress\_controller is "none". |
| jumphost | Build host and SSH bastion into the private nodes; ssh\_user is root when jumphost\_username is empty. The IPs are null when image\_id is set. |
| kubernetes\_api\_endpoint | Kubernetes API URL, https://<api\_host>:6443. |
| network | VPC CIDR and the CIDRs of all subnets (public first, then private, one per zone). |
| next\_steps | Human-readable hints for reaching the cluster after the apply. |
| nodes | Cluster nodes keyed by hostname. Empty when deploy\_nodes is false. |
| observability | SUSE Observability URL, CA certificate and OTLP endpoints. Null when observability-server is not enabled. |
| observability\_credentials | SUSE Observability admin password and bootstrap token. Null when observability-server is not enabled. |
| provider | Provider name, for tools that dispatch on it. |
| provider\_details | AWS-only data: vpc\_id, subnet ids, internal\_api\_host (the nodes' API name), build\_bucket (as sensitive as state) and ami\_name. |
| rancher\_bootstrap\_password | Rancher's initial admin password. Null when "rancher" is not in components. |
| rancher\_hostname | Hostname of the Rancher ingress. Null when "rancher" is not in components. |
| rancher\_url | Rancher UI URL. Null when "rancher" is not in components. |
| region | AWS region of the cluster. |
| security | SUSE Security (NeuVector): role, Manager URL and CA (management only) and federation endpoint. Null when neither security component is enabled. |
| security\_credentials | SUSE Security admin password and federation join token. Null when neither security component is enabled. |
<!-- END_TF_DOCS -->
