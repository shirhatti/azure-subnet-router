# Azure Subnet Router

Automated deployment scripts for creating Tailscale subnet routers in Azure, providing secure access to Azure resources and exit node capabilities.

## Overview

This repository contains scripts and documentation for deploying cost-efficient ARM64-based Tailscale subnet routers in Azure. These routers provide secure mesh VPN connectivity to Azure resources without requiring public IPs or expensive NAT gateways.

## Features

- **Cost-Efficient**: Uses ARM64 VMs (~$5.84/month) with no public IP required
- **Automated Deployment**: Cloud-init based deployment with zero manual configuration
- **Secure by Default**: SSH access only via Tailscale after initial setup
- **Exit Node Capable**: Can route internet traffic through Azure
- **Split DNS**: Advertises Azure DNS (168.63.129.16) for proper name resolution

## Quick Start

### Prerequisites

- Azure CLI (`az`) installed and authenticated
- 1Password CLI (`op`) installed and authenticated
- Tailscale account with admin access
- Existing Azure VNet and subnet

### Deploy a Subnet Router

```bash
# Deploy West US 3 router
./scripts/create-westus3.sh

# Wait 1-2 minutes for cloud-init to complete
# Approve routes in Tailscale admin panel

# Lock down SSH access (removes public SSH)
./scripts/lockdown-ssh.sh westus3

# Access via Tailscale
ssh azureuser@azure-router-westus3
```

## Scripts

### `create-westus3.sh`

Creates an ARM64 VM in West US 3 with:
- Tailscale subnet router configuration
- Advertised routes for VNet CIDR and Azure DNS
- IP forwarding enabled
- UDP GRO optimization
- Exit node capability

Requires 1Password items:
- `op://Azure/Subnet-router/public key` - SSH public key
- `op://Azure/Tailscale Auth Key/credential` - Tailscale auth key

### `lockdown-ssh.sh`

Removes public SSH access after confirming Tailscale connectivity:
```bash
./scripts/lockdown-ssh.sh westus3
```

## Architecture

### Network Topology

```
┌─────────────────────────────────────────────────────────────────┐
│                        Tailscale Network                         │
│                      (100.64.0.0/10 CGNAT)                      │
│                                                                  │
│  ┌──────────────────┐  ┌──────────────────┐  ┌───────────────┐│
│  │ Local Devices    │  │ Homelab          │  │ Azure Routers ││
│  │ - polaris        │  │ 100.78.37.20     │  │               ││
│  │   100.66.178.101 │  │ (exit node)      │  │ - westus3     ││
│  └──────────────────┘  └──────────────────┘  │   100.112.92.35││
│                                               │ - india (old)  ││
│                                               │   100.93.73.58 ││
│                                               └───────────────┘│
└─────────────────────────────────────────────────────────────────┘
                                    │
                                    │ Advertised Routes
                                    ▼
┌─────────────────────────────────────────────────────────────────┐
│                         Azure Cloud                              │
│                                                                  │
│  ┌────────────────────────────────────────────────────────────┐ │
│  │ West US 3 Region                                           │ │
│  │                                                            │ │
│  │  ┌──────────────────────────────────────────────────────┐ │ │
│  │  │ coder-vnet (10.4.0.0/16)                             │ │ │
│  │  │                                                      │ │ │
│  │  │  ┌─────────────────────────────────────────────────┐│ │ │
│  │  │  │ router-subnet (10.4.2.0/24)                     ││ │ │
│  │  │  │                                                 ││ │ │
│  │  │  │  azure-router-westus3                           ││ │ │
│  │  │  │  - Private IP: 10.4.2.4                         ││ │ │
│  │  │  │  - Tailscale IP: 100.112.92.35                  ││ │ │
│  │  │  │  - DNS: westus3.azure.shirhatti.com             ││ │ │
│  │  │  │  - No public IP (default outbound only)         ││ │ │
│  │  │  │  - VM Size: Standard_B2pts_v2 (ARM64, 1GB RAM) ││ │ │
│  │  │  └─────────────────────────────────────────────────┘│ │ │
│  │  │                                                      │ │ │
│  │  │  ┌─────────────────────────────────────────────────┐│ │ │
│  │  │  │ default subnet (other resources)                ││ │ │
│  │  │  │  - coder-postgres (PostgreSQL)                  ││ │ │
│  │  │  └─────────────────────────────────────────────────┘│ │ │
│  │  └──────────────────────────────────────────────────────┘ │ │
│  └────────────────────────────────────────────────────────────┘ │
│                                                                  │
│  ┌────────────────────────────────────────────────────────────┐ │
│  │ West US 2 Region                                           │ │
│  │                                                            │ │
│  │  ┌──────────────────────────────────────────────────────┐ │ │
│  │  │ vpngateway-vnet (10.0.0.0/16)                        │ │ │
│  │  │  - VPN Gateway for on-premises connectivity          │ │ │
│  │  │  - Peered with coder-vnet                            │ │ │
│  │  └──────────────────────────────────────────────────────┘ │ │
│  └────────────────────────────────────────────────────────────┘ │
│                                                                  │
│  ┌────────────────────────────────────────────────────────────┐ │
│  │ Central India Region                                       │ │
│  │                                                            │ │
│  │  ┌──────────────────────────────────────────────────────┐ │ │
│  │  │ subnet-router-india-vnet (10.3.0.0/16)               │ │ │
│  │  │                                                      │ │ │
│  │  │  subnet-router-india (old, offline 108+ days)       │ │ │
│  │  │  - Private IP: 10.3.x.x                             │ │ │
│  │  │  - Tailscale IP: 100.93.73.58                       │ │ │
│  │  │  - Peered with coder-vnet                           │ │ │
│  │  └──────────────────────────────────────────────────────┘ │ │
│  └────────────────────────────────────────────────────────────┘ │
└─────────────────────────────────────────────────────────────────┘
```

