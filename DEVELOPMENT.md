# Phoenix T41 Development Environment

This guide explains how to set up and use the containerized development environment for the
Phoenix firmware (Teensy 4.1, T41-EP V12 hardware).

It covers tooling only. For the firmware architecture see [README.md](README.md); for coding
rules, Git hooks and the pull request process see [CONTRIBUTING.md](CONTRIBUTING.md). The Arduino
IDE workflow in the README does not depend on this environment.

**Command labels.** Every command block is labelled with where to run it:

- **Host**: a terminal on your Linux Mint or Ubuntu machine.
- **Container**: a VS Code terminal after *Reopen in Container*. The prompt user is `vscode` and
  the working directory is `/workspaces/Phoenix`.

Replace placeholders in angle brackets, such as `<your-github-username>`.

## Contents

1. [Overview and architecture](#1-overview-and-architecture)
2. [Host prerequisites](#2-host-prerequisites)
3. [Installing Git, VS Code, Docker and extensions](#3-installing-git-vs-code-docker-and-extensions)
4. [GitHub SSH access and cloning](#4-github-ssh-access-and-cloning)
5. [Host setup script and USB permissions](#5-host-setup-script-and-usb-permissions)
6. [Opening and rebuilding the container](#6-opening-and-rebuilding-the-container)
7. [Toolchain and dependency versions](#7-toolchain-and-dependency-versions)
8. [PlatformIO build environments](#8-platformio-build-environments)
9. [Compiling firmware](#9-compiling-firmware)
10. [Uploading and serial monitoring](#10-uploading-and-serial-monitoring)
11. [VS Code tasks and shortcuts](#11-vs-code-tasks-and-shortcuts)
12. [Native unit tests](#12-native-unit-tests)
13. [Claude Code](#13-claude-code)
14. [Persistent Docker volumes](#14-persistent-docker-volumes)
15. [OpenAudio preparation](#15-openaudio-preparation)
16. [Troubleshooting](#16-troubleshooting)
17. [Security considerations](#17-security-considerations)
18. [Known limitations](#18-known-limitations)
19. [Daily workflow and command reference](#19-daily-workflow-and-command-reference)

## 1. Overview and architecture

The compilers, libraries and command-line tools live in a Docker container. The host supplies
Docker, VS Code, Git and the USB device rules.

```text
Linux host
├── VS Code + Dev Containers extension
├── Docker Engine
├── udev rules for the Teensy
├── repository clone ───────── bind mount ──► /workspaces/Phoenix
├── /dev ───────────────────── bind mount ──► /dev
└── Docker volumes ─────────── mounted at ──► /home/vscode/{.platformio,.arduino15,Arduino,.claude}

Container (Ubuntu 24.04, user "vscode")
├── PlatformIO ──► .pio/build/<environment>/firmware.hex ──► upload-teensy.sh ──► Teensy 4.1
├── Arduino CLI ─► build/phoenix/PhoenixSketch.ino.hex
├── CMake + GCC ─► code/test/build/ (native tests, no hardware needed)
└── Claude Code
```

There are two independent firmware build paths. PlatformIO is the everyday one and also handles
the board-test sketches, uploading and monitoring. Arduino CLI builds only the production sketch,
with the same board options as CI.

| Path | Purpose |
| --- | --- |
| [.devcontainer/Dockerfile](.devcontainer/Dockerfile) | Image: system packages, PlatformIO, Arduino CLI |
| [.devcontainer/devcontainer.json](.devcontainer/devcontainer.json) | Mounts, privileges, extensions, settings |
| [.devcontainer/post-create.sh](.devcontainer/post-create.sh) | Runs once per new container: volume ownership, Claude Code, `PATH`, then the script below |
| [.devcontainer/setup-firmware.sh](.devcontainer/setup-firmware.sh) | Installs Teensyduino, the Arduino libraries and the PlatformIO Teensy platform |
| [scripts/setup-host.sh](scripts/setup-host.sh) | Host packages, groups, udev rules, extensions |
| [scripts/build-firmware.sh](scripts/build-firmware.sh) | Arduino CLI production build |
| [scripts/build-tests.sh](scripts/build-tests.sh) | Configure, build and run the native tests |
| [scripts/prepare-openaudio.sh](scripts/prepare-openaudio.sh) | Generate the PlatformIO copy of OpenAudio |
| [scripts/upload-teensy.sh](scripts/upload-teensy.sh) | Reboot the Teensy into its bootloader and program it |
| [platformio.ini](platformio.ini) | The eight firmware environments |
| [.vscode/](.vscode/) | Shared tasks, settings and extension recommendations |
| [code/src/PlatformIO/](code/src/PlatformIO/) | Small `.cpp` wrappers that let PlatformIO build the board-test `.ino` sketches |

Generated content is ignored by Git: `.pio/`, `.pio-local-libs/`, `build/`, `code/test/build/`,
`code/test/build-sdl/`, `.vscode/c_cpp_properties.json` and `.vscode/launch.json`.

**CI.** The only GitHub Actions workflow, [compile.yml](.github/workflows/compile.yml), compiles
the production sketch with Arduino CLI. It runs on pull requests that change
`code/src/PhoenixSketch/` or the workflow itself. It does not run the unit tests, the PlatformIO
builds or this container, so run those locally.

### What has been validated

| Check | Result |
| --- | --- |
| All eight PlatformIO environments | Compiled successfully |
| Arduino CLI production firmware | Compiled successfully |
| Automatic Teensy upload and serial monitoring | Worked |
| Native unit tests | 1091 passed, 0 failed, 1 skipped |
| Container rebuild | Succeeded |
| Fresh installation with independent, empty Docker volumes | Succeeded |

Hardware debugging and the SDL desktop simulator have **not** been verified. See
[Known limitations](#18-known-limitations).

## 2. Host prerequisites

This guide targets **Linux Mint 22.3** and **Ubuntu 24.04**. Mint 22.x is based on Ubuntu 24.04
(`noble`), so both use the same packages. You need:

- An account with `sudo` rights.
- A systemd-based installation (`setup-host.sh` uses `systemctl`).
- Internet access for the image build, the first container start and the first test build.
- Several gigabytes of free disk space for the image, toolchains and build output.
- For uploading: a Teensy 4.1 and a USB cable that carries data, not only power.

Use a native Docker Engine, not Docker Desktop. Docker Desktop runs containers inside a virtual
machine, so the `/dev` mount would not expose the host's USB devices. Similarly, install VS Code
from its `.deb` package rather than as a sandboxed Flatpak or Snap.

## 3. Installing Git, VS Code, Docker and extensions

The host setup script checks for `git`, `code` and `docker` and stops if any is missing, so
install these first.

### Git

**Host**

```bash
sudo apt update
sudo apt install git openssh-client
git config --global user.name "<your name>"
git config --global user.email "<your commit email>"
```

### VS Code

Download the `.deb` package from <https://code.visualstudio.com/download>, then install it:

**Host**

```bash
sudo apt install ./<downloaded-file>.deb
code --version
```

### Docker Engine

These steps follow Docker's
[official instructions for Ubuntu](https://docs.docker.com/engine/install/ubuntu/). If you
previously installed distribution packages such as `docker.io` or `podman-docker`, remove them
first as that page describes.

`UBUNTU_CODENAME` matters on Linux Mint: Docker's repository has no Mint suites, and this
variable gives the matching Ubuntu one (`noble`).

**Host**

```bash
sudo apt update
sudo apt install ca-certificates curl
sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg \
    -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc

sudo tee /etc/apt/sources.list.d/docker.sources > /dev/null <<EOF
Types: deb
URIs: https://download.docker.com/linux/ubuntu
Suites: $(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}")
Components: stable
Architectures: $(dpkg --print-architecture)
Signed-By: /etc/apt/keyrings/docker.asc
EOF

sudo apt update
sudo apt install docker-ce docker-ce-cli containerd.io \
    docker-buildx-plugin docker-compose-plugin
sudo docker run --rm hello-world
```

### VS Code extensions

`setup-host.sh` installs these on the host, and all but the first are also installed in the
container automatically:

| Extension | Used for |
| --- | --- |
| `ms-vscode-remote.remote-containers` | Dev Containers (host only) |
| `ms-vscode.cpptools` | C/C++ IntelliSense |
| `ms-vscode.cmake-tools` | CMake support, pointed at `code/test` |
| `platformio.platformio-ide` | PlatformIO integration |
| `eamodio.gitlens` | Git history |
| `anthropic.claude-code` | Claude Code panel |

To install only the one the host strictly needs:

**Host**

```bash
code --install-extension ms-vscode-remote.remote-containers
```

## 4. GitHub SSH access and cloning

If you already use SSH with GitHub, skip to cloning.

**Host**

```bash
ssh-keygen -t ed25519 -C "<a label for this key>"
eval "$(ssh-agent -s)"
ssh-add ~/.ssh/id_ed25519
cat ~/.ssh/id_ed25519.pub
```

Protect the key with a passphrase. Add the printed **public** key at GitHub under
**Settings → SSH and GPG keys → New SSH key**, then test it:

**Host**

```bash
ssh -T git@github.com
```

On the first connection, compare the displayed fingerprint with
[GitHub's published fingerprints](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/githubs-ssh-key-fingerprints).
A greeting containing your username means it works, even though GitHub adds that it does not
provide shell access.

Fork the project on GitHub (clear **Copy the `main` branch only** so that all branches are
included), clone your fork, and add the main repository as `upstream`:

**Host**

```bash
git clone git@github.com:<your-github-username>/Phoenix.git
cd Phoenix
git remote add upstream https://github.com/KI3P/Phoenix.git
./hooks/install.sh
```

`hooks/install.sh` is needed once per clone. It enables the pre-commit hook that stamps
`BuildInfo.h`; see [CONTRIBUTING.md](CONTRIBUTING.md#repository-setup).

### Select the `development-environment` branch

Until the development environment is merged into `main`, its files exist only on the
`development-environment` branch. A new clone starts on `main`, which has no `.devcontainer/`,
`scripts/` or `platformio.ini`. Switch branches before continuing:

**Host**

```bash
git fetch --all
git branch -r --list '*/development-environment'   # shows which remote has the branch
git switch --track <remote>/development-environment
ls .devcontainer platformio.ini scripts            # confirms the files are present
```

If a local `development-environment` branch already exists, use
`git switch development-environment` instead. If no remote lists the branch, it has not been published to your
fork or to `upstream`. Ask the maintainers which repository holds it and add that one with
`git remote add`.

After the merge, skip this step and work from `main`.

### Before switching branches

Commit or stash your changes first. Git carries uncommitted edits to the other branch, or refuses
to switch if they conflict:

```bash
git status
git stash push -u -m "<description>"   # or commit; -u includes untracked files
git switch <other-branch>
```

Return to the original branch and run `git stash pop` to restore the work. Switching to a branch
without the development environment also removes its tracked files from the working tree, so
return to a branch that has them before you rebuild the container.

### Git inside the container

Dev Containers normally copies your host Git configuration and
forwards your running SSH agent, so `git push` can work from either side. The private key stays on
the host; do not copy it into the container or the repository. If `ssh-add -l` in the container
lists no keys, load the key on the host and reopen the container, or run Git network commands on
the host.

## 5. Host setup script and USB permissions

**Host**, from the repository root, as your normal user (not with `sudo`):

```bash
./scripts/setup-host.sh
```

The script refuses to run inside a container. It uses `sudo` where needed to:

1. Install `curl`, `ca-certificates`, `openssh-client`, `usbutils`, `udev`, `jq` and `tree`.
2. Enable and start the Docker service.
3. Add you to the `docker` and `dialout` groups.
4. Download PJRC's rules to `/etc/udev/rules.d/00-teensy.rules`.
5. Write `/etc/udev/rules.d/99-teensy-local.rules` for the HalfKay bootloader (`16c0:0478`).
6. Reload the udev rules and install the VS Code extensions.

**Afterwards, log out and back in (or reboot)** so the group changes apply, and reconnect the
Teensy so the new rules apply. Then check:

**Host**

```bash
id -nG                        # should include docker and dialout
docker run --rm hello-world   # should work without sudo
lsusb -d 16c0:                # should list a connected Teensy
```

The udev rules must be on the host. The container sees the host's `/dev`, including its
permissions and the `/dev/serial/by-id/` names, and does not manage devices itself.

| USB ID | Meaning |
| --- | --- |
| `16c0:048b` | Running firmware built as Dual Serial (this environment's default) |
| `16c0:048a` | Running firmware built as Serial + MIDI + Audio |
| `16c0:0478` | HalfKay bootloader, ready to be programmed |

## 6. Opening and rebuilding the container

**Host**, from the repository root:

```bash
code .
```

Then press `Ctrl+Shift+P` and run **Dev Containers: Reopen in Container**.

The first start is slow: it builds the image, then `post-create.sh` downloads Claude Code,
Teensyduino, the libraries and the PlatformIO platform. Wait for `Phoenix development container is
ready` in the log before building. PlatformIO may download further packages on its first build.

Useful Command Palette entries:

| Command | When to use it |
| --- | --- |
| **Dev Containers: Reopen in Container** | Normal start |
| **Dev Containers: Reopen Folder Locally** | Return to the host |
| **Dev Containers: Rebuild Container** | After changing anything in `.devcontainer/` |
| **Dev Containers: Rebuild Container Without Cache** | To refresh the base image and system packages, or recover from a bad cached layer |
| **Dev Containers: Show Container Log** | To diagnose a failed start |

A rebuild keeps the repository and the [Docker volumes](#14-persistent-docker-volumes). It
discards everything else in the container, such as packages you installed by hand with `apt`; add
lasting requirements to the Dockerfile instead. Closing VS Code stops the container
(`"shutdownAction": "stopContainer"`).

If only the firmware dependencies need repairing, rerun that step without a rebuild:

**Container**

```bash
bash .devcontainer/setup-firmware.sh
```

## 7. Toolchain and dependency versions

**Pinned by the repository:**

| Component | Version | Pinned in |
| --- | --- | --- |
| PlatformIO Core | 6.2.0 | `Dockerfile` |
| Arduino CLI | 1.6.1 | `Dockerfile` |
| Teensyduino core (`teensy:avr`, Arduino CLI) | 1.62.0 | `setup-firmware.sh` |
| PlatformIO `teensy` platform | 6.1.0 | `platformio.ini`, `setup-firmware.sh` |
| ArduinoJson | 7.4.3 | both |
| Adafruit MCP23017 Arduino Library | 2.3.2 | both |
| Adafruit BusIO | 1.17.4 | both |
| Google Test | 1.12.1 | `code/test/CMakeLists.txt` |

**Not pinned.** These are the versions observed in the container when this guide was written
(December 2026). A later build may differ:

| Component | Observed | Source |
| --- | --- | --- |
| Base image | Ubuntu 24.04.3 LTS | `devcontainers/base:ubuntu-24.04` tag |
| GCC / G++ (native) | 13.3.0 | Ubuntu packages |
| CMake | 3.28.3 | Ubuntu packages |
| Ninja (installed, not used by the scripts) | 1.11.1 | Ubuntu packages |
| GDB (native) | 15.1 | Ubuntu packages |
| Python | 3.12.3 | Ubuntu packages |
| SDL2 development files | 2.30.0 | Ubuntu packages |
| Git | 2.51.1 | Base image |
| Claude Code | 2.1.358 | Latest at installation |
| OpenAudio_ArduinoLibrary | No version reported | Default branch at installation |

The PlatformIO platform resolved to `framework-arduinoteensy` 1.162.0 (Teensyduino 1.62),
`toolchain-gccarmnoneeabi-teensy` 1.150201.0 (Arm GCC 15.2.1) and `tool-teensy` 1.162.0.

To see what you actually have:

**Container**

```bash
pio --version
pio pkg list -e phoenix
arduino-cli version
arduino-cli core list
arduino-cli lib list
g++ --version
cmake --version
claude --version
```

## 8. PlatformIO build environments

| Environment | Sketch | Purpose |
| --- | --- | --- |
| `phoenix` (default) | `PhoenixSketch/` | Production radio firmware |
| `test_main_and_front_panel` | `BoardTest/TestMainAndFrontPanel/` | Main board, display, switches and encoders |
| `test_bpf_board` | `BoardTest/TestBPFBoard/` | Select band-pass filter channels |
| `test_lpf_board` | `BoardTest/TestLPFBoard/` | Exercise the K9HZ low-pass filter board |
| `test_rf_board` | `BoardTest/TestRFBoard/` | Exercise RF board frequency, attenuators and switches |
| `test_atu_board` | `BoardTest/TestATUBoard/` | Switch each relay of the K9HZ 100 W antenna tuner |
| `test_dual_clock` | `BoardTest/TestDualClock/` | Si5351 clock generator and phasing tests |
| `i2c_scan` | `BoardTest/i2cscan/` | List the I2C devices on all three buses |

Sketch paths are relative to `code/src/`. All eight share the settings in the `[env]` section:
Teensy 4.1 at 600 MHz, Dual Serial USB, and `-O1` with link-time optimization.

> **Caution:** uploading a board test replaces the radio firmware on the Teensy, and these
> sketches drive hardware directly. Read the sketch and the
> [board test notes](code/src/BoardTest/README.md) first, and upload `phoenix` again afterwards.

To add a board test, create a wrapper in `code/src/PlatformIO/`, add an environment to
`platformio.ini`, and add its name to both the picker and the *Build All* task in
`.vscode/tasks.json`. PlatformIO does not generate function prototypes for a wrapped sketch, so
the wrapper may have to declare some, as `test_main_and_front_panel.cpp` does.

## 9. Compiling firmware

### PlatformIO

**Container**

```bash
pio run                     # production firmware (default environment)
pio run -e test_rf_board    # one specific environment
pio run -e phoenix -v       # show full compiler commands
pio run -e phoenix -t clean # remove that environment's build output
```

Because `default_envs` is `phoenix`, a plain `pio run` builds only the production firmware. To
build all eight, use the **T41: Build All Firmware Environments** task or:

**Container**

```bash
pio run -e phoenix -e test_main_and_front_panel -e test_bpf_board \
    -e test_lpf_board -e test_rf_board -e test_atu_board \
    -e test_dual_clock -e i2c_scan
```

Output: `.pio/build/<environment>/firmware.hex` and `firmware.elf`.

### Arduino CLI

**Container**

```bash
bash scripts/build-firmware.sh
```

This builds the production sketch only, using the same board options as CI:

```text
teensy:avr:teensy41:usb=serial2,speed=600,opt=o1lto
```

Output: `build/phoenix/PhoenixSketch.ino.hex`. The script does not upload.

Run this build before opening a firmware pull request, since it is closest to CI. The two paths
use separate library copies and build systems, so their binaries should not be expected to be
identical.

## 10. Uploading and serial monitoring

Connect the Teensy, then:

**Container**

```bash
pio run -e phoenix -t upload             # build and upload
pio run -e phoenix -t upload -t monitor  # build, upload and monitor
pio device monitor -e phoenix            # monitor only; Ctrl+C exits
```

### What the upload does

`platformio.ini` replaces PlatformIO's uploader with `scripts/upload-teensy.sh`, which:

1. Skips to step 3 if the bootloader (`16c0:0478`) is already present.
2. Otherwise finds `/dev/serial/by-id/usb-Teensyduino_*-if00` and opens it at 134 baud, which is
   the Teensy's signal to reboot into its bootloader. It waits up to about 10 seconds.
3. Programs the board with `teensy_loader_cli`, limited to 60 seconds.
4. Waits up to about 10 seconds for the serial interface to return, so monitoring can follow.

It makes three attempts. If automatic reboot fails, press the **PROGRAM button on the Teensy** and
upload again. A Teensy that is blank, or whose firmware has crashed or lacks USB serial, always
needs the button.

A final `WARNING: USB serial interface did not appear` means programming succeeded but the new
firmware did not present a serial port in time. The script still reports success in that case.

**Connect only one Teensy when uploading.** The script does not let you choose between boards.

The script also accepts any `.hex` file, so it can be given the Arduino CLI output. This
combination was not part of the recorded validation:

**Container**

```bash
bash scripts/upload-teensy.sh build/phoenix/PhoenixSketch.ino.hex
```

### Serial ports

Production firmware built here has two USB serial ports:

| Port | `by-id` suffix | Firmware object | Use |
| --- | --- | --- | --- |
| First | `-if00` | `Serial` | Debug output, 115200 baud |
| Second | `-if02` | `SerialUSB1` | CAT control, 38400 baud |

The assignment comes from `Debug()` and `CATSerial` in
[SDT.h](code/src/PhoenixSketch/SDT.h), and the ports are opened in
[Globals.cpp](code/src/PhoenixSketch/Globals.cpp). The Teensy core places the ports on USB
interfaces 0 and 2, which gives the suffixes. In a build with USB audio there is only one port:
CAT uses `Serial` and `Debug()` output is disabled.

The monitor finds the port by USB ID (`16C0:048B`), which both ports share. If you get the CAT
port, or a different board, choose the port explicitly:

**Container**

```bash
ls -l /dev/serial/by-id/
pio device monitor -b 115200 -p /dev/serial/by-id/<name-ending-in-if00>
```

Prefer `by-id` names, because `/dev/ttyACM0` can change after a reconnect. The baud rates written
in the individual test sketches vary, but the Teensy's USB serial does not depend on them, so the
115200 default is fine for all of them.

## 11. VS Code tasks and shortcuts

Run tasks with `Ctrl+Shift+P` → **Tasks: Run Task**. Tasks marked † ask which environment to use.

| Task | Action |
| --- | --- |
| **T41: Build Firmware** † | Compile (default build task) |
| **T41: Upload Firmware** † | Compile and upload |
| **T41: Build, Upload and Monitor** † | Compile, upload and open the monitor |
| **T41: Serial Monitor** † | Open the monitor |
| **T41: Clean Firmware** † | Remove build output |
| **T41: Build All Firmware Environments** | Compile all eight |
| **T41: Arduino CLI Build** | Run `scripts/build-firmware.sh` |
| **T41: Build and Run Unit Tests** | Run `scripts/build-tests.sh` |
| **T41: Run Existing Unit Tests** | Run `ctest` without rebuilding |

The repository defines no custom key bindings. These are the Linux defaults of VS Code and the
installed extensions:

| Shortcut | Action | Provided by |
| --- | --- | --- |
| `Ctrl+Shift+B` | **T41: Build Firmware**, then choose an environment | VS Code |
| `Ctrl+Shift+P` | Command Palette | VS Code |
| `` Ctrl+` `` | Toggle the terminal | VS Code |
| `Ctrl+Alt+B` | PlatformIO: Build | PlatformIO |
| `Ctrl+Alt+U` | PlatformIO: Upload | PlatformIO |
| `Ctrl+Alt+S` | PlatformIO: Serial Monitor | PlatformIO |
| `Ctrl+Esc` | Move focus to or from Claude Code | Claude Code |
| `Alt+K` | Insert a reference to the current file or selection | Claude Code |

The PlatformIO shortcuts act on the environment selected in the PlatformIO status bar, not on the
task picker. Check it before pressing `Ctrl+Alt+U`. Your desktop may also claim some `Ctrl+Alt`
combinations.

For a one-key upload, you can add a personal binding through **Preferences: Open Keyboard
Shortcuts (JSON)**:

```json
{
    "key": "ctrl+alt+f9",
    "command": "workbench.action.tasks.runTask",
    "args": "T41: Build, Upload and Monitor"
}
```

## 12. Native unit tests

The tests compile firmware modules with the container's native GCC, against mocks of the Arduino
and hardware interfaces. No Teensy is needed.

**Container**

```bash
bash scripts/build-tests.sh
```

This configures a Debug build in `code/test/build`, compiles with four parallel jobs and runs
CTest. To use more jobs for compiling:

**Container**

```bash
BUILD_JOBS=8 bash scripts/build-tests.sh
```

The first configure downloads Google Test 1.12.1, so it needs internet access. The `libgtest-dev`
package in the image is not used by this build.

Expected result: **1091 passed, 0 failed, 1 skipped**, out of 1092. The skipped test,
`DocFigureData`, is not a check. It generates figure data for the ATU documentation and runs only
when `ATU_DOC_DIR` is set. The totals change as tests are added.

After the first build:

**Container**

```bash
cmake --build code/test/build --parallel 4                          # rebuild
ctest --test-dir code/test/build --output-on-failure                # run all
ctest --test-dir code/test/build -R RFBoard --output-on-failure     # run matching tests
ctest --test-dir code/test/build --rerun-failed --output-on-failure # repeat failures
ctest --test-dir code/test/build -N                                 # list only
```

`ctest` does not rebuild, so build first after a source change. You can also run a test program
directly:

**Container**

```bash
cd code/test/build
./all_RFboard_tests --gtest_list_tests
./all_RFboard_tests --gtest_filter='<Suite>.<Test>'
```

New test programs must be added to [code/test/CMakeLists.txt](code/test/CMakeLists.txt), both with
`add_executable` and with `gtest_discover_tests`. For test conventions see
[CONTRIBUTING.md](CONTRIBUTING.md#testing-guidelines).

## 13. Claude Code

Signing in to Claude Code and using it are optional, and no build, test or upload step depends on
it. **Its installation is not optional at present:** `post-create.sh` automatically installs the
command-line version in every new container, and `devcontainer.json` adds the VS Code extension.
If you do not want to use it, simply do not sign in. Because the script stops on errors, a failed
Claude Code download also stops the rest of the container setup; rerun `post-create.sh` once the
network is working.

If you want to use it, sign in and start:

**Container**

```bash
claude auth login    # follow the browser prompts
claude auth status
claude               # start a session in the repository root
```

You need an Anthropic account with access to Claude Code. If the browser cannot return to the
container, copy the code it shows into the terminal. The extension can also prompt you to sign in
from its panel.

| Command | Purpose |
| --- | --- |
| `claude` | Start an interactive session |
| `claude --continue` | Continue the most recent conversation here |
| `claude --resume` | Choose an earlier conversation |
| `claude doctor` | Check the installation |
| `claude update` | Update the command-line version |

Claude Code reads [CLAUDE.md](CLAUDE.md) for project instructions and `.claude/skills/` for
project skills. Two points about the skills:

- `run-tests` drives the same CMake tests as this guide.
- **Do not use `flash-radio` in this environment as it stands.** It contains a path from another
  machine and reads `code/.vscode/arduino.json`, which is not in the repository. Use the upload
  commands in [section 10](#10-uploading-and-serial-monitoring) instead.

The remaining skills are hardware-in-the-loop measurements that need bench equipment.

Sign-in details and history are kept in the `phoenix-claude` volume. `~/.claude.json` is a link to
`~/.claude/container-config.json` for the same reason. The program itself is in `~/.local`, which
is not a volume, so each rebuild installs the then-current version. Review proposed commands
carefully: Claude Code runs with the container's privileges, described in
[section 17](#17-security-considerations).

## 14. Persistent Docker volumes

| Volume | Mounted at | Contents | If deleted |
| --- | --- | --- | --- |
| `phoenix-pio-core` | `~/.platformio` | PlatformIO platforms, toolchains, Teensy loader | Downloaded again |
| `phoenix-arduino` | `~/.arduino15` | Arduino CLI configuration, Teensyduino core | Downloaded again |
| `phoenix-arduino-libraries` | `~/Arduino` | Arduino libraries, including OpenAudio | Downloaded again; **OpenAudio may be a newer revision** |
| `phoenix-claude` | `~/.claude` | Claude Code credentials, settings, history | **Lost; sign in again** |

`~` is `/home/vscode`. The names are fixed, so **every Phoenix clone on the same Docker host shares
these volumes**. A library change made from one clone affects the others.

The repository is a bind mount, not a volume. Source files and build output stay on the host's
disk whatever happens to the container.

To reset the downloaded tools, first close VS Code, then:

**Host**

```bash
docker volume ls --filter name=phoenix-
docker ps -a --filter volume=phoenix-pio-core    # find containers using them
docker rm <container-id>                         # remove the stopped Phoenix container
docker volume rm phoenix-pio-core phoenix-arduino phoenix-arduino-libraries
```

Then reopen in the container, which recreates and refills them. Add `phoenix-claude` only if you
also want to erase Claude Code's sign-in and history. Avoid `docker volume prune --all`, which
affects other projects too.

## 15. OpenAudio preparation

The Arduino copy of OpenAudio is a plain source directory with no PlatformIO manifest. By default
PlatformIO would compile source files throughout the library, whereas the Arduino tools do not
compile `extras/`.

That difference matters because `extras/CWDecoderTest` contains Linux command-line programs for
testing Morse decoders on a PC. They have their own `main()` functions and stub versions of
`Arduino.h`, `AudioStream_F32.h` and `arm_math.h`. They are not Teensy code, and compiling them
into the firmware would cause conflicts.

`scripts/prepare-openaudio.sh` therefore:

1. Copies `~/Arduino/libraries/OpenAudio_ArduinoLibrary` to
   `.pio-local-libs/OpenAudio_ArduinoLibrary`.
2. Writes a `library.json` there that excludes `extras`, `examples`, `docs`, `gui`, `test` and
   `tests` from compilation.

`platformio.ini` refers to that copy through a `symlink://` dependency. The excluded files are
still copied, but not compiled. The version `0.0.0` in the manifest is a placeholder.

The script runs whenever a container is created. Run it yourself if `.pio-local-libs/` is missing
or after changing the Arduino copy. Edits made directly in `.pio-local-libs/` are overwritten.

`setup-firmware.sh` installs OpenAudio only when it is missing, so rebuilding does not update it.
To update deliberately:

**Container**

```bash
rm -rf ~/Arduino/libraries/OpenAudio_ArduinoLibrary .pio-local-libs/OpenAudio_ArduinoLibrary
bash .devcontainer/setup-firmware.sh
```

This fetches the current default branch, with no simple way back to the previous revision. Copy the
old directory somewhere first, then rebuild both firmware paths and test on the radio.

## 16. Troubleshooting

### Teensy not found, or permission denied

**Host or container** (both should agree)

```bash
lsusb -d 16c0:
ls -l /dev/serial/by-id/ /dev/ttyACM*
```

- **Nothing on the host:** try another cable or port, and avoid unpowered hubs.
- **Listed, but permission denied:** rerun `scripts/setup-host.sh` on the host, reconnect the
  Teensy, and check that `/etc/udev/rules.d/00-teensy.rules` exists.
- **On the host but not in the container:** check that you use native Docker Engine
  (`docker context ls` shows the active context), then rebuild the container.
- **Port busy, or serial data missing:** close other monitors and CAT programs. PJRC also reports
  that ModemManager can interfere; its rules tell ModemManager to ignore Teensy devices.

If Docker itself reports permission denied on the host, you have probably not logged out and back
in since running the setup script.

### Bootloader not detected

1. Press the PROGRAM button on the Teensy. This is not a reset button; it starts the bootloader.
2. Confirm with `lsusb -d 16c0:0478`.
3. Upload again.

If the button does not produce `16c0:0478`, the cause is the cable, port, power or board, not the
firmware. If `Teensy loader not found` appears, the platform package is missing:

**Container**

```bash
pio pkg install -e phoenix
```

### OpenAudio: no member named `feed`

A PlatformIO build that compiles OpenAudio's `extras/` directory fails in
`extras/CWDecoderTest/src/dec_cwdemod.cpp` with:

```text
'class radioCWDemodulator_F32' has no member named 'feed'
```

This is not a fault in the Phoenix firmware. `dec_cwdemod.cpp` belongs to a PC test program, whose
own stub of `AudioStream_F32.h` adds a `feed()` function to the base class. A firmware build uses
the real `AudioStream_F32.h`, which has no such function.

`prepare-openaudio.sh` resolves this by writing a `library.json` whose source filter contains
`-<extras/>`, so PlatformIO never compiles that file. If the error appears, the prepared copy is
missing its manifest or is not the copy being used. Regenerate it and rebuild:

**Container**

```bash
bash scripts/prepare-openaudio.sh
grep extras .pio-local-libs/OpenAudio_ArduinoLibrary/library.json   # expect "-<extras/>"
pio run -e phoenix -t clean
pio run -e phoenix
```

Also check that `lib_deps` in `platformio.ini` still points to
`symlink://.pio-local-libs/OpenAudio_ArduinoLibrary`. Do not edit the OpenAudio source to add
`feed()`. [Section 15](#15-openaudio-preparation) has the background.

### Monitor finds no port

The configured ID matches only Dual Serial firmware. If the radio runs a Serial + MIDI + Audio
build, find its port with `pio device list` and pass it with `-p`.

### IntelliSense errors

**Temporary `compilerPath` warning on a fresh installation.** VS Code may warn that the
`compilerPath` in `.vscode/c_cpp_properties.json` cannot be found. The path points to
`arm-none-eabi-gcc` in `~/.platformio/packages/toolchain-gccarmnoneeabi-teensy/bin/`, and the
extension can read it before PlatformIO has installed that compiler. Let the container setup
finish and run `pio run -e phoenix`, which installs any missing packages. If the warning remains,
follow the steps below.

**Successful firmware compilation is the definitive check.** IntelliSense affects only editor
features; if `pio run -e phoenix` succeeds, the toolchain works whatever the editor reports.

`.vscode/c_cpp_properties.json` is generated by the PlatformIO extension. If headers show as
missing while `pio run` succeeds:

1. Check that the window is open in the container (green indicator at the lower left).
2. Regenerate the file, or run **PlatformIO: Rebuild IntelliSense Index**:

   **Container**

   ```bash
   pio project init --ide vscode
   ```

3. Run **C/C++: Reset IntelliSense Database**, then **Developer: Reload Window**.

That command may also rewrite `.vscode/extensions.json`, so check `git status` afterwards. The
generated configuration describes the Teensy build, so native test files may show misleading
errors. Trust the compiler.

### Workspace is empty or in the wrong place

Open the repository root (the folder containing `platformio.ini`), not a parent folder or `code/`.
Then check:

**Container**

```bash
pwd                       # /workspaces/Phoenix
ls platformio.ini
findmnt /workspaces/Phoenix
```

If the path is wrong, reopen the correct folder on the host and rebuild the container. If files
are owned by another user, check whether you ran a build with `sudo` or as root.

### Container setup or build fails

| Symptom | Action |
| --- | --- |
| `post-create.sh` failed part-way | Usually a download problem. Fix the network, then run `bash .devcontainer/post-create.sh` in the container |
| OpenAudio not found by PlatformIO | Run `bash scripts/prepare-openaudio.sh` |
| `Arduino OpenAudio library not found` | Run `bash .devcontainer/setup-firmware.sh` |
| `pio` or `claude` not found | Open a new terminal; if that fails, rerun `post-create.sh` |
| Stale PlatformIO results | `pio run -e <environment> -t clean`, then rebuild |
| Test configuration stale or broken | `rm -rf code/test/build`, then `bash scripts/build-tests.sh` |

## 17. Security considerations

This setup favours convenient USB access over isolation. **Do not treat the container as a security
boundary.**

- **Privileged container.** `--privileged` together with the host's `/dev` gives the container
  access to all host devices, including disks. The `vscode` user has password-free `sudo`, so any
  code running in the container could potentially take control of the host. This includes build
  scripts, libraries, extensions and AI tools.
- **Docker group.** Membership of `docker` is effectively passwordless root access to the host.
  Only add trusted accounts.
- **USB access.** The udev rules use mode `0666`, so every local user can read, write and reprogram
  a connected Teensy. On a shared computer, use the owner- or group-based alternative described in
  PJRC's rules file.
- **Transmitter control.** Anything able to open the serial ports can send CAT commands to the
  radio or replace its firmware. Use a dummy load during development.
- **Downloaded code.** Setup runs installer scripts from Arduino and Claude Code, and installs
  PJRC's udev rules, without checksum verification.
- **Credentials.** The `phoenix-claude` volume holds sign-in credentials, readable by anyone with
  Docker access. A forwarded SSH agent can be used by processes in the container while connected.
  Never commit keys, tokens or `.claude/settings.local.json`.

Review `.devcontainer/`, `scripts/`, `.vscode/tasks.json` and `platformio.ini` before opening an
unfamiliar branch in the container, since they can run code automatically. If you do not need USB,
you can remove `--privileged` and the `/dev` mount locally and rebuild. Compiling and native tests
do not use USB, but this reduced setup has not been validated.

## 18. Known limitations

- **OpenAudio is not pinned.** A new installation takes whatever is on the default branch, and no
  revision is recorded. Two developers can have different code, and a future change could break the
  build.
- **The base image tag floats.** `ubuntu-24.04` and the Ubuntu packages change over time, so
  rebuilt images are not bit-for-bit reproducible.
- **Claude Code is not pinned.** A rebuild installs the current version.
- **CI versions differ.** CI installs unpinned versions of Arduino CLI, Teensyduino and the
  libraries, so it can disagree with a local build.
- **USB is fixed to Dual Serial.** Both build paths select it. Digital mode (FT8 and similar) needs
  **Serial + MIDI + Audio**, which has no environment here; use the Arduino IDE instructions in the
  [README](README.md#build-environment). That USB type also moves CAT to the only serial port, and
  the monitor's USB ID no longer matches.
- **Hardware debugging is unverified.** PlatformIO generates *PIO Debug* entries in
  `.vscode/launch.json`, but their presence does not mean they work. No debug probe or on-chip
  debugging has been tested. Serial output is the validated way to observe the firmware.
- **The SDL simulator is unverified.** SDL2 is installed and CMake has a `USE_SDL_DISPLAY` option,
  but the simulator's operation and display forwarding from the container have not been validated.
- **Volumes are shared between clones**, as described in
  [section 14](#14-persistent-docker-volumes).
- **One Teensy at a time.** The upload script cannot select a board.
- **Linux only.** Windows, macOS and Docker Desktop are outside the scope of this setup.

## 19. Daily workflow and command reference

### Typical day

1. **Host:** open the repository with `code .` and choose **Reopen in Container**.
2. Update and create a branch (**host**, or **container** if SSH forwarding works):

   ```bash
   git status    # commit or stash existing changes before switching
   git switch main
   git pull --ff-only upstream main
   git switch -c <branch-name>
   ```

   Until the development environment is merged, branch from `development-environment` instead of
   `main`, or the container files will be missing. See
   [section 4](#select-the-development-environment-branch).

3. Edit the code, and add or update tests with it.
4. **Container:** run the tests, then build:

   ```bash
   bash scripts/build-tests.sh
   pio run -e phoenix
   ```

5. **Container:** try it on the radio, with a dummy load connected:

   ```bash
   pio run -e phoenix -t upload -t monitor
   ```

6. **Container:** before a pull request, run the CI-equivalent build, and all environments if you
   changed shared settings or board tests:

   ```bash
   bash scripts/build-firmware.sh
   ```

7. Review and commit, then push to your fork:

   ```bash
   git status
   git diff
   git add <files>
   git commit
   git push -u origin <branch-name>
   ```

Follow the [pull request checklist](CONTRIBUTING.md#pull-request-checklist). Changes to state
machines must be made in the `.drawio` files and regenerated with StateSmith, which this container
does not include.

### Command reference

| Where | Task | Command |
| --- | --- | --- |
| Host | Configure the host | `./scripts/setup-host.sh` |
| Host | Open the project | `code .` |
| Host | List the volumes | `docker volume ls --filter name=phoenix-` |
| Container | Build production firmware | `pio run -e phoenix` |
| Container | Build another environment | `pio run -e <environment>` |
| Container | Clean an environment | `pio run -e <environment> -t clean` |
| Container | Build with Arduino CLI | `bash scripts/build-firmware.sh` |
| Container | Upload | `pio run -e phoenix -t upload` |
| Container | Upload and monitor | `pio run -e phoenix -t upload -t monitor` |
| Container | Monitor | `pio device monitor -e phoenix` |
| Container | List serial devices | `pio device list` |
| Container | Build and run all tests | `bash scripts/build-tests.sh` |
| Container | Run matching tests | `ctest --test-dir code/test/build -R <pattern> --output-on-failure` |
| Container | Reinstall missing firmware dependencies | `bash .devcontainer/setup-firmware.sh` |
| Container | Regenerate the OpenAudio copy | `bash scripts/prepare-openaudio.sh` |
| Container | Start Claude Code | `claude` |
| Either | Check for a Teensy | `lsusb -d 16c0:` |
