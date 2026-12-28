# Azure Network Baseline

The application subnet needs to reach PostgreSQL. The management subnet doesn’t. This Terraform project defines that boundary with a separate network security group for each subnet.

[Terraform configuration](main.tf) · [Plan tests](network.tftest.hcl)

## Network design

![Development VNet with three subnets. Only application to data traffic on TCP 5432 is allowed inbound.](https://github.com/karan0110k/azure-network-baseline/raw/main/network-design.svg)

[Open full-size diagram](https://github.com/karan0110k/azure-network-baseline/raw/main/network-design.svg)

| Subnet | Development CIDR | Allowed inbound traffic |
| --- | --- | --- |
| Management | `10.42.1.0/24` | None |
| Application | `10.42.2.0/24` | None |
| Data | `10.42.3.0/24` | TCP 5432 from the application subnet only |

Each NSG denies new inbound traffic at priority 4000, ahead of Azure’s default virtual network and load balancer rules. The data NSG adds one higher-priority exception at 100 for TCP 5432 from the application subnet. This also blocks new connections between hosts on the same subnet unless explicitly allowed.

Default outbound access is disabled. There is no outbound firewall policy. The configuration defines network infrastructure only, so the diagram shows the permitted path to a future database.

## Test locally

I used Terraform’s mock AzureRM provider to check the plan without paying for a running Azure environment. All seven tests passed locally with Terraform 1.15.5 and AzureRM 4.81.0. The tests verify planned settings. Live Azure connectivity remains untested.

```sh
git clone https://github.com/karan0110k/azure-network-baseline.git
cd azure-network-baseline
terraform fmt -check -recursive
terraform init -backend=false -input=false -lockfile=readonly
terraform validate
terraform test
```

The tests check development address allocation and traffic rules, production naming and addressing, and resource-group Reader access. Four negative cases reject a non-private range, a misaligned network, an invalid environment and a malformed group ID.

## Configuration

| Input | What to supply |
| --- | --- |
| environment | dev, stage or prod |
| network_cidr | Private IPv4 /16 on a network boundary |
| project | Resource prefix, defaults to atlas |
| location | Azure region, defaults to centralindia |
| reader_group_id | Optional Entra group object ID. Omit it to create no role assignments. |

The [development](dev.tfvars.example) and [production](prod.tfvars.example) examples use different address ranges. Keep state separate for each environment. Fixed subnet indices preserve the existing addresses when another tier is added.

The module exports the resource group name, subnet address ranges and subnet IDs. The subnet ID output depends on the NSG associations.
