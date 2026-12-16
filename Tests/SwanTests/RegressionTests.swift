import Foundation
import Testing
@testable import swift_android

// One test per bug found while building swan. The name says what went wrong.

private func repoFile(_ path: String) throws -> String {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
}

private let screenWrappers = ["Screen": "net.minecraft.Screen", "ButtonBuilder": "net.minecraft.Button$Builder"]

// MARK: - Options

/// `swift android aar CisumBridge -c release --static-swift-stdlib` built a debug dynamic library:
/// everything after the product was taken for the program's arguments.
@Test func aarTakesOptionsAfterTheProduct() throws {
    let parsed = try Invocation(["CisumBridge", "-c", "release", "--static-swift-stdlib", "--arch", "x86_64", "--api", "31"], takesProduct: true)
    let invocation = try aarInvocation(parsed)
    #expect(invocation.product == "CisumBridge")
    #expect(invocation.buildArguments == ["-c", "release", "--static-swift-stdlib"])
    #expect(invocation.arch == "x86_64")
    #expect(invocation.api == "31")
    #expect(invocation.programArguments.isEmpty)
}

/// swift-java died with "Classpath element must not contain `:`" on a colon-joined classpath.
@Test func wrapPassesOneClasspathEntryPerJar() {
    #expect(classpathArguments(["a.jar:b.jar", "c.jar"]) == ["--cp", "a.jar", "--cp", "b.jar", "--cp", "c.jar"])
}

// MARK: - Generated subclasses

/// `Screen.init()` is a Swift keyword: the generated call `.init()` did not compile.
@Test func generatedCallsEscapeMethodNamesThatAreSwiftKeywords() throws {
    let subclass = JavaSubclass(name: "Mine", superclass: "Screen", methods: [.init(name: "init", parameters: [], result: nil)])
    let swift = try swiftThunks([subclass], package: "mod", wrappers: screenWrappers)
    #expect(swift.contains(".`init`()"))
    #expect(try javaStub(subclass, package: "mod", library: "Mod", wrappers: screenWrappers).contains("public void init()"))
}

/// A constructor Swift added in an extension (swift-java leaves protected ones out) was not repeated
/// in the Java subclass, so `Screen(Component)` had no Java constructor to call.
@Test func constructorsAddedInExtensionsAreFound() {
    let source = """
        @JavaClass("net.minecraft.Screen") open class Screen: JavaObject {}
        extension Screen {
            public convenience init(_ title: Component?, environment: JNIEnvironment? = nil) {}
        }
        """
    #expect(wrapperConstructors(in: source) == ["Screen": [["Component?"]]])
}

/// `View.OnClickListener` has no wrapper of that name; wrap-java names it by its last component.
@Test func nestedTypesResolveByTheirLastName() throws {
    let wrappers = ["OnClickListener": "android.view.View$OnClickListener"]
    #expect(try javaType("View.OnClickListener?", wrappers: wrappers) == "android.view.View$OnClickListener")
}

/// Java source writes `Button.Builder` where the JVM's own name has a `$`.
@Test func nestedClassesUseDotsInJavaSourceAndDollarsInSignatures() throws {
    let subclass = JavaSubclass(name: "Mine", superclass: "Screen", methods: [.init(name: "use", parameters: ["ButtonBuilder?"], result: nil)])
    let java = try javaStub(subclass, package: "mod", library: "Mod", wrappers: screenWrappers)
    #expect(java.contains("net.minecraft.Button.Builder a0"))
    #expect(try jniDescriptor("ButtonBuilder?", wrappers: screenWrappers) == "Lnet/minecraft/Button$Builder;")
}

/// The generated Swift did not see the imports of the file the class is in: "cannot find type 'Bundle'".
@Test func generatedSwiftRepeatsTheSourceFilesImports() throws {
    let subclass = JavaSubclass(name: "Mine", superclass: "Screen", methods: [])
    let swift = try swiftThunks([subclass], package: "mod", imports: ["import FabricKit", "import Swan"], wrappers: screenWrappers)
    #expect(swift.contains("import FabricKit"))
    #expect(swift.contains("import Swan"))
}

// MARK: - Install and setup

