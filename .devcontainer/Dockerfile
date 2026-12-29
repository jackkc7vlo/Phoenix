FROM mcr.microsoft.com/devcontainers/base:ubuntu-24.04

ENV DEBIAN_FRONTEND=noninteractive

# Install development tools and system dependencies
RUN apt-get update && apt-get install -y \
    build-essential \
    gcc \
    g++ \
    cmake \
    ninja-build \
    gdb \
    git \
    curl \
    wget \
    unzip \
    zip \
    jq \
    tree \
    pkg-config \
    python3 \
    python3-pip \
    python3-venv \
    libusb-dev \
    libusb-1.0-0-dev \
    libudev-dev \
    libsdl2-dev \
    libgtest-dev \
    usbutils \
    udev \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# Install PlatformIO in a Python virtual environment
RUN python3 -m venv /opt/venv \
    && /opt/venv/bin/pip install --no-cache-dir \
       --upgrade pip \
    && /opt/venv/bin/pip install --no-cache-dir \
       platformio==6.2.0

ENV PATH="/opt/venv/bin:${PATH}"

# Install Arduino CLI
RUN curl -fsSL \
    https://raw.githubusercontent.com/arduino/arduino-cli/master/install.sh \
    | BINDIR=/usr/local/bin sh -s 1.6.1

# Configure non-root development user
RUN usermod -aG dialout,plugdev vscode

ENV PLATFORMIO_CORE_DIR=/home/vscode/.platformio

RUN mkdir -p /home/vscode/.platformio \
             /home/vscode/.arduino15 \
             /home/vscode/Arduino \
             /home/vscode/.claude \
    && chown -R vscode:vscode /home/vscode

USER vscode

WORKDIR /workspaces/Phoenix