## Network Components

### Tailscale Overlay Network

- **Network**: 100.64.0.0/10 (Tailscale CGNAT range)
- **Purpose**: Secure mesh VPN connecting all devices
- **DNS**: MagicDNS enabled (*.ts.net domains)

### Azure Virtual Networks

#### 1. West US 3 - coder-vnet (10.4.0.0/16)

Primary VNet for application workloads.

**Subnets:**
- `router-subnet` (10.4.2.0/24) - Tailscale subnet router
- `default` - Application resources (Coder, PostgreSQL, etc.)

**VNet Peerings:**
- ✅ Peered with `vpngateway-vnet` (West US 2)
- ✅ Peered with `subnet-router-india-vnet` (Central India)

#### 2. West US 2 - vpngateway-vnet (10.0.0.0/16)

VPN gateway for on-premises connectivity.

**Purpose:**
- Site-to-site VPN termination
- Gateway subnet for VPN Gateway resource

**VNet Peerings:**
- ✅ Peered with `coder-vnet` (West US 3)

#### 3. Central India - subnet-router-india-vnet (10.3.0.0/16)

Legacy subnet router VNet (mostly inactive).

**Status:** Offline for 108+ days

**VNet Peerings:**
- ✅ Peered with `coder-vnet` (West US 3)

### Tailscale Subnet Routers

#### West US 3 Router (Active)

**VM Details:**
- **Name**: azure-router-westus3
- **Hostname**: westus3.azure.shirhatti.com
- **VM Size**: Standard_B2pts_v2 (ARM64, 2 vCPU, 1GB RAM)
- **OS**: Ubuntu 24.04 LTS ARM64 Minimal
- **Cost**: ~$5.84/month

**Network Configuration:**
- **Private IP**: 10.4.2.4
- **Tailscale IP**: 100.112.92.35
- **Public IP**: None (using Azure default outbound connectivity)
- **Subnet**: router-subnet (10.4.2.0/24) in coder-vnet

**Tailscale Configuration:**
- **Advertised Routes**:
  - 10.4.0.0/16 (coder-vnet)
  - 168.63.129.16/32 (Azure DNS)
- **Tags**: tag:azure
- **Exit Node**: Enabled
- **Features**:
  - Accept routes from other subnet routers
  - DNS: accept-dns=false (use Azure DNS)
  - SNAT: snat-subnet-routes=true (required for Azure DNS to respond to queries from Tailscale clients)
  - UDP GRO forwarding optimized

**Security:**
- SSH access only via Tailscale (NSG blocks public SSH)
- IP forwarding enabled (net.ipv4.ip_forward=1, net.ipv6.conf.all.forwarding=1)
- NSG rules:
  - Allow UDP 41641 inbound (Tailscale direct connections)
  - Public SSH blocked (default-allow-ssh removed)

**Cloud-init Configuration:**
- Automatic Tailscale installation
- IP forwarding configuration
- UDP GRO optimization
- Automatic connection to Tailscale network

#### Central India Router (Inactive)

**VM Details:**
- **Name**: subnet-router-india
- **Tailscale IP**: 100.93.73.58
- **Status**: Offline (last seen 108+ days ago)
- **Advertised Routes**: 10.3.0.0/16

**Note**: This router can be replaced using the same pattern as westus3.

### Azure DNS

**Zone**: azure.shirhatti.com (Resource Group: prox)

**Records:**
- `westus3.azure.shirhatti.com` → 100.112.92.35 (Tailscale IP)

**Purpose**: Provides friendly DNS names for Tailscale resources

## Routing and Connectivity

### Advertised Routes to Tailscale

From **azure-router-westus3**:
- `10.4.0.0/16` - Access to all resources in coder-vnet (West US 3)
- `168.63.129.16/32` - Azure DNS server for split DNS

### VNet Peering Routes

**West US 3 ↔ West US 2:**
- coder-vnet (10.4.0.0/16) ↔ vpngateway-vnet (10.0.0.0/16)

