#!/usr/bin/env bash
set -euo pipefail

# Lock down SSH access via Azure NSG after confirming Tailscale is working
# Usage: ./lockdown-ssh.sh <host-config>
# Example: ./lockdown-ssh.sh westus3

if [ $# -ne 1 ]; then
  echo "Usage: $0 <host-config>"
  echo "Example: $0 westus3"
  exit 1
fi

HOST_CONFIG=$1
TAILSCALE_HOST="azure-router-$HOST_CONFIG"

echo "Verifying Tailscale connectivity to $TAILSCALE_HOST..."

# Check if we can SSH via Tailscale
if ! ssh -o ConnectTimeout=5 azureuser@"$TAILSCALE_HOST" "echo 'SSH via Tailscale works!'" 2>/dev/null; then
  echo "❌ Cannot SSH to $TAILSCALE_HOST via Tailscale!"
  echo "Please ensure SSH is accessible via Tailscale before locking down."
  exit 1
fi

echo "✓ SSH via Tailscale is working!"
echo ""

# Remove the SSH NSG rule to block public SSH access
echo "Removing public SSH access from NSG..."
az network nsg rule delete \
  -g prox \
  --nsg-name "azure-router-${HOST_CONFIG}NSG" \
  -n default-allow-ssh

echo ""
echo "✓ SSH access locked down!"
echo ""
echo "SSH is now only accessible via Tailscale:"
echo "  ssh azureuser@$TAILSCALE_HOST"
