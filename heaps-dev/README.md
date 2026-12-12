# heaps-dev

Dockerized development environment for [Heaps](https://heaps.io) games running on [HashLink](https://hashlink.haxe.org).

## Usage

```sh
./project.sh start              # build the image, install haxelibs, compile and run src/Main.hx
./project.sh bundleforlinux     # dist/<name>-linux-x86_64.tar.gz
./project.sh bundleforwindows   # dist/<name>-windows-x86_64.zip
./project.sh bundleformac       # dist/<name>-macos.zip
./project.sh makebundles        # dist/<name>-linux-x86_64.sh, dist/<name>-windows-x86_64.exe and dist/<name>-macos.dmg from the bundles above
./project.sh clean              # remove the containers, images, volumes and all files here; asks first, unless called with --force
```

`project.sh` runs only on GNU/Linux. The container runs with your user and group id, so generated files are owned by you.

`<name>` is the name of the directory that contains `project.sh`, e.g. `heaps-dev` (`PROJECT_NAME` in `project.sh`). It names the compiled game (`<name>.hl`), the bundles and the window title. Use lowercase letters, digits and dashes, as the name is used in file names.

Existing files are not overwritten, so you can develop your own game in their place.

Run `./project.sh start` once before bundling. Each bundle recompiles `<name>.hl` and packs it together with the HashLink runtime as `hlboot.dat`. If a `res/` directory exists, it is copied into the bundle.

## Generated project

- `compile.hxml`: compiles `src/` to `<name>.hl`
- `src/Main.hx`: sets up the app: window title and size, and adds the `Hello` scene object. The scene always shows a 960x540 area scaled to fit the window (`LetterBox`), so the layout does not depend on the window size.
- `src/Hello.hx`: the greeting in the middle of the scene. Add further parts of the game as classes of their own.
- `res/`: resources for `hxd.Res`, embedded into `<name>.hl` at compile time (`hxd.Res.initEmbed()`)

## Image

Based on `debian:13.8` with Haxe, HashLink built from source, HashLink's prebuilt Windows (MinGW) and macOS runtimes in `/opt/hashlink`, the MinGW-w64 runtime DLLs, NSIS for the self-extracting Windows bundle and xorriso for the macOS disk image.

A shell in the container, with this directory as the home directory:

```sh
docker compose run --rm heaps bash
```

## GPU, display and sound

The first `./project.sh start` looks for a GPU on the host and writes `docker-compose.yml` accordingly. The file is not regenerated: delete it and run `./project.sh start` again after adding or removing a GPU or installing the NVIDIA toolkit.

- **Intel and AMD (Mesa):** the `heaps` container gets `/dev/dri`. On laptops with an additional AMD GPU, `DRI_PRIME` selects that one.
- **NVIDIA (proprietary driver):** the host needs the [NVIDIA Container Toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html). The GPU is reserved for the container and used for OpenGL and Vulkan, also on laptops with PRIME render offload. Without the toolkit, `project.sh` prints a warning and the container uses the other GPU or software rendering.
- **Display:** windows open on the host's X server. The container gets `DISPLAY`, `/tmp/.X11-unix` and the X authority file (`$XAUTHORITY`, or else `~/.Xauthority`). Both variables are read each time the container starts, so it keeps working after you log in again.
- **Sound:** goes to the host's PipeWire or PulseAudio through `/run/user/<uid>`.

The X authority file, `/etc/machine-id`, `/dev/dri` and `/dev/snd` are mounted only if they exist on the host.

## Self-extracting bundles

`./project.sh makebundles` packs the bundles made by `bundleforlinux`, `bundleforwindows` and `bundleformac` (whichever exist) into single files:

- `dist/<name>-linux-x86_64.sh` is a shell script with the bundle appended as a tar.gz. It unpacks the bundle into a temporary directory, runs it and removes the directory when the game exits: `sh <name>-linux-x86_64.sh` (or `chmod +x` it and start it directly).
- `dist/<name>-windows-x86_64.exe` is a silent NSIS installer doing the same in the user's temporary directory. It needs no administrator rights.
- `dist/<name>-macos.dmg` is a disk image with `<name>.app` and a link to `Applications`, the usual way to install a Mac app: open it and drag the app onto `Applications`.

The requirements are the same as under [Running the bundles](#running-the-bundles), and these files are not signed either. As the game runs from a temporary directory (and the `.app` possibly from the read-only disk image), write files that should persist, e.g. saved games, to the user's data directory (`~/.local/share/...`, `%APPDATA%\...`, `~/Library/Application Support/...`), not to the working directory, which `hxd.Save` uses by default.

## Running the bundles

### Linux

```sh
tar -xzf <name>-linux-x86_64.tar.gz
./<name>/<name>
```

The `<name>` launcher script starts the bundled `hl` with the bundled libraries (SDL3, OpenAL, libpng, libvorbis, mbedtls, libuv, ...). It can be started from any directory.

Requirements:

- x86_64 GNU/Linux with glibc 2.38 or newer (e.g. Debian 13, Ubuntu 24.04, Fedora 39)
- OpenGL driver (Mesa or vendor driver) and X11 or Wayland session
- libraries every desktop provides and that are therefore not bundled:
  libstdc++, libgcc_s, libX11, libXcursor, libXext, libXfixes, libXi, libXrandr, libXss, libxkbcommon, libdrm, libgbm, libasound, libpulse and libpipewire.
  On Debian/Ubuntu: `libstdc++6 libx11-6 libxcursor1 libxext6 libxfixes3 libxi6 libxrandr2 libxss1 libxkbcommon0 libdrm2 libgbm1 libasound2t64 libpulse0 libpipewire-0.3-0t64 libgl1 libgl1-mesa-dri`

### Windows

Extract `<name>-windows-x86_64.zip` (Explorer: *Extract All*) and double-click `<name>\<name>.exe`. Keep all files in the folder together: `<name>.exe` is HashLink's `hl.exe`, which loads `hlboot.dat` and the `.hdll`/`.dll` files next to it.

The bundle uses HashLink's MinGW build instead of the MSVC one, so it does not need the Microsoft Visual C++ Redistributable. Its runtime DLLs are bundled: `libstdc++-6.dll`, `libgcc_s_seh-1.dll` and `libwinpthread-1.dll` from Debian's MinGW-w64 packages, and `SDL3.dll` from HashLink's MSVC release, which has no Visual C++ runtime dependency. Everything else it imports is part of Windows.

Requirements:

- Windows 10 or 11, x64. Older versions also need the Universal C Runtime, which is built into Windows 10 and later.
- OpenGL capable GPU driver

The executable is not signed, so SmartScreen may ask for confirmation: *More info* → *Run anyway*.

### macOS

Double-click `<name>-macos.zip` in Finder and start `<name>.app`.

Requirements:

- macOS 11 or newer
- on Apple Silicon: [Rosetta 2](https://support.apple.com/en-us/102527). HashLink's JIT exists only for x86_64, so the app runs translated (macOS offers to install Rosetta on first start). Apple has announced that general Rosetta support ends after macOS 27.

The app is neither signed nor notarized, so macOS blocks the first start. Allow it in *System Settings* → *Privacy & Security* → *Open Anyway*, or remove the quarantine flag:

```sh
xattr -dr com.apple.quarantine <name>.app
```

## License

When you distribute a bundle, include the license notices of the bundled third-party libraries. All of them allow redistribution in commercial software:

- HashLink, libuv, libwinpthread, libffi, Wayland client libraries, libdecor: MIT
- SDL3, zlib, libpng: zlib/libpng license
- OpenAL Soft: LGPL-2.1. It stays a separate, replaceable library (`libopenal.so.1`, `OpenAL32.dll`, `libopenal.1.dylib`), which LGPL requires.
- libstdc++, libgcc: GPL-3.0 with the GCC Runtime Library Exception, which allows shipping them with any program
- Mbed TLS: Apache-2.0
- libvorbis, libogg, libjpeg-turbo, libsndio, libbsd, libmd: BSD-style
- SQLite: public domain

Heaps is free and open-source software released under the [MIT License](https://github.com/HeapsIO/heaps/blob/master/LICENSE).
