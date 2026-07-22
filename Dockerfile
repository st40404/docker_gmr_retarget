# GMR retargeting image: LAFAN1 BVH -> robot (default: Unitree G1) CSV
# No Isaac Sim / Isaac Lab — only motion retargeting.
FROM nvidia/cuda:12.4.1-runtime-ubuntu22.04

ARG ENTRYPOINT_FILE=entrypoint.sh

ENV DEBIAN_FRONTEND=noninteractive
ENV TZ=Asia/Taipei
ENV NVIDIA_VISIBLE_DEVICES=all
ENV NVIDIA_DRIVER_CAPABILITIES=all
ENV LANG=C.UTF-8
ENV LC_ALL=C.UTF-8

# MuJoCo / OpenGL (headless EGL by default; X11 available when DISPLAY is set)
ENV MUJOCO_GL=egl
ENV PYOPENGL_PLATFORM=egl

USER root

RUN sed -i 's@archive.ubuntu.com@tw.archive.ubuntu.com@g' /etc/apt/sources.list || true

RUN ln -snf /usr/share/zoneinfo/"${TZ}" /etc/localtime \
 && echo "${TZ}" > /etc/timezone

COPY --chmod=0755 ./${ENTRYPOINT_FILE} /entrypoint.sh

############################### SYSTEM PACKAGES ###############################
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
    sudo \
    git \
    git-lfs \
    curl \
    wget \
    ca-certificates \
    build-essential \
    cmake \
    pkg-config \
    python3 \
    python3-dev \
    python3-pip \
    python3-venv \
    htop \
    tmux \
    terminator \
    nano \
    vim \
    bash-completion \
    iputils-ping \
    net-tools \
    fonts-noto-cjk \
    # MuJoCo / OpenGL
    libgl1 \
    libglib2.0-0 \
    libglew2.2 \
    libglfw3 \
    libosmesa6 \
    libosmesa6-dev \
    libegl1 \
    libgles2 \
    mesa-utils \
    freeglut3-dev \
 && git lfs install \
 && fc-cache -fv \
 && apt-get clean \
 && rm -rf /var/lib/apt/lists/*

# Prefer `python` / `pip` names
RUN update-alternatives --install /usr/bin/python python /usr/bin/python3 1 \
 && update-alternatives --install /usr/bin/pip pip /usr/bin/pip3 1 \
 && python -m pip install --no-cache-dir --upgrade pip setuptools wheel

############################### PYTHON DEPS ###################################
# PyTorch (CUDA 12.8) — needed for Blackwell GPUs (e.g. RTX 50xx / sm_120).
# Used by GMR batch FK in bvh_to_robot_dataset.py; IK itself is CPU/MuJoCo.
RUN pip install --no-cache-dir \
    torch torchvision \
    --index-url https://download.pytorch.org/whl/cu128

# GMR runtime deps (package itself is installed editable from the mounted src)
RUN pip install --no-cache-dir \
    "numpy<2" \
    scipy \
    loop_rate_limiters \
    mink \
    mujoco \
    "qpsolvers[proxqp]" \
    rich \
    tqdm \
    opencv-python-headless \
    natsort \
    psutil \
    protobuf \
    "redis[hiredis]" \
    "imageio[ffmpeg]" \
    "smplx @ git+https://github.com/vchoutas/smplx"

############################## USER CONFIG ####################################
WORKDIR /root

RUN mkdir -p /root/.config/terminator && \
    cat << 'EOF' > /root/.config/terminator/config
[global_config]
[keybindings]
[profiles]
  [[default]]
    cursor_color = "#aaaaaa"
    font = Monospace 16
    use_system_font = False
    use_theme = True
    login_shell = True
[layouts]
  [[default]]
    [[[window0]]]
      type = Window
      parent = ""
    [[[child1]]]
      type = Terminal
      parent = window0
  [[gmr_retarget]]
    [[[window0]]]
      type = Window
      parent = ""
    [[[child1]]]
      type = VPaned
      parent = window0
      ratio = 0.55
    [[[child2]]]
      type = Terminal
      parent = child1
      command = bash -lc 'echo "[GMR] 上方：常用指令見 docker/README.md"; cd /root/work/src/GMR; exec bash -l'
      profile = default
    [[[child3]]]
      type = Terminal
      parent = child1
      command = bash -l
      profile = default
[plugins]
EOF

RUN cat << 'EOF' >> /root/.bashrc

# --- colored prompt ---
export TERM=xterm-256color
export CLICOLOR=1
if [ -x /usr/bin/dircolors ]; then
    test -r ~/.dircolors && eval "$(dircolors -b ~/.dircolors)" || eval "$(dircolors -b)"
fi

PS1='${debian_chroot:+($debian_chroot)}\[\033[01;32m\]\u@gmr-docker\[\033[00m\]:\[\033[01;34m\]\w\[\033[00m\]\$ '

if [ -f /etc/bash_completion ]; then
    . /etc/bash_completion
fi

alias ll='ls -alF'
alias la='ls -A'
alias l='ls -CF'

# --- GMR paths ---
export GMR_ROOT=/root/work/src/GMR
export SRC_ROOT=/root/work/src
export LAFAN1_DIR="${LAFAN1_DIR:-/root/work/data/lafan1}"
export MOTIONS_DIR="${MOTIONS_DIR:-/root/work/src/motions}"
export RETARGET_ROBOT="${RETARGET_ROBOT:-unitree_g1}"

alias gmr-setup='/root/work/src/docker/setup_gmr.sh'
alias gmr-retarget='/root/work/src/docker/retarget_lafan1.sh'
alias gmr-verify='/root/work/src/docker/verify_gmr.sh'
cd /root/work/src 2>/dev/null || true
EOF

WORKDIR /root/work

ENTRYPOINT [ "/entrypoint.sh" ]
CMD [ "terminator" ]
