# godot-dev

Dockerized development environment for [Godot](https://godotengine.org) 4.7 with C# (.NET 10).

## Usage

```sh
./project.sh start              # build the image, generate the project, build and run it
./project.sh bundleforlinux     # dist/<name>-linux-x86_64.tar.gz
./project.sh bundleforwindows   # dist/<name>-windows-x86_64.zip
./project.sh bundleformac       # dist/<name>-macos.zip
./project.sh makebundles        # dist/<name>-linux-x86_64.sh, dist/<name>-windows-x86_64.exe and dist/<name>-macos.dmg from the bundles above
./project.sh clean              # remove the containers, images, volumes and all files here; asks first, unless called with --force
```

`project.sh` runs only on GNU/Linux. The container runs with your user and group id, so generated files are owned by you.

`<name>` is the name of the directory that contains `project.sh`, e.g. `godot-dev` (`PROJECT_NAME` in `project.sh`). It names the Godot project (`config/name`), the C# project and assembly, the exported executables, the bundles and the window title. Use lowercase letters, digits and dashes, as the name is used in file names.

Existing files are not overwritten, so you can develop your own game in their place.

Run `./project.sh start` once before bundling. Bundles are exported with the official Godot export templates, which are installed in the image. The first bundle also:

- creates `export_presets.cfg` and `<name>.sln`
- enables ETC2/ASTC texture import in `project.godot`, which macOS requires
- enables `InvariantGlobalization` in `<name>.csproj`, so the Linux build does not depend on the system's libicu

Each bundle contains a self-contained .NET runtime (`data_<name>_*` folder), so .NET does not need to be installed on the target machine.

## Generated project

- `project.godot`: the project settings. The viewport is 960x540 and scaled to fit the window (`canvas_items` stretch mode), so the layout does not depend on the window size.
- `<name>.csproj`: the C# project
- `main.tscn` and `Main.cs`: the main scene, which adds the `Hello` node
- `Hello.cs`: a label with the greeting in the middle of the viewport. Add further parts of the game as nodes or scenes of their own.

## Image

Based on `debian:13.8` with the .NET 10 SDK, Godot 4.7 (.NET build) and its export templates in `/opt/godot`, Blender in `/opt/blender` for importing `.blend` files, NSIS for the self-extracting Windows bundle and xorriso for the macOS disk image.

A shell in the container, with this directory as the home directory:

```sh
docker compose run --rm godot bash
```

## GPU, display and sound

The first `./project.sh start` looks for a GPU on the host and writes `docker-compose.yml` accordingly. The file is not regenerated: delete it and run `./project.sh start` again after adding or removing a GPU or installing the NVIDIA toolkit.

- **Intel and AMD (Mesa):** the `godot` container gets `/dev/dri`. On laptops with an additional AMD GPU, `DRI_PRIME` selects that one.
- **NVIDIA (proprietary driver):** the host needs the [NVIDIA Container Toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html). The GPU is reserved for the container and used for OpenGL and Vulkan, also on laptops with PRIME render offload. Without the toolkit, `project.sh` prints a warning and the container uses the other GPU or software rendering.
- **Display:** windows open on the host's X server. The container gets `DISPLAY`, `/tmp/.X11-unix` and the X authority file (`$XAUTHORITY`, or else `~/.Xauthority`). Both variables are read each time the container starts, so it keeps working after you log in again.
- **Sound:** goes to the host's PipeWire or PulseAudio through `/run/user/<uid>`.

The X authority file, `/etc/machine-id`, `/dev/dri` and `/dev/snd` are mounted only if they exist on the host.

## Self-extracting bundles

`./project.sh makebundles` packs the bundles made by `bundleforlinux`, `bundleforwindows` and `bundleformac` (whichever exist) into single files:

- `dist/<name>-linux-x86_64.sh` is a shell script with the bundle appended as a tar.gz. It unpacks the bundle into a temporary directory, runs it and removes the directory when the game exits: `sh <name>-linux-x86_64.sh` (or `chmod +x` it and start it directly).
- `dist/<name>-windows-x86_64.exe` is a silent NSIS installer doing the same in the user's temporary directory. It needs no administrator rights.
- `dist/<name>-macos.dmg` is a disk image with the app from `<name>-macos.zip` and a link to `Applications`, the usual way to install a Mac app: open it and drag the app onto `Applications`. The image is not compressed, so it is larger than the zip.

The requirements are the same as under [Running the bundles](#running-the-bundles), and these files are not signed either. Godot keeps saved data in `user://`, which is in the user's data directory, so it persists although the game runs from a temporary directory.

## Running the bundles

### Linux

```sh
tar -xzf <name>-linux-x86_64.tar.gz
./<name>/<name>.x86_64
```

Keep `data_<name>_linuxbsd_x86_64` next to `<name>.x86_64`.

Requirements:

- x86_64 GNU/Linux with glibc 2.28 or newer (any distro supported by .NET 10, e.g. Debian 13, Ubuntu 22.04, Fedora 43, RHEL 8)
- X11 (libX11, libXcursor, libXext, libXi, libXinerama, libXrandr, libXrender, libxkbcommon) or Wayland (libwayland-client, libwayland-cursor, libwayland-egl, libdecor) session
- Vulkan driver (libvulkan1 + Mesa/vendor driver). Without Vulkan, Godot falls back to OpenGL 3.3 (libGL/libEGL).
- optional: libpulse or libasound for audio, libfontconfig for system fonts, libdbus, libudev for gamepads

### Windows

Extract `<name>-windows-x86_64.zip` (Explorer: *Extract All*) and double-click `<name>\<name>.exe`. Keep `data_<name>_windows_x86_64` next to `<name>.exe`.

Requirements:

- Windows 10 or 11, x64
- GPU with Vulkan or Direct3D 12 driver. Without them, Godot falls back to OpenGL 3.3.

The executable is not signed, so SmartScreen may ask for confirmation: *More info* → *Run anyway*.

### macOS

Double-click `<name>-macos.zip` in Finder and start `<name>.app`. It is a universal app (Apple Silicon and Intel).

Requirements:

- macOS 15 or newer. That is the oldest version .NET 10 supports; Godot itself needs macOS 11 on Intel and 13 on Apple Silicon.

The app is only ad-hoc signed and not notarized, so macOS blocks the first start. Allow it in *System Settings* → *Privacy & Security* → *Open Anyway*, or remove the quarantine flag:

```sh
xattr -dr com.apple.quarantine <name>.app
```

## License

Godot is free and open-source software released under the [MIT License](https://github.com/godotengine/godot/blob/master/LICENSE.txt). The licenses of bundled third-party code are listed in [COPYRIGHT.txt](https://github.com/godotengine/godot/blob/master/COPYRIGHT.txt).
