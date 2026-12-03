#!/bin/bash
# generate-tegra-cdi.sh — Auto-generate /etc/cdi/tegra.yaml for this device
#
# The NVIDIA device plugin (v0.17.0) requests nvidia.com/gpu=tegra on Jetson platforms,
# but nvidia-ctk generates nvidia.yaml with device name "0". This script creates a
# supplementary tegra.yaml with the correct device name and auto-detected device nodes.

set -euo pipefail

CDI_FILE="/etc/cdi/tegra.yaml"

# Device nodes to probe (superset across all known Tegra SoCs)
CANDIDATE_DEVICES=(
    /dev/nvmap
    /dev/nvidia0
    /dev/nvidia1
    /dev/nvidiactl
    /dev/nvidia-modeset
    /dev/nvidia-uvm
    /dev/nvidia-uvm-tools
    /dev/nvhost-as-gpu
    /dev/nvhost-ctrl-gpu
)

# Build device node entries for those that exist
DEVICE_ENTRIES=""
for dev in "${CANDIDATE_DEVICES[@]}"; do
    if [ -e "$dev" ]; then
        DEVICE_ENTRIES="${DEVICE_ENTRIES}        - path: ${dev}\n"
    fi
done

if [ -z "$DEVICE_ENTRIES" ]; then
    echo "ERROR: No NVIDIA device nodes found. Is this a Tegra device?"
    exit 1
fi

# Write the CDI spec
cat <<EOF | sudo tee "$CDI_FILE" > /dev/null
---
cdiVersion: 0.7.0
kind: nvidia.com/gpu
devices:
  - name: "tegra"
    containerEdits:
      deviceNodes:
$(echo -e "$DEVICE_ENTRIES")
      mounts:
        - hostPath: /usr/lib/aarch64-linux-gnu/tegra
          containerPath: /usr/lib/aarch64-linux-gnu/tegra
          options: [ro, nosuid, nodev, rbind]
        - hostPath: /opt/nvidia/l4t-gpu-libs/nvgpu/libcuda.so.1.1
          containerPath: /opt/nvidia/l4t-gpu-libs/nvgpu/libcuda.so.1.1
          options: [ro, nosuid, nodev, bind]
        - hostPath: /opt/nvidia/l4t-gpu-libs/nvgpu/libcuda.so.1
          containerPath: /opt/nvidia/l4t-gpu-libs/nvgpu/libcuda.so.1
          options: [ro, nosuid, nodev, bind]
      env:
        - LD_LIBRARY_PATH=/usr/lib/aarch64-linux-gnu/tegra:/usr/lib/aarch64-linux-gnu:/opt/nvidia/l4t-gpu-libs/nvgpu
EOF

echo "Generated $CDI_FILE with $(echo -e "$DEVICE_ENTRIES" | grep -c "path:") device nodes"
cat "$CDI_FILE"
