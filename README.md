# Azure Network Baseline

The application subnet needs to reach PostgreSQL. The management subnet doesn’t. This Terraform project defines that boundary with a separate network security group for each subnet.

[Terraform configuration](https://github.com/karan0110k/azure-network-baseline/blob/feature/azure-network-baseline/main.tf) · [Plan tests](https://github.com/karan0110k/azure-network-baseline/blob/feature/azure-network-baseline/network.tftest.hcl) · [All project files](https://github.com/karan0110k/azure-network-baseline/tree/feature/azure-network-baseline)

## Network design

```mermaid
flowchart LR
  subgraph V["Development VNet · 10.42.0.0/16"]
    M["Management · 10.42.1.0/24"]
    A["Application · 10.42.2.0/24"]
    D["Data · 10.42.3.0/24"]
    A -->|TCP 5432| D
  end
```

Each NSG denies new inbound traffic at priority 4000, ahead of Azure’s default virtual network and load balancer rules. The data NSG adds one higher-priority exception at 100 for TCP 5432 from the application subnet. This also blocks new connections between hosts on the same subnet unless explicitly allowed.

Default outbound access is disabled. There is no outbound firewall policy. The configuration defines network infrastructure only, so the diagram shows the permitted path to a future database.

## Test locally

I used Terraform’s mock AzureRM provider to check the plan without paying for a running Azure environment. All seven tests passed locally with Terraform 1.15.5 and AzureRM 4.81.0. The tests verify planned settings. Live Azure connectivity remains untested.

```sh
git clone --branch feature/azure-network-baseline https://github.com/karan0110k/azure-network-baseline.git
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

The [development](https://github.com/karan0110k/azure-network-baseline/blob/feature/azure-network-baseline/dev.tfvars.example) and [production](https://github.com/karan0110k/azure-network-baseline/blob/feature/azure-network-baseline/prod.tfvars.example) examples use different address ranges. Keep state separate for each environment. Fixed subnet indices preserve the existing addresses when another tier is added.

The module exports the resource group name, subnet address ranges and subnet IDs. The subnet ID output depends on the NSG associations.
