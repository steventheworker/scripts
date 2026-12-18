FROM node:24-bookworm-slim

# Keep in sync with the pi version used on the host checkouts.
ARG PI_VERSION=0.99.2

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        bash \
        ca-certificates \
        curl \
        fd-find \
        git \
        jq \
        procps \
        ripgrep \
        tmux \
    && rm -rf /var/lib/apt/lists/*

RUN npm install -g --ignore-scripts \
        "@earendil-works/pi-coding-agent@${PI_VERSION}" \
    && npm cache clean --force

# The node image already has uid/gid 1000 as the `node` user. Rename it so the
# container user matches the typical Fedora login user (uid/gid 1000) and can
# write to the bind-mounted workspace without host-side chown.
RUN groupmod --new-name agent node \
    && usermod --login agent --home /home/agent --move-home node \
    && mkdir -p /home/agent/.pi/agent /workspace /config \
    && chown -R agent:agent /home/agent /workspace

ENV HOME=/home/agent \
    PI_CODING_AGENT_DIR=/home/agent/.pi/agent \
    PI_OFFLINE=1

COPY entrypoint.sh /usr/local/bin/agent-sandbox-entrypoint
RUN chmod 0755 /usr/local/bin/agent-sandbox-entrypoint

USER 1000:1000
WORKDIR /workspace
ENTRYPOINT ["/usr/local/bin/agent-sandbox-entrypoint"]
CMD ["sleep", "infinity"]