**West US 3 ↔ Central India:**
- coder-vnet (10.4.0.0/16) ↔ subnet-router-india-vnet (10.3.0.0/16)

### Traffic Flow Examples

#### 1. Access Azure Resource from Tailscale Device

```
Local Device (polaris) → Tailscale Network → azure-router-westus3 → coder-vnet → Resource
100.66.178.101                               100.112.92.35           10.4.2.4    10.4.x.x
```

#### 2. Exit Node Traffic (Route through Azure)

```
Local Device → Tailscale → azure-router-westus3 → Azure Default Outbound → Internet
                           (exit node)              (NAT)
```

#### 3. Azure Resource to On-Premises (via VPN)

```
coder-vnet Resource → VNet Peering → vpngateway-vnet → VPN Gateway → On-Premises
10.4.x.x              10.0.0.0/16
```

## Security Configuration

### Network Security Groups (NSG)

**azure-router-westus3NSG:**
- **Inbound Rules:**
  - Allow UDP 41641 from * (Tailscale direct connections)
  - Default Azure rules (deny all other inbound)
- **Outbound Rules:**
  - Default Azure rules (allow all outbound)

**Note**: Public SSH (TCP 22) rule was removed after Tailscale configuration

### SSH Access

**Access Method**: Tailscale only

**Connection:**
```bash
ssh azureuser@azure-router-westus3
# or
ssh azureuser@westus3.azure.shirhatti.com
```

**1Password SSH Agent Configuration:**
Priority order in `~/.config/1Password/ssh/agent.toml`:
1. Azure Subnet-router key (ghypo2zz52nneykzfxi63a5pdq)
2. Private vault keys
3. Other Azure vault keys

### Firewall Rules

**IP Forwarding:**
- IPv4: Enabled (net.ipv4.ip_forward=1)
- IPv6: Enabled (net.ipv6.conf.all.forwarding=1)

**Tailscale Firewall:**
- Trusted interface: tailscale0
- UDP port: 41641 (Tailscale coordination)

## Cost Breakdown

### West US 3 Router
- **VM**: Standard_B2pts_v2 ARM64 - ~$5.84/month
- **Public IP**: $0 (removed, using default outbound)
- **VNet Peering**: Minimal data transfer costs
- **Total**: ~$5.84/month + minimal data transfer

### Potential Optimizations
- NAT Gateway: ~$33/month + $0.045/GB (would remove Azure warning, but not needed)
- Larger VM: Could upgrade if more memory needed for Tailscale kexec operations

## Maintenance

### Accessing Routers

**West US 3:**
```bash
ssh azureuser@azure-router-westus3
# or
ssh azureuser@westus3.azure.shirhatti.com
```

### Checking Tailscale Status

```bash
ssh azureuser@azure-router-westus3 "tailscale status"
```

### Updating Configuration

For cloud-init based deployments, changes require VM recreation:
1. Update `scripts/create-westus3.sh`
2. Delete and recreate VM
3. Approve routes in Tailscale admin panel

### Locking Down SSH

After Tailscale is confirmed working:
```bash
./scripts/lockdown-ssh.sh westus3
```

This removes the default-allow-ssh NSG rule.

## Future Enhancements

### Potential Additions

1. **Replace India Router**: Use same pattern as West US 3
   - ARM64 VM for cost efficiency
   - Cloud-init based deployment
   - Same Tailscale configuration pattern

2. **Additional Regions**: Replicate pattern for other Azure regions
   - Use same scripts with different parameters
   - Add DNS records in azure.shirhatti.com

3. **Monitoring**: Add Azure Monitor alerts for:
   - VM availability
   - Tailscale connectivity
   - Network performance

4. **Backup**: Automate VM configuration backups
   - Cloud-init scripts are already version controlled
   - No state to backup (stateless configuration)

## Troubleshooting

### SSH Connection Issues

**Problem**: "Too many authentication failures"
**Solution**: 1Password agent priority configured in `agent.toml`

### Tailscale Not Connecting

**Check cloud-init status:**
```bash
ssh azureuser@<public-ip> "cloud-init status"
ssh azureuser@<public-ip> "sudo tail /var/log/cloud-init-output.log"
```

**Common issues:**
- Tag permissions (ensure tag:azure is allowed in ACL)
- Auth key expired (generate new one from 1Password)

### Route Advertisement Not Working

**Check IP forwarding:**
```bash
ssh azureuser@azure-router-westus3 "sysctl net.ipv4.ip_forward"
```

**Approve routes in Tailscale admin panel:**
- Navigate to Machines → azure-router-westus3
- Approve advertised subnet routes

## References

- **Tailscale Documentation**: https://tailscale.com/kb/
- **Azure VNet Peering**: https://learn.microsoft.com/en-us/azure/virtual-network/virtual-network-peering-overview
- **1Password SSH Agent**: https://developer.1password.com/docs/ssh/agent/
- **Cloud-init**: https://cloudinit.readthedocs.io/

## License

MIT License - See LICENSE file for details
