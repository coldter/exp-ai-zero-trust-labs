# Lightweight Alpine container with WireGuard userspace tools.
# We use wireguard-tools (wg, wg-quick) on the userspace side; the kernel
# module is provided by the Docker host.
FROM alpine:3.19

RUN apk add --no-cache \
    wireguard-tools \
    iproute2 \
    iptables \
    iputils \
    tcpdump \
    iperf3 \
    bind-tools \
    bash \
    curl

# wireguard-go is a fallback if the host has no kernel module
RUN apk add --no-cache wireguard-go || true

ENTRYPOINT ["/bin/bash"]
