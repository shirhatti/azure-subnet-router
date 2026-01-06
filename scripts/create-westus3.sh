#!/usr/bin/env bash
set -euo pipefail

# Create Azure ARM VM for West US 3 Tailscale subnet router
# Uses cloud-init to install and configure Tailscale
# Requires: op (1Password CLI) and az (Azure CLI)

echo "Creating West US 3 subnet router VM..."

# Get credentials from 1Password
SSH_PUB_KEY=$(op read "op://Azure/Subnet-router/public key")
TAILSCALE_AUTH_KEY=$(op read "op://Azure/Tailscale Auth Key/credential")

# Get VNet CIDR for subnet routing
VNET_CIDR=$(az network vnet show -g prox -n coder-vnet --query addressSpace.addressPrefixes[0] -o tsv)

# Create cloud-init config
cat > /tmp/cloud-init-westus3.yaml << EOF
#cloud-config

package_update: true
package_upgrade: true

packages:
  - curl

runcmd:
  - curl -fsSL https://tailscale.com/install.sh | sh
  - echo "net.ipv4.ip_forward = 1" | tee -a /etc/sysctl.conf
  - echo "net.ipv6.conf.all.forwarding = 1" | tee -a /etc/sysctl.conf
  - sysctl -p
  - ethtool -K eth0 rx-udp-gro-forwarding on rx-gro-list off
  - tailscale up --authkey=${TAILSCALE_AUTH_KEY} --advertise-routes=${VNET_CIDR},168.63.129.16/32 --advertise-exit-node --advertise-tags=tag:azure --accept-routes --accept-dns=false --snat-subnet-routes=true --hostname=azure-router-westus3
EOF

az vm create \
  --resource-group prox \
  --name azure-router-westus3 \
  --location westus3 \
  --vnet-name coder-vnet \
  --subnet router-subnet \
  --size Standard_B2pts_v2 \
  --image Canonical:ubuntu-24_04-lts:minimal-arm64:latest \
  --admin-username azureuser \
  --ssh-key-values "$SSH_PUB_KEY" \
  --os-disk-size-gb 30 \
  --security-type Standard \
  --custom-data /tmp/cloud-init-westus3.yaml \
  --output json | jq -r '{publicIp: .publicIps, privateIp: .privateIps}'

# Clean up temp file
rm -f /tmp/cloud-init-westus3.yaml

# Get the IP
VM_IP=$(az vm show -d --resource-group prox --name azure-router-westus3 --query publicIps -o tsv)

echo ""
echo "✓ VM created successfully!"
echo "  Public IP: $VM_IP"
echo ""
echo "Tailscale is being installed and configured via cloud-init."
echo "This will take 1-2 minutes."
echo ""
echo "Next steps:"
echo "  1. Wait for Tailscale to connect (check admin panel)"
echo "  2. Lock down SSH: ./scripts/lockdown-ssh.sh westus3"
echo "  3. Access via Tailscale: ssh azureuser@azure-router-westus3"
