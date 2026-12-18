# reactnative-dev

Dockerized development environment for [React Native](https://reactnative.dev) apps, running in the Android emulator.

## Usage

```sh
./project.sh start   # build the image, download the SDK, generate the app and run it in the emulator
./project.sh clean   # remove the containers, images, volumes and all files here
```

`project.sh` runs only on GNU/Linux. The host needs `/dev/kvm` (hardware virtualization enabled) for the emulator, and `mate-terminal`, in which the long-running steps are started.

`./project.sh start`:

1. generates `docker-compose.yml` with your user and group id, so generated files are owned by you
2. on the first run downloads into `sdk/`: the Android command-line tools, Gradle and the Kotlin compiler (`CMDLINE_TOOLS_VERSION`, `GRADLE_VERSION`, `KOTLIN_VERSION` in `project.sh`), and with `sdkmanager` the build tools, platform tools, CMake, NDK, emulator, the `android-37.0` platform and the `SYSTEM_IMAGE` system image. It then creates an Android virtual device named `1`.
3. creates the app in `app/` with `npx @react-native-community/cli init app` if it does not exist yet
4. starts the following, each in a new `mate-terminal` window and one minute apart: the emulator, the Metro bundler (`react-native start`) and `npx react-native run-android`, which builds the app and installs it in the emulator

The first time, Android asks whether the app may connect to nearby devices. Choose *Allow*: the app loads its code from Metro over the local network.

`GRADLE_VERSION` in `project.sh` must match `GRADLE_HOME` and `PATH` in `Dockerfile`.

## Image

Based on `debian:13.8` with Node.js (`NODE_VERSION` in `Dockerfile`, verified with the release keys), Corepack, `default-jdk`, QEMU, `android-udev-rules` and the X11, sound and GPU libraries the emulator needs. The container uses the host's network and is given access to `/dev/kvm` and `/dev/snd`.

A shell in the container, with this directory as the home directory:

```sh
docker compose run --rm android bash
```

## GPU, display and sound

The first `./project.sh start` looks for a GPU on the host and writes `docker-compose.yml` accordingly. The file is not regenerated: delete it and run `./project.sh start` again after adding or removing a GPU or installing the NVIDIA toolkit.

- **Intel and AMD (Mesa):** the `android` container is given access to `/dev/dri`. On laptops with an additional AMD GPU, `DRI_PRIME` selects that one.
- **NVIDIA (proprietary driver):** the host needs the [NVIDIA Container Toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html). The GPU is reserved for the container and used for OpenGL and Vulkan, also on laptops with PRIME render offload. Without the toolkit, `project.sh` prints a warning and the container uses the other GPU or software rendering.
- **Display:** windows open on the host's X server. The container receives `DISPLAY`, `/tmp/.X11-unix` and the X authority file (`$XAUTHORITY`, or else `~/.Xauthority`). Both variables are read each time the container starts, so it continues to work after you log in again.
- **Sound:** is routed to the host's PipeWire or PulseAudio through `/run/user/<uid>`.

The X authority file, `/etc/machine-id`, `/dev/dri` and `/dev/snd` are mounted only if they exist on the host.

## License

React Native is free and open-source software licensed under the [MIT License](https://github.com/facebook/react-native/blob/main/LICENSE). The prebuilt Android SDK packages that `sdkmanager` downloads are covered by the [Android Software Development Kit License Agreement](https://developer.android.com/studio/terms), which `project.sh` accepts for you with `sdkmanager --licenses`, so read it before using this environment. Node.js is licensed under the [MIT License](https://github.com/nodejs/node/blob/main/LICENSE).
