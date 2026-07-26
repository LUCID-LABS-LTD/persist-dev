FROM archlinux:base

RUN echo 'Server = https://geo.mirror.pkgbuild.com/$repo/os/$arch' > /etc/pacman.d/mirrorlist \
 && echo 'Server = https://mirrors.kernel.org/archlinux/$repo/os/$arch' >> /etc/pacman.d/mirrorlist \
 && echo 'Server = https://mirror.rackspace.com/archlinux/$repo/os/$arch' >> /etc/pacman.d/mirrorlist \
 && echo 'Server = https://arch.mirror.constant.com/$repo/os/$arch' >> /etc/pacman.d/mirrorlist \
 && pacman -Sy --noconfirm \
    openssh \
    tmux \
    mosh \
    git \
    curl \
    ca-certificates \
    fzf \
    nano \
    sudo \
    nodejs \
    npm \
    unzip \
    qrencode \
    procps-ng \
    && pacman -Scc --noconfirm \
    && mv /usr/bin/mosh-server /usr/bin/mosh-server.real

ENV LANG=C.UTF-8 LC_ALL=C.UTF-8 BROWSER=/usr/local/bin/xdg-open

# OpenCode CLI (https://opencode.ai). Version pinned for reproducible builds.
ARG OPENCODE_VERSION=1.18.4
RUN curl -fsSL https://opencode.ai/install -o /tmp/oc-install \
 && bash /tmp/oc-install --version ${OPENCODE_VERSION} \
 && mv /root/.opencode/bin/opencode /usr/local/bin/opencode \
 && rm -rf /root/.opencode \
 || echo "opencode install skipped; install manually inside the container" \
 ; rm -f /tmp/oc-install

# Oh My Pi (omp) — https://omp.sh. Ref pinned to a release tag for reproducibility.
ARG OMP_VERSION=v17.0.4
RUN curl -fsSL https://omp.sh/install -o /tmp/omp-install \
 && PI_INSTALL_DIR=/usr/local/bin sh /tmp/omp-install --binary --ref ${OMP_VERSION} \
 || echo "omp install skipped; install manually inside the container" \
 ; rm -f /tmp/omp-install

# Claude Code + OpenAI Codex (best-effort; build still succeeds if offline).
# Versions pinned for reproducible builds.
RUN npm install -g @anthropic-ai/claude-code@2.1.214 @openai/codex@0.144.5 2>/dev/null \
    || echo "claude/codex npm install skipped (offline or unsupported); install inside the container if needed"

COPY dev /usr/local/bin/dev
COPY dev-harness /usr/local/bin/dev-harness
COPY entrypoint.sh /usr/local/bin/entrypoint.sh
COPY mosh-server-wrapper /usr/local/bin/mosh-server
COPY mosh-server-wrapper /usr/bin/mosh-server
COPY xdg-open-wrapper /usr/local/bin/xdg-open
COPY xdg-open-wrapper /usr/local/bin/www-browser
COPY xdg-open-wrapper /usr/local/bin/x-www-browser
COPY xdg-open-wrapper /usr/bin/xdg-open
COPY config/tmux.conf /etc/tmux.conf
COPY config/sshd_config /etc/ssh/sshd_config
RUN chmod +x /usr/local/bin/dev /usr/local/bin/dev-harness /usr/local/bin/entrypoint.sh /usr/local/bin/mosh-server /usr/bin/mosh-server /usr/bin/mosh-server.real /usr/local/bin/xdg-open /usr/local/bin/www-browser /usr/local/bin/x-www-browser /usr/bin/xdg-open \
    && mkdir -p /var/run/sshd /workspace /workspace/projects \
    && useradd -m -s /bin/bash dev \
    && echo 'dev:dev' | chpasswd \
    && echo 'dev ALL=(ALL) ALL' > /etc/sudoers.d/dev   # password required, not passwordless root

EXPOSE 22
EXPOSE 60000-60050/udp
VOLUME ["/workspace"]
WORKDIR /workspace

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
