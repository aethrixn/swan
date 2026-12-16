<p align="center">
  <img src="docs/swan-logo.svg" alt="swan" width="320">
</p>

# swan - Swift Android Tooling

`swift android <verb>`: Android as a keyword in the normal Swift workflow. There is no separate CLI
to learn; the `swift` driver runs `swift-android` from the toolchain's `usr/bin`, the same way it
runs `swift-build`. The Swift SDK for Android and swift-java are used as released.

```swift
import AndroidKit

final class MainActivity: Activity {
    var taps = 0

    override func onCreate(_ state: Bundle?) {
        super.onCreate(state)
        let button = Button(self)
        button.setText("Tap")
        button.onClick { [unowned self] _ in taps += 1 }
        setContentView(button)
    }
}
```

```bash
swift android run HelloActivity    # build, package an APK, install, launch
```

No Java, Kotlin or Gradle project. See [Examples/HelloActivity](Examples/HelloActivity).

## Install

```bash
curl -fsSL https://github.com/atpugvaraa/swan/releases/latest/download/install.sh | bash
```

or with Homebrew:

```bash
brew install atpugvaraa/atpugvaraa/swan
swift-android install
```

The script downloads the release for your machine (macOS 15+, universal; Linux x86_64), checks its
sha256, installs `swift-android` to `~/.local/bin` (`SWAN_INSTALL_DIR` changes that; sudo only if the
directory is not yours), links it into the active Swift toolchain so that `swift android` works, and
tells you what is still missing: a swift.org toolchain (swiftly, not Xcode's), the
[Swift SDK for Android](https://www.swift.org/documentation/articles/swift-sdk-for-android-getting-started.html),
an Android SDK with an NDK (`ANDROID_HOME`), and for apps a JDK and `adb`.

From source: `swift run swift-android install`. Link again after installing a new toolchain.

## Quickstart

1. Install, as above, then `swift android setup`. It checks a swift.org toolchain, the Swift SDK for
   Android built for that exact toolchain, an NDK, and the link between the SDK and the NDK, and
   installs what is missing after asking (`--yes` skips the questions, `--check` only reports,
   `--use` lets it switch the active toolchain). Versions are pinned together; a `swan.json` can
   change them.
2. In a package with a dynamic library product: `swift android build --product MyLib`.
3. Package it for a Gradle app: `swift android aar MyLib -c release --static-swift-stdlib`, then
   `implementation(files("libs/MyLib.aar"))`.

A real one is cisum's Swift bridge, `Packages/StreamingKit/AndroidBridge`, which is exactly step 3.
Every verb is a short list of ordinary commands: [docs/BY-HAND.md](docs/BY-HAND.md).

## Verbs

| | |
|---|---|
| `swift android build` | Cross-compile the package. Other options go to `swift build`. |
| `swift android run <product> [args]` | An executable runs from the device's shell and returns its exit status. A dynamic library is packaged as an app, installed and launched. |
| `swift android aar <product>` | Package a dynamic library as `<product>.aar` for a Gradle app: `implementation(files("libs/<product>.aar"))`. Static Swift runtime with the OpenSSL/zlib URLSession needs, a loader class, consumer R8 rules, and with `-c release` stripped libraries plus a `.symbols/` copy. `--output`, `--install-to DIR`; stdout is the path. |
| `swift android wrap <target> [java.class …]` | Generate Swift wrappers for Java classes into `Sources/<target>/Generated`. |
| `swift android setup` | Check and install the toolchain, Swift SDK for Android, NDK and links, pinned together. `--check` only reports. |
| `swift android install` | Link the tool into the active toolchain. |

`--arch` (default: the attached device's) and `--api` (default 28) apply to `build` and `run`.

## An app

A package whose product is a dynamic library, with an `Android/` directory beside `Package.swift`:

```
Android/AndroidManifest.xml   required
Android/java/                 optional Java sources
Android/res/                  optional resources
```

`run` compiles Java with `javac` and `d8`, links the manifest with `aapt2`, adds the Swift libraries,
signs with the debug keystore, and uses `adb` to install and launch.

## Subclassing Java classes in Swift

Add the plugin to the target:

```swift
.target(
    name: "HelloActivity",
    dependencies: [.product(name: "AndroidKit", package: "swan")],
    swiftSettings: [.swiftLanguageMode(.v5)],
    plugins: [.plugin(name: "SwiftAndroidPlugin", package: "swan")]
)
```

A JVM only runs an override that exists in a Java class. For each Swift class that inherits from a
`@JavaClass` wrapper, the plugin writes a Java subclass whose overrides call into Swift, and the JNI
entry points for them. The Java class is named `<module, lowercased>.<Swift class>`; that is the
name the manifest uses. The Java object keeps its Swift object alive, so stored properties persist.

A Swift closure becomes a Java interface with `SomeInterface.implemented { method, arguments in … }`.

## Calling Swift from Java

Add swift-java's `JExtractSwiftPlugin` and a `swift-java.config` to a target, and its public Swift
API becomes Java classes. `swift android run` compiles those bindings, and the SwiftKit classes
they need, straight into the APK: nothing is published to Maven and there is no Gradle plugin.
See [Examples/HelloExtract](Examples/HelloExtract).

## Wrapping more of Android, or any jar

```bash
swift android wrap AndroidKit android.widget.Toast android.net.Uri
swift android wrap FabricKit --cp minecraft.jar:brigadier.jar net.minecraft.client.gui.screens.Screen
```

## Not only Android

The generator and the `Swan` library have no Android in them. A Fabric mod uses the same plugin for
a Swift subclass of Minecraft's `Screen`, with Gradle compiling the generated Java from
`.build/plugins/outputs/<package>/<target>/destination/SwiftAndroidPlugin/swan-java`.

## Limits today

- Overrides are found with regular expressions: parameters that are closures, tuples or
  two-argument generics are not understood.
- A Swift subclass repeats the constructors its wrapper declares. swift-java 0.7.0 does not wrap
  protected constructors or generic methods, so those are declared by hand (see FabricKit).
- Abstract Java methods cannot be overridden yet (the generated Java calls `super`).
- A Swift object made for a Java object is never freed.
- The APK carries the whole Swift runtime uncompressed (about 125 MB) and one architecture.
- `print` goes nowhere in an app; there is no logcat bridge yet.
- Kotlin sources are not compiled (Java only): there is no `kotlinc` step.
- No AndroidManifest generation for apps, no release signing. An `.aar` holds one architecture.
