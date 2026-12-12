#!/bin/bash

set -euo pipefail

## Variables

#PROJECT_NAME=`echo ${PWD##*/}` ## PROJECT_NAME = parent directory
PROJECT_UID=$(id -u)
PROJECT_GID=$(id -g)
PROJECT_GROUPS=$({ id -G; stat -c %g /dev/dri/* /dev/kvm /dev/snd/* || true; } 2>/dev/null | tr ' ' '\n' | sort -un \
    | sed "/^0\?$/d; /^$PROJECT_GID$/d" | sed 's/.*/\\n\\1    - "&"/' | tr -d '\n') ## your groups and those of the GPU, KVM and sound devices, as group_add lines for composehack
AMD_GPU=$(grep -l 0x1002 /sys/class/drm/renderD*/device/vendor 2>/dev/null | head -n 1 || true)
AMD_PRIME=${AMD_GPU:+pci-$(basename "$(readlink -f "${AMD_GPU%/vendor}")" | tr :. __)}
DRI_DEVICE=$(ls -d /dev/dri 2>/dev/null || true)
SND_DEVICE=$(ls -d /dev/snd 2>/dev/null || true)
MACHINE_ID=$(find /etc/machine-id /var/lib/dbus/machine-id -maxdepth 0 2>/dev/null | head -n 1 || true)
XAUTH=$(ls "${XAUTHORITY:-$HOME/.Xauthority}" 2>/dev/null || true) ## mounted only if it exists, as Docker would create a directory in its place
# shellcheck disable=SC2016 ## left to docker compose, which reads XAUTHORITY and HOME whenever it starts the container
XAUTH_PATH='${XAUTHORITY:-$HOME/.Xauthority}'
NVIDIA_GPU=$(ls /dev/nvidiactl 2>/dev/null || true)
NVIDIA_TOOLKIT=$(command -v nvidia-container-runtime-hook || true)
NVIDIA=${NVIDIA_GPU:+${NVIDIA_TOOLKIT:+yes}}
USER=android

CMDLINE_TOOLS_VERSION=17093898
GRADLE_VERSION=9.9.4 ## keep in sync with GRADLE_HOME and PATH in Dockerfile
KOTLIN_VERSION=2.5.0
## sdkmanager only installs the newest of these, so they are downloaded instead
EMULATOR_ARCHIVE=emulator-linux_x64-16970787.zip ## 37.3.10
PLATFORM_TOOLS_ARCHIVE=platform-tools_r37.0.3-linux.zip
SYSTEM_IMAGE_ARCHIVE=x86_64-37.0_r06.zip
SYSTEM_IMAGE="system-images;android-37.0;default;x86_64"

## Functions

generated() {

    find . -mindepth 1 -maxdepth 1 \
        | sed "
            /Dockerfile/d;
            /project.sh/d;
            /README.md/d;
        "

}

confirm() {

    if [[ ! project.sh -ef $0 ]]; then
        echo "clean removes the files of the current directory, so run it in the one of project.sh." >&2
        return 1
    fi

    [[ $1 == --force ]] && return

    echo "clean removes the containers, images and volumes (with the databases) of this environment,"
    echo "and these files in $PWD:"
    generated | sort

    if [[ ! -t 0 ]]; then
        echo "Nothing removed: run ./project.sh clean --force to remove them without being asked." >&2
        return 1
    fi

    read -r -p "Type yes to remove them: "
    [[ $REPLY == yes ]] || { echo "Nothing removed." >&2; return 1; }

}

clean() {

    confirm "${1:-}" || exit 1

    if [[ -f docker-compose.yml ]]; then
        docker compose down -v --rmi all --remove-orphans
    fi

    generated | xargs -I {} rm -rf {}

}

compose() {

    if [[ ! -f docker-compose.yml ]]; then
        if [[ -n $NVIDIA_GPU && -z $NVIDIA_TOOLKIT ]]; then
            echo "NVIDIA GPU found, but NVIDIA Container Toolkit is not installed. The container will not use the NVIDIA GPU." >&2
        fi
        cat << EOF > docker-compose.yml
services:
    android:
        build: .
        working_dir: /home/$USER
        volumes:
            - .:/home/$USER
            - /tmp/.X11-unix:/tmp/.X11-unix
            - /run/user/$PROJECT_UID:/run/user/$PROJECT_UID
${MACHINE_ID:+            - $MACHINE_ID:/etc/machine-id:ro
            - $MACHINE_ID:/var/lib/dbus/machine-id:ro
}${XAUTH:+            - $XAUTH_PATH:$XAUTH_PATH:ro
}        environment:
            DISPLAY: \${DISPLAY:-:0}
            XDG_RUNTIME_DIR: /run/user/$PROJECT_UID
${XAUTH:+            XAUTHORITY: $XAUTH_PATH
}${AMD_PRIME:+            DRI_PRIME: $AMD_PRIME
}${NVIDIA:+            NVIDIA_DRIVER_CAPABILITIES: all
            __NV_PRIME_RENDER_OFFLOAD: 1
            __GLX_VENDOR_LIBRARY_NAME: nvidia
            __VK_LAYER_NV_optimus: NVIDIA_only
}        devices:
${DRI_DEVICE:+            - /dev/dri:/dev/dri
}            - /dev/kvm:/dev/kvm
${SND_DEVICE:+            - /dev/snd:/dev/snd
}${NVIDIA:+        deploy:
            resources:
                reservations:
                    devices:
                        - driver: nvidia
                          count: all
                          capabilities: [gpu]
}        network_mode: host
EOF
    fi

}

composehack() {

    if ! grep -q "user\:" "docker-compose.yml"; then
        echo "Adding user configuration line to docker-compose.yml for GNU/Linux users."
        sed -i "/working_dir\:/{s@^\( \+\)@\1user\: $PROJECT_UID\:$PROJECT_GID${PROJECT_GROUPS:+\n\1group_add\:$PROJECT_GROUPS}\n\1@}" docker-compose.yml
    fi

}

sdk() {

    if [[ ! -d sdk/cmdline-tools/latest ]]; then
        mkdir -p sdk/{cmdline-tools,emulator}

        ## avdmanager only knows packages with this file, which sdkmanager would write
        cat << EOF > sdk/emulator/package.xml
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<sdk:repository xmlns:sdk="http://schemas.android.com/repository/android/common/02" xmlns:generic="http://schemas.android.com/repository/android/generic/02" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"><localPackage path="emulator"><type-details xsi:type="generic:genericDetailsType"/><revision><major>37</major><minor>3</minor><micro>10</micro></revision><display-name>Android Emulator</display-name></localPackage></sdk:repository>
EOF

        ## nor system images without this one
        mkdir -p sdk/system-images/android-37.0/default/x86_64
        cat << EOF > sdk/system-images/android-37.0/default/x86_64/package.xml
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<sys-img:sdk-sys-img xmlns:sys-img="http://schemas.android.com/sdk/android/repo/sys-img2/03" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"><localPackage path="$SYSTEM_IMAGE"><type-details xsi:type="sys-img:sysImgDetailsType"><api-level>37.0</api-level><extension-level>22</extension-level><base-extension>true</base-extension><tag><id>default</id><display>Default Android System Image</display></tag><abi>x86_64</abi></type-details><revision><major>6</major></revision><display-name>Android System Image</display-name></localPackage></sys-img:sdk-sys-img>
EOF

        docker compose run --rm android sh -c " \
            wget https://dl.google.com/android/repository/commandlinetools-linux-${CMDLINE_TOOLS_VERSION}_latest.zip \
            && unzip commandlinetools-linux-${CMDLINE_TOOLS_VERSION}_latest.zip 'cmdline-tools/*' -d sdk/cmdline-tools \
            && mv sdk/cmdline-tools/cmdline-tools sdk/cmdline-tools/latest \
            && rm commandlinetools-linux-${CMDLINE_TOOLS_VERSION}_latest.zip \
            && wget https://services.gradle.org/distributions/gradle-${GRADLE_VERSION}-bin.zip \
            && unzip gradle-${GRADLE_VERSION}-bin.zip -d sdk \
            && rm gradle-${GRADLE_VERSION}-bin.zip \
            && wget https://github.com/JetBrains/kotlin/releases/download/v${KOTLIN_VERSION}/kotlin-compiler-${KOTLIN_VERSION}.zip \
            && unzip kotlin-compiler-${KOTLIN_VERSION}.zip -d sdk \
            && rm kotlin-compiler-${KOTLIN_VERSION}.zip \
            && wget https://dl.google.com/android/repository/${EMULATOR_ARCHIVE} \
            && unzip ${EMULATOR_ARCHIVE} -d sdk \
            && rm ${EMULATOR_ARCHIVE} \
            && wget https://dl.google.com/android/repository/${PLATFORM_TOOLS_ARCHIVE} \
            && unzip ${PLATFORM_TOOLS_ARCHIVE} -d sdk \
            && rm ${PLATFORM_TOOLS_ARCHIVE} \
            && wget https://dl.google.com/android/repository/sys-img/android/${SYSTEM_IMAGE_ARCHIVE} \
            && mkdir -p sdk/system-images/android-37.0/default \
            && unzip ${SYSTEM_IMAGE_ARCHIVE} -d sdk/system-images/android-37.0/default \
            && rm ${SYSTEM_IMAGE_ARCHIVE} \
            && yes | sdkmanager --licenses \
            && sdkmanager \
                'build-tools;37.0.0' \
                'cmake;4.1.2' \
                'ndk;30.0.16248370' \
                'platforms;android-37.0' \
            && sdkmanager --list \
            && echo 'no' | avdmanager create avd -n 1 -k '$SYSTEM_IMAGE'"
    fi

}

app() {

    if [[ ! -f app/gradlew ]]; then
        mkdir -p app
        docker compose run --rm android sh -c " \
            cd app \
            && yes | gradle init --type kotlin-application --dsl kotlin"
    fi

    confighack

}

confighack() {

    mkdir -p app/app/src/main/resources/values

    if [[ ! -f app/app/src/main/AndroidManifest.xml ]]; then
        cat << EOF > app/app/src/main/AndroidManifest.xml
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <application android:label="App" android:allowBackup="false">
        <activity android:name="App" android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>
    </application>
</manifest>
EOF
        {
            echo "org.gradle.configuration-cache=true"
            echo "android.useAndroidX=true"
        } >> app/gradle.properties
        cat << EOF > app/build.gradle.kts
plugins {
    alias(libs.plugins.android.application) apply false
    // The Android plugin compiles Kotlin itself; this only sets the version of Kotlin.
    alias(libs.plugins.kotlin.android) apply false
    alias(libs.plugins.compose.compiler) apply false
}
EOF
        cat << EOF > app/app/build.gradle.kts
plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.compose.compiler)
}

android {
    compileSdk = 37
    buildToolsVersion = "37.0.0"

    defaultConfig {
        minSdk = 28
        namespace = "org.example"

        applicationId = "org.example"
        versionCode = 1
        versionName = "v1"
    }
}

java {
    toolchain {
        languageVersion = JavaLanguageVersion.of(21)
    }
}

tasks.withType<Test>().configureEach {
    useJUnitPlatform()
}

dependencies {
    implementation(libs.androidx.activity)
    implementation(libs.androidx.activity.compose)
    implementation(libs.androidx.compose.material3)
    // Use the Kotlin Test integration.
    testImplementation("org.jetbrains.kotlin:kotlin-test-junit5")

    // Use the JUnit 5 integration.
    testImplementation(libs.junit.jupiter.engine)

    testRuntimeOnly("org.junit.platform:junit-platform-launcher")

}
EOF
        cat << "EOF" > app/settings.gradle.kts
pluginManagement {
    repositories {
        gradlePluginPortal()
        google()
        mavenCentral()
    }
}

dependencyResolutionManagement {
    repositories {
        google()
        mavenCentral()
    }
}

rootProject.name = ("app")
include(":app")
EOF
        cat << EOF > app/gradle/libs.versions.toml
[versions]
activity = "1.13.0"
activity-compose = "1.13.0"
compose-material3 = "1.5.0"
agp = "9.5.3"
junit-jupiter-engine = "6.1.3"
kotlin = "2.5.0"

[libraries]
androidx-activity = { group = "androidx.activity", name = "activity", version.ref = "activity" }
androidx-activity-compose = { group = "androidx.activity", name = "activity-compose", version.ref = "activity-compose" }
androidx-compose-material3 = { group = "androidx.compose.material3", name = "material3", version.ref = "compose-material3" }
junit-jupiter-engine = { module = "org.junit.jupiter:junit-jupiter-engine", version.ref = "junit-jupiter-engine" }

[plugins]
compose-compiler = { id = "org.jetbrains.kotlin.plugin.compose", version.ref = "kotlin" }
android-application = { id = "com.android.application", version.ref = "agp" }
kotlin-android = { id = "org.jetbrains.kotlin.android", version.ref = "kotlin" }
EOF
        cat << EOF > app/app/src/main/kotlin/org/example/App.kt
package org.example
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.material3.Text

class App : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent {
            Text("Hello world!")
        }
    }
}
EOF
        cat << EOF > app/app/src/test/kotlin/org/example/AppTest.kt
package org.example

import kotlin.test.Test
import kotlin.test.assertEquals

class AppTest {
    @Test fun dummyTest() {
        assertEquals(4, 2+2)
    }
}
EOF
    fi

}

android() {

    mate-terminal -- sh -c "docker compose run --rm android sh -c 'emulator -avd 1'"

    docker compose run --rm android sh -c "cd app && gradlew tasks"
    docker compose run --rm android sh -c "cd app && gradlew build"
    docker compose run --rm android sh -c "cd app && gradlew installDebug"
    docker compose run --rm android sh -c "adb shell 'am start -n org.example/org.example.App'"

}

start() {

    if ! command -v mate-terminal > /dev/null; then
        echo "Install mate-terminal to be able to start this development environment!" >&2
        exit 1
    fi

    compose

    if [[ "$OSTYPE" == "linux-gnu"* ]]; then

        composehack

    fi

    sdk
    app
    android

}

if ! declare -F "${1:-}" > /dev/null; then
    echo "Usage: $0 {start|clean}" >&2
    exit 1
fi

"$1" "${@:2}"