/// `swift-android install` linked a Cellar path that `brew upgrade` deletes.
@Test func installLinksHomebrewsStablePathNotTheCellar() {
    let cellar = "/opt/homebrew/Cellar/swan/0.1.0/bin/swift-android"
    #expect(stableHomebrewPath(cellar, exists: { $0 == "/opt/homebrew/bin/swift-android" }) == "/opt/homebrew/bin/swift-android")
    #expect(stableHomebrewPath(cellar, exists: { _ in false }) == cellar)
    #expect(stableHomebrewPath("/Users/me/.local/bin/swift-android", exists: { _ in true }) == "/Users/me/.local/bin/swift-android")
}

/// After `swiftly use`, setup kept calling the old `swift` because PATH still listed it first.
@Test func aSwitchedToToolchainComesFirstOnPath() {
    #expect(pathPrepending("/a/bin", to: "/usr/bin:/a/bin:/bin") == "/a/bin:/usr/bin:/bin")
    #expect(pathPrepending("/a/bin", to: "") == "/a/bin")
}

// MARK: - The repository itself

/// The Swift SDK for Android ships a system module named SwiftAndroid. A library of ours with that
/// name failed with "circular dependency between modules 'SwiftAndroid' and 'Android'".
@Test func nothingIsNamedLikeTheSDKsSwiftAndroidModule() throws {
    let manifest = try repoFile("Package.swift")
    #expect(!manifest.contains("\"SwiftAndroid\""))
}

/// `as NSString` does not compile on Linux, where the release is built.
@Test func sourcesAvoidWhatDoesNotCompileOnLinux() throws {
    for file in ["SwiftAndroid", "App", "Subclasses", "Wrap", "Setup"] {
        let source = try repoFile("Sources/swift-android/\(file).swift")
        #expect(!source.contains(" as NSString"), "\(file).swift")
        // Swift 6 on Linux: "reference to var 'stdout' is not concurrency-safe".
        #expect(!source.contains("fflush(stdout)"), "\(file).swift")
    }
}

/// install.sh, the workflow and the formula each spell the release asset names; they must agree.
@Test func installScriptWorkflowAndFormulaAgreeOnAssetNames() throws {
    let install = try repoFile("install.sh"), workflow = try repoFile(".github/workflows/release.yml")
    let formula = try repoFile("packaging/homebrew/swan.rb")
    for (asset, matrixName) in [("swan-macos-universal.tar.gz", "macos-universal"), ("swan-linux-x86_64.tar.gz", "linux-x86_64")] {
        #expect(install.contains(asset), "install.sh: \(asset)")
        #expect(formula.contains(asset), "formula: \(asset)")
        #expect(workflow.contains("name: \(matrixName)"), "workflow: \(matrixName)")
    }
    #expect(workflow.contains("swan-${{ matrix.name }}.tar.gz"))
}

/// The tap step fills these in; a placeholder the workflow does not replace ends up in the tap.
@Test func everyFormulaPlaceholderIsFilledByTheWorkflow() throws {
    let formula = try repoFile("packaging/homebrew/swan.rb"), workflow = try repoFile(".github/workflows/release.yml")
    for placeholder in ["@VERSION@", "@MACOS_SHA@", "@LINUX_SHA@"] {
        #expect(formula.contains(placeholder))
        #expect(workflow.contains("s/\(placeholder)/"), "\(placeholder) is never replaced")
    }
}

/// Re-running a release found the formula unchanged, and `git commit` failed on nothing to commit.
@Test func theTapStepSkipsAFormulaThatDidNotChange() throws {
    #expect(try repoFile(".github/workflows/release.yml").contains("git diff --cached --quiet"))
}

/// `swiftly use` without --global-default wrote a .swift-version file into the project directory.
@Test func switchingToolchainNeverWritesIntoTheCurrentDirectory() {
    #expect(swiftlyUseArguments("6.4.2") == ["use", "--global-default", "--assume-yes", "6.4.2"])
}

/// Each CI step is a new shell: setup left swiftly's toolchain off PATH, so the next step used Xcode's Swift.
@Test func ciGetsSwiftlysBinDirectoryOnPath() {
    #expect(swiftlyBinDirectory("/Users/runner/.swiftly/bin/swiftly") == "/Users/runner/.swiftly/bin")
    #expect(swiftlyBinDirectory("swiftly") == nil)  // already on PATH
    #expect(swiftlyBinDirectory(nil) == nil)
}

/// swiftlyPath() returned the bare name `swiftly` once it was on PATH, which has no directory to hand
/// to the next CI step, so setup never wrote GITHUB_PATH and the next step used the runner's own Swift.
@Test func swiftlyIsAlwaysFoundByAbsolutePath() {
    let path = swiftlyPath()
    #expect(path == nil || path!.hasPrefix("/"))
}
