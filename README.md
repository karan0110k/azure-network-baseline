# Azure landing zone · Network baseline

A Terraform module for the network layer of an Azure application landing zone. It creates a resource group and a virtual network with three subnet tiers. Each tier gets its own network security group (NSG). The only explicit inbound exception allows application clients to reach the data subnet on TCP port 5432.

**Project status** — Validated locally with Terraform 1.15.5 and AzureRM 4.81.0. All seven tests use a mock provider and plan only. No Azure deployment or live connectivity test has been performed.

## Network layout

The development example uses the following address plan.

```mermaid
flowchart LR
  subgraph RG["rg-atlas-dev"]
    subgraph VNET["vnet-atlas-dev · 10.42.0.0/16"]
      M["Management · 10.42.1.0/24"]
      A["Application · 10.42.2.0/24"]
      D["Data · 10.42.3.0/24"]
      A -->|TCP 5432| D
    end
  end
  G["Optional Entra group"] -.->|Reader| RG
```

| Destination | New inbound connections | Purpose |
| --- | --- | --- |
| Management | Deny all | Reserved for future administration services |
| Application | Deny all | Private client workloads |
| Data | Allow TCP 5432 from the application subnet, deny the rest | Example PostgreSQL access policy |

The data exception has priority 100. A catch-all deny at 4000 precedes the default Azure inbound rules, including the virtual network and load balancer rules. The restriction also affects same-subnet traffic. NSGs are stateful, so reply traffic for allowed connections does not need a reverse rule.

All three subnets disable default outbound access. This setting does not replace an egress firewall. The module defines no explicit outbound deny, NAT gateway, public IP, VM or database. Adding a load balancer or workloads that require internet access would require a separate network design and tests.

## Run the checks

From the project directory, use Terraform 1.15 or later in the 1.x series. Initialization downloads the pinned provider and verifies its checksums. The tests require no Azure login, subscription, remote backend or secrets.

```sh
terraform fmt -check -recursive
terraform init -backend=false -input=false -lockfile=readonly
terraform validate
terraform test
```

Expected result: **7 passed, 0 failed**. The test suite checks development subnet allocation and ingress rules, production naming and addressing, and optional Reader scope. Four negative cases reject public address space, host bits, unsupported environments and malformed group IDs. Mock plans validate the intended resource configuration. Azure policy, actual permissions, routing and packet flow remain unverified.

## Configuration

| Input | Default or example | Details |
| --- | --- | --- |
| `environment` | Required | `dev`, `stage` or `prod` |
| `network_cidr` | Required | Aligned private IPv4 /16 |
| `project` | `atlas` | Lowercase resource prefix |
| `location` | `centralindia` | Azure region |
| `reader_group_id` | `null` | Optional Entra group object ID for Reader on this resource group only |

See [development](dev.tfvars.example) and [production](prod.tfvars.example) for separate, non-overlapping examples. The example files are never loaded automatically. In a real environment, use separate state per environment and check address ranges against connected networks. Changing the environment name alone does not isolate state.

Fixed subnet indices keep addresses stable when a tier is added. Outputs expose `resource_group_name`, `subnet_cidrs` and `subnet_ids` for downstream modules. The ID output depends on NSG associations. Automatic Azure resource provider registration is disabled.

## Scope

This is an application network foundation. A full enterprise landing zone also needs subscription governance, identity controls, policy, logging and shared connectivity. The examples use synthetic values and contain no employer configuration.
