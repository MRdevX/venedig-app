import Foundation
import Testing
import VenedigModel
@testable import VenedigCore

@Suite struct RuleTests {
    @Test func derivedDataPerProject() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        try fx.file("Library/Developer/Xcode/DerivedData/MyApp-abcdefghijklmnopqrstuvwxyzab/Build/x.o", bytes: 100_000)
        try fx.file("Library/Developer/Xcode/DerivedData/ModuleCache.noindex/m.pcm", bytes: 50_000)
        let findings = try await XcodeDerivedDataRule().scan(fx.context)
        #expect(findings.count == 2)
        #expect(findings.contains { $0.name == "MyApp" && $0.selectedByDefault })
        #expect(findings.contains { $0.name == "Shared module cache" })
    }

    @Test func archivesPreselectOnlyStale() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        let old = try fx.dir("Library/Developer/Xcode/Archives/2025-01-01/Old.xcarchive")
        try fx.file("Library/Developer/Xcode/Archives/2025-01-01/Old.xcarchive/Info.plist", bytes: 1000)
        try fx.touch(old, daysAgo: 200)
        try fx.file("Library/Developer/Xcode/Archives/2026-10-20/New.xcarchive/Info.plist", bytes: 1000)
        let findings = try await XcodeArchivesRule().scan(fx.context)
        #expect(findings.count == 2)
        #expect(findings.first { $0.name == "Old" }?.selectedByDefault == true)
        #expect(findings.first { $0.name == "New" }?.selectedByDefault == false)
    }

    @Test func deviceSupportKeepsNewest() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        let old = try fx.dir("Library/Developer/Xcode/iOS DeviceSupport/17.0 (21A1)")
        try fx.file("Library/Developer/Xcode/iOS DeviceSupport/17.0 (21A1)/Symbols/x", bytes: 1000)
        try fx.touch(old, daysAgo: 300)
        try fx.file("Library/Developer/Xcode/iOS DeviceSupport/18.0 (22A1)/Symbols/x", bytes: 1000)
        let findings = try await XcodeDeviceSupportRule().scan(fx.context)
        #expect(findings.count == 2)
        #expect(findings.first { $0.name.contains("17.0") }?.selectedByDefault == true)
        #expect(findings.first { $0.name.contains("18.0") }?.selectedByDefault == false)
    }

    @Test func gradleWrapperKeepsNewest() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        try fx.file(".gradle/caches/modules-2/a.jar", bytes: 10_000)
        let old = try fx.dir(".gradle/wrapper/dists/gradle-8.0-bin")
        try fx.file(".gradle/wrapper/dists/gradle-8.0-bin/x.zip", bytes: 1000)
        try fx.touch(old, daysAgo: 100)
        try fx.file(".gradle/wrapper/dists/gradle-9.0-bin/x.zip", bytes: 1000)
        let findings = try await GradleCachesRule().scan(fx.context)
        #expect(findings.first { $0.name == "Gradle dependency cache" }?.selectedByDefault == true)
        #expect(findings.first { $0.name == "Wrapper gradle-8.0-bin" }?.selectedByDefault == true)
        #expect(findings.first { $0.name == "Wrapper gradle-9.0-bin" }?.selectedByDefault == false)
    }

    @Test func packageCachesSkipMissing() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        try fx.file(".npm/_cacache/index/x", bytes: 5000)
        try fx.file("Library/pnpm/store/v3/files/x", bytes: 5000)
        let findings = try await PackageManagerCachesRule().scan(fx.context)
        #expect(findings.count == 2)
        #expect(findings.first { $0.name == "npm cache" }?.selectedByDefault == true)
        #expect(findings.first { $0.name == "pnpm content store" }?.selectedByDefault == false)
    }

    @Test func androidImagesCrossCheckAVDs() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        try fx.file("Library/Android/sdk/system-images/android-34/google_apis/arm64-v8a/system.img", bytes: 50_000)
        try fx.file("Library/Android/sdk/system-images/android-33/default/x86_64/system.img", bytes: 50_000)
        try fx.file(".android/avd/pixel.avd/config.ini", content: "avd.ini.encoding=UTF-8\nimage.sysdir.1=system-images/android-34/google_apis/arm64-v8a/\n")
        try fx.file(".android/avd/pixel.avd/snapshots/default_boot/ram.bin", bytes: 70_000)
        let images = try await AndroidImagesRule().scan(fx.context)
        #expect(images.count == 2)
        #expect(images.first { $0.name.contains("android-34") }?.selectedByDefault == false)
        #expect(images.first { $0.name.contains("android-33") }?.selectedByDefault == true)
        let snaps = try await AndroidAVDSnapshotsRule().scan(fx.context)
        #expect(snaps.count == 1 && snaps[0].name == "pixel snapshots" && snaps[0].selectedByDefault)
    }

    @Test func tempRules() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        try fx.file("node-compile-cache/v1/x", under: fx.tmp, bytes: 5000)
        try fx.file("tsx-501/x", under: fx.tmp, bytes: 5000)
        try fx.file("com.google.Chrome.code_sign_clone/Chrome.app/x", under: fx.paths.tmpSibling("X"), bytes: 5000)
        let node = try await NodeCompileCacheRule().scan(fx.context)
        #expect(node.count == 2)
        let clones = try await BrowserCodeSignClonesRule().scan(fx.context)
        #expect(clones.count == 1 && clones[0].name == "Chrome clone")
    }

    @Test func electronShipIt() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        try fx.file("Library/Caches/com.example.app.ShipIt/update.zip", bytes: 9000)
        try fx.file("Library/Caches/com.example.other/data", bytes: 9000)
        let findings = try await ElectronUpdaterLeftoversRule().scan(fx.context)
        #expect(findings.count == 1 && findings[0].name == "com.example.app")
    }

    @Test func buildArtifactsNeedMarkers() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        let proj = try fx.dir("Develop/site")
        try fx.file("Develop/site/package.json", content: "{}")
        try fx.file("Develop/site/node_modules/left-pad/index.js", bytes: 3000)
        try fx.file("Develop/site/src/index.ts", bytes: 100)
        try fx.touch(proj, daysAgo: 60)
        try fx.file("Develop/tools/build/script.sh", bytes: 100)
        try fx.file("Develop/rusty/Cargo.toml", content: "[package]")
        try fx.file("Develop/rusty/target/debug/bin", bytes: 3000)

        var rule = BuildArtifactsRule()
        rule.staleAfterDays = 30
        let findings = try await rule.scan(fx.context)
        #expect(findings.count == 2, "\(findings.map(\.name))")
        #expect(findings.first { $0.name == "site/node_modules" }?.selectedByDefault == true)
        #expect(findings.first { $0.name == "rusty/target" }?.selectedByDefault == false)
        #expect(!findings.contains { $0.name == "tools/build" })
    }

    @Test func claudeWorktrees() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        let sh = Shell()
        let repo = try fx.dir("Develop/repo")
        try await sh.check(["git", "-C", repo.path, "init", "-q", "-b", "main"])
        try fx.file("Develop/repo/.gitignore", content: "node_modules/\n")
        try await sh.check(["git", "-C", repo.path, "add", ".gitignore"])
        try await sh.check(["git", "-C", repo.path, "-c", "user.email=t@t", "-c", "user.name=t", "commit", "-q", "-m", "init"])
        try fx.dir("Develop/repo/.claude/worktrees")
        try await sh.check(["git", "-C", repo.path, "worktree", "add", "-q", "-b", "feat-merged", ".claude/worktrees/merged"])
        try fx.file("Develop/repo/.claude/worktrees/merged/node_modules/x", bytes: 20_000)
        try await sh.check(["git", "-C", repo.path, "worktree", "add", "-q", "-b", "feat-dirty", ".claude/worktrees/dirty"])
        try fx.file("Develop/repo/.claude/worktrees/dirty/work.txt", content: "wip")
        try fx.file("Develop/repo/.claude/worktrees/orphan/node_modules/x", bytes: 20_000)
        try fx.file("Develop/repo/.claude/worktrees/orphan/.git", content: "gitdir: /nonexistent/.git/worktrees/orphan\n")

        let findings = try await ClaudeWorktreesRule().scan(fx.context)
        #expect(findings.count == 3, "\(findings.map(\.name))")
        let merged = findings.first { $0.name == "repo/merged" }
        #expect(merged?.selectedByDefault == true && merged?.detail.contains("merged") == true)
        let dirty = findings.first { $0.name == "repo/dirty" }
        #expect(dirty?.selectedByDefault == false && dirty?.risk == .destructive)
        let orphan = findings.first { $0.name == "repo/orphan" }
        #expect(orphan?.selectedByDefault == true && orphan?.detail.contains("no longer linked") == true)
    }
}

extension RuleTests {
    @Test func claudeScratchPreselectsOnlyStaleProjects() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        let root = "claude-\(getuid())"
        let homeDashed = fx.home.path.replacingOccurrences(of: "/", with: "-")
        let stale = try fx.dir("\(root)/\(homeDashed)-Develop-app--claude-worktrees-feature-x", under: fx.systemTmp)
        let staleFile = try fx.file("\(root)/\(homeDashed)-Develop-app--claude-worktrees-feature-x/s1/out.log", under: fx.systemTmp, bytes: 2000)
        try fx.touch(staleFile, daysAgo: 20); try fx.touch(stale.appending(path: "s1"), daysAgo: 20); try fx.touch(stale, daysAgo: 20)
        let fresh = try fx.dir("\(root)/\(homeDashed)-Develop-app", under: fx.systemTmp)
        try fx.touch(fresh, daysAgo: 30)
        try fx.file("\(root)/\(homeDashed)-Develop-app/s2/out.log", under: fx.systemTmp, bytes: 2000)
        let findings = try await ClaudeCodeScratchRule().scan(fx.context)
        #expect(findings.count == 2)
        let s = try #require(findings.first { $0.name == "feature-x" })
        #expect(s.selectedByDefault && s.risk == .safe)
        let f = try #require(findings.first { $0.name == "Develop-app" })
        #expect(!f.selectedByDefault && f.risk == .review)
    }

    @Test func nodeCompileCacheInSystemTmp() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        try fx.file("node-compile-cache/x", under: fx.systemTmp, bytes: 1000)
        let findings = try await NodeCompileCacheRule().scan(fx.context)
        #expect(findings.count == 1)
    }
}

extension RuleTests {
    @Test func xcodeCachesLeaveAssistantModelsUnselected() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        try fx.file("C/clang/ModuleCache/a.pcm", under: fx.tmp.deletingLastPathComponent(), bytes: 3000)
        try fx.file("Library/Developer/Xcode/CodingAssistant/model.bin", bytes: 3000)
        try fx.file("Library/Developer/Xcode/Products/App.app/x", bytes: 3000)
        let findings = try await XcodeCachesRule().scan(fx.context)
        #expect(findings.count == 3)
        #expect(findings.first { $0.name == "Clang module cache" }?.selectedByDefault == true)
        let models = try #require(findings.first { $0.name == "Coding assistant models" })
        #expect(!models.selectedByDefault && models.risk == .review)
    }
}

extension RuleTests {
    @Test func browserCachesNamedPerBrowser() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        try fx.file("Library/Caches/Google/Chrome/Default/Cache/data_0", bytes: 5000)
        try fx.file("Library/Caches/BraveSoftware/Brave-Browser/Default/Cache/data_0", bytes: 5000)
        let findings = try await BrowserCachesRule().scan(fx.context)
        #expect(Set(findings.map(\.name)) == ["Chrome cache", "Brave cache"])
        #expect(findings.allSatisfy { $0.selectedByDefault && $0.risk == .safe })
    }
}

extension RuleTests {
    @Test func electronCachesOnlyForAppsWithChromiumSignature() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        try fx.file("Library/Application Support/Cursor/Code Cache/js/x", bytes: 5000)
        try fx.file("Library/Application Support/Cursor/Cache/Cache_Data/y", bytes: 5000)
        try fx.file("Library/Application Support/Cursor/User/settings.json", bytes: 100)
        try fx.file("Library/Application Support/Plain/Cache/z", bytes: 5000)
        let findings = try await ElectronCachesRule().scan(fx.context)
        #expect(Set(findings.map(\.name)) == ["Cursor · Cache", "Cursor · Code Cache"])
    }

    @Test func updaterLeftoversIncludeElectronUpdaterFolders() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        try fx.file("Library/Caches/com.example.App.ShipIt/x", bytes: 5000)
        try fx.file("Library/Caches/@lineardesktop-updater/pending/Linear.zip", bytes: 5000)
        let findings = try await ElectronUpdaterLeftoversRule().scan(fx.context)
        #expect(Set(findings.map(\.name)) == ["com.example.App", "lineardesktop updater downloads"])
    }
}

extension RuleTests {
    @Test func jetBrainsCachesAreNeverPreselected() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        try fx.file("Library/Caches/Google/AndroidStudio2026.1/index/x", bytes: 5000)
        try fx.file("Library/Caches/JetBrains/IntelliJIdea2025.2/caches/y", bytes: 5000)
        try fx.file("Library/Logs/Google/AndroidStudio2026.1/idea.log", bytes: 5000)
        try fx.file("Library/Caches/Google/Chrome/Default/Cache/z", bytes: 5000)
        let findings = try await JetBrainsCachesRule().scan(fx.context)
        #expect(Set(findings.map(\.name)) == ["AndroidStudio2026.1 caches", "IntelliJIdea2025.2 caches", "AndroidStudio2026.1 logs"])
        #expect(findings.allSatisfy { !$0.selectedByDefault && $0.risk == .review })
    }
}

extension RuleTests {
    @Test func androidSDKListsOlderReleasesForReview() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        for p in ["build-tools/34.0.0/aapt", "build-tools/35.0.0/aapt", "platforms/android-34/android.jar", "platforms/android-35.0/android.jar", "ndk/28.2.1/x", "sources/android-35/a.java", ".temp/pkg.zip"] {
            try fx.file("Library/Android/sdk/\(p)", bytes: 2000)
        }
        try fx.file(".android/cache/x", bytes: 2000)
        let findings = try await AndroidSDKRule().scan(fx.context)
        #expect(Set(findings.map(\.name)) == ["build-tools 34.0.0", "platforms android-34", "sources android-35", "SDK download temp", "Android tools cache"])
        #expect(findings.first { $0.name == "build-tools 34.0.0" }.map { !$0.selectedByDefault && $0.risk == .review } == true)
        #expect(findings.first { $0.name == "SDK download temp" }.map { $0.selectedByDefault && $0.risk == .safe } == true)
    }
}

extension RuleTests {
    @Test func sdkmanSkipsTheCurrentVersion() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        try fx.file(".sdkman/candidates/java/17.0.20-tem/bin/java", bytes: 2000)
        try fx.file(".sdkman/candidates/java/21.0.13-tem/bin/java", bytes: 2000)
        try FileManager.default.createSymbolicLink(atPath: fx.home.appending(path: ".sdkman/candidates/java/current").path, withDestinationPath: fx.home.appending(path: ".sdkman/candidates/java/21.0.13-tem").path)
        let findings = try await SDKManVersionsRule().scan(fx.context)
        #expect(findings.map(\.name) == ["java 17.0.20-tem"])
        #expect(findings.first?.detail == "Not the current java (21.0.13-tem)")
        #expect(findings.first?.selectedByDefault == false)
    }
}

extension RuleTests {
    @Test func installersPreselectedOnlyWhenAppIsInstalled() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        try fx.file("GitHub Desktop.app/Contents/Info.plist", under: fx.applications, bytes: 100)
        let zip = try fx.file("Downloads/GitHubDesktop-arm64.zip", bytes: 5000)
        try fx.touch(zip, daysAgo: 3)
        let dmg = try fx.file("Downloads/Cursor-darwin-arm64.dmg", bytes: 5000)
        try fx.touch(dmg, daysAgo: 3)
        try fx.file("Downloads/photos.zip", bytes: 5000)
        try fx.file("Downloads/notes.pdf", bytes: 5000)
        let findings = try await DownloadsInstallersRule().scan(fx.context)
        #expect(Set(findings.map(\.name)) == ["GitHubDesktop-arm64.zip", "Cursor-darwin-arm64.dmg"])
        let gh = try #require(findings.first { $0.name.hasPrefix("GitHub") })
        #expect(gh.selectedByDefault && gh.risk == .safe && gh.detail == "Installer for GitHub Desktop, already installed")
        let cursor = try #require(findings.first { $0.name.hasPrefix("Cursor") })
        #expect(!cursor.selectedByDefault && cursor.risk == .review)
    }
}

extension RuleTests {
    @Test func claudeDesktopPreselectsSupersededCodeVersions() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        try fx.file("Library/Application Support/Claude/claude-code/2.1.308/cli.js", bytes: 5000)
        try fx.file("Library/Application Support/Claude/claude-code/2.1.309/cli.js", bytes: 5000)
        try fx.file("Library/Application Support/Claude/vm_bundles/vm.img", bytes: 5000)
        let findings = try await ClaudeDesktopRule().scan(fx.context)
        #expect(Set(findings.map(\.name)) == ["Claude vm_bundles", "Claude Code 2.1.308"])
        #expect(findings.first { $0.name == "Claude Code 2.1.308" }?.selectedByDefault == true)
        #expect(findings.first { $0.name == "Claude vm_bundles" }?.selectedByDefault == false)
    }

    @Test func agentRuntimesAreReviewOnly() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        try fx.file(".cache/codex-runtimes/codex-primary-runtime/bin", bytes: 5000)
        let findings = try await AgentRuntimesRule().scan(fx.context)
        #expect(findings.map(\.name) == ["Codex runtime"])
        #expect(findings.first.map { !$0.selectedByDefault && $0.risk == .review } == true)
    }
}

extension RuleTests {
    @Test func inventoryMatchesLibraryItemsByBundleIDAndVendor() throws {
        let fx = try Fixture(); defer { fx.remove() }
        try fx.app("Tool", bundleID: "com.example.Tool")
        let inventory = AppInventory(paths: fx.paths)
        #expect(inventory.owner(ofLibraryItem: "com.example.tool.plist")?.name == "Tool")
        #expect(inventory.owner(ofLibraryItem: "com.example.Tool.ShareExtension")?.name == "Tool")
        #expect(inventory.owner(ofLibraryItem: "ABCDE12345.group.com.example.Tool")?.name == "Tool")
        #expect(!inventory.isOrphan("com.example.Updater"))
        #expect(inventory.isOrphan("com.gone.Editor"))
        #expect(inventory.isOrphan("com.gone.Editor.savedState"))
        #expect(!inventory.isOrphan("com.apple.Safari"))
        #expect(!inventory.isOrphan("org.cups.PrintingPrefs.plist"))
        #expect(!inventory.isOrphan("Google"))
        #expect(!inventory.isOrphan("homebrew.mxcl.postgresql.plist"))
    }

    @Test func orphanedAppDataListsOnlyItemsNoAppUses() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        try fx.app("Tool", bundleID: "com.example.Tool")
        try fx.file("Library/Application Support/com.gone.Editor/db.sqlite", bytes: 5000)
        try fx.file("Library/Containers/com.example.Tool/Data/x", bytes: 5000)
        try fx.file("Library/Preferences/com.gone.Editor.plist", bytes: 500)
        try fx.file("Library/Preferences/com.apple.finder.plist", bytes: 500)
        try fx.file("Library/Saved Application State/com.gone.Editor.savedState/data.data", bytes: 500)
        try fx.file("Library/Caches/com.gone.Editor/x", bytes: 500)
        let findings = try await OrphanedAppDataRule().scan(fx.context)
        #expect(Set(findings.map(\.name)) == ["com.gone.Editor · Application Support", "com.gone.Editor · Preferences", "com.gone.Editor · Saved Application State"])
        #expect(findings.allSatisfy { !$0.selectedByDefault && $0.risk == .review && $0.detail == "No installed app uses com.gone.Editor" })
    }

    @Test func userLogsPreselectOnlyQuietLogsAndSkipClaimedFolders() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        let old = try fx.file("Library/Logs/Quiet/app.log", bytes: 2000)
        try fx.touch(old, daysAgo: 30)
        try fx.touch(old.deletingLastPathComponent(), daysAgo: 30)
        try fx.file("Library/Logs/Busy/app.log", bytes: 2000)
        try fx.file("Library/Logs/DiagnosticReports/x.ips", bytes: 2000)
        try fx.file("Library/Logs/JetBrains/idea.log", bytes: 2000)
        let findings = try await UserLogsRule().scan(fx.context)
        #expect(Set(findings.map(\.name)) == ["Quiet", "Busy"])
        #expect(findings.first { $0.name == "Quiet" }?.selectedByDefault == true)
        #expect(findings.first { $0.name == "Busy" }?.selectedByDefault == false)
    }

    @Test func diagnosticReportsAreOneSafePreselectedFinding() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        try fx.file("Library/Logs/DiagnosticReports/a.ips", bytes: 2000)
        try fx.file("Library/Logs/DiagnosticReports/b.ips", bytes: 2000)
        let findings = try await DiagnosticReportsRule().scan(fx.context)
        #expect(findings.count == 1 && findings[0].detail == "2 reports" && findings[0].selectedByDefault && findings[0].risk == .safe)
    }

    @Test func appCachesSkipFoldersOtherRulesClaim() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        try fx.app("Tool", bundleID: "com.example.Tool")
        for rel in ["com.example.Tool/x", "com.gone.Editor/x", "Mystery/x", "Google/Chrome/Default/x", "JetBrains/x", "com.apple.Safari/x", "com.example.Tool.ShipIt/x", "deno/x", "Yarn/x"] {
            try fx.file("Library/Caches/\(rel)", bytes: 2000)
        }
        let findings = try await AppCachesRule().scan(fx.context)
        #expect(Set(findings.map(\.name)) == ["Tool cache", "com.gone.Editor", "Mystery"])
        #expect(findings.first { $0.name == "Tool cache" }.map { $0.selectedByDefault && $0.risk == .safe } == true)
        #expect(findings.first { $0.name == "Mystery" }.map { !$0.selectedByDefault && $0.risk == .review } == true)
    }

    @Test func iosBackupsAreNamedByDeviceAndNeverPreselected() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        let plist = try PropertyListSerialization.data(fromPropertyList: ["Device Name": "Test iPhone"], format: .xml, options: 0)
        try fx.file("Library/Application Support/MobileSync/Backup/00008110-ABC/Info.plist", content: String(decoding: plist, as: UTF8.self))
        try fx.file("Library/Application Support/MobileSync/Backup/00008110-ABC/Manifest.db", bytes: 9000)
        let findings = try await IOSBackupsRule().scan(fx.context)
        #expect(findings.map(\.name) == ["Test iPhone backup"])
        #expect(findings.first.map { !$0.selectedByDefault && $0.risk == .destructive } == true)
    }

    @Test func mailDownloadsArePreselected() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        try fx.file("Library/Containers/com.apple.mail/Data/Library/Mail Downloads/ABC/invoice.pdf", bytes: 3000)
        let findings = try await MailDownloadsRule().scan(fx.context)
        #expect(findings.count == 1 && findings[0].selectedByDefault)
    }

    @Test func editorCachesKeepTheExtensionVersionInUse() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        try fx.file("Library/Application Support/Code/CachedExtensionVSIXs/x.vsix", bytes: 3000)
        try fx.file("Library/Application Support/Code/Cache/x", bytes: 3000)
        for v in ["ms-python.python-2024.1.0-darwin-arm64", "ms-python.python-2024.2.0-darwin-arm64", "esbenp.prettier-vscode-10.1.0", "esbenp.prettier-vscode-11.0.0"] {
            try fx.file(".vscode/extensions/\(v)/package.json", bytes: 1000)
        }
        try fx.file(".vscode/extensions/extensions.json", content: #"[{"relativeLocation":"ms-python.python-2024.2.0-darwin-arm64"},{"relativeLocation":"esbenp.prettier-vscode-10.1.0"}]"#)
        let findings = try await EditorCachesRule().scan(fx.context)
        #expect(Set(findings.map(\.name)) == ["VS Code CachedExtensionVSIXs", "VS Code · ms-python.python-2024.1.0-darwin-arm64", "VS Code · esbenp.prettier-vscode-11.0.0"])
    }

    @Test func toolchainVersionsKeepDefaultAndNewest() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        for v in ["v18.20.0", "v20.11.1", "v22.3.0"] { try fx.file(".nvm/versions/node/\(v)/bin/node", bytes: 2000) }
        try fx.file(".nvm/alias/default", content: "20\n")
        for v in ["3.11.9", "3.12.4"] { try fx.file(".pyenv/versions/\(v)/bin/python", bytes: 2000) }
        try fx.file(".pyenv/version", content: "system\n")
        let findings = try await ToolchainVersionsRule().scan(fx.context)
        #expect(findings.map(\.name) == ["Node v18.20.0 (nvm)"])
        #expect(findings.first.map { !$0.selectedByDefault && $0.detail == "nvm default is v20.11.1, newest is v22.3.0" } == true)
    }

    @Test func oldDownloadsSkipRecentFilesAndInstallers() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        try fx.file("Downloads/report.pdf", bytes: 3000)
        try fx.file("Downloads/Tool.dmg", bytes: 3000)
        let recent = try fx.file("Downloads/new.pdf", bytes: 3000)
        try fx.touch(recent, daysAgo: -195)
        let findings = try await OldDownloadsRule().scan(fx.context(daysFromNow: 200))
        #expect(findings.map(\.name) == ["report.pdf"])
        #expect(findings.first.map { !$0.selectedByDefault && $0.risk == .review } == true)
    }

    @Test func largeOldFilesSkipPackagesAndRecentFiles() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        for rel in ["Movies/trip.mov", "Movies/fresh.mov", "Movies/Library.photoslibrary/original.heic"] {
            try fx.file(rel, bytes: 200_000)
        }
        try fx.file("Documents/small.zip", bytes: 1000)
        try fx.touch(fx.home.appending(path: "Movies/fresh.mov"), daysAgo: -115)
        var rule = LargeOldFilesRule()
        rule.minimumBytes = 100_000
        let findings = try await rule.scan(fx.context(daysFromNow: 120))
        #expect(findings.map(\.name) == ["trip.mov"])
        #expect(findings.first.map { !$0.selectedByDefault && $0.category == .largeFiles } == true)
    }

    @Test func packageCachesIncludeNewTools() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        for rel in [".bun/install/cache/x", "Library/Caches/deno/x", "Library/Caches/org.carthage.CarthageKit/x", ".terraform.d/plugin-cache/x"] {
            try fx.file(rel, bytes: 2000)
        }
        let findings = try await PackageManagerCachesRule().scan(fx.context)
        #expect(Set(findings.map(\.name)) == ["Bun cache", "Deno cache", "Carthage cache", "Terraform plugin cache"])
    }
}

extension RuleTests {
    static let rulesThatRunTools: Set<RuleID> = ["homebrew-cleanup", "docker-reclaimable", "simulator-devices", "simulator-runtimes"]

    @Test func noPathIsReportedByTwoRules() async throws {
        let fx = try Fixture(); defer { fx.remove() }
        try fx.app("Tool", bundleID: "com.example.Tool")
        try fx.app("Cursor", bundleID: "com.todesktop.cursor")
        for rel in [
            "Library/Caches/Google/Chrome/Default/Cache/x", "Library/Caches/Google/AndroidStudio2026.1/x", "Library/Caches/JetBrains/IntelliJIdea/x",
            "Library/Caches/com.example.Tool/x", "Library/Caches/com.gone.Editor/x", "Library/Caches/com.example.Tool.ShipIt/x",
            "Library/Caches/Homebrew/x", "Library/Caches/deno/x", "Library/Caches/Yarn/x", "Library/Caches/com.apple.dt.Xcode/x",
            "Library/Application Support/Cursor/Code Cache/x", "Library/Application Support/Cursor/logs/x", "Library/Application Support/Code/CachedExtensionVSIXs/x",
            "Library/Application Support/com.gone.Editor/x", "Library/Application Support/com.gone.Chat/Code Cache/x",
            "Library/Application Support/MobileSync/Backup/ABC/Manifest.db", "Library/Containers/com.apple.mail/Data/Library/Mail Downloads/x",
            "Library/Containers/com.gone.Editor/x", "Library/Logs/DiagnosticReports/x.ips", "Library/Logs/JetBrains/x", "Library/Logs/Google/AndroidStudio2026.1/x",
            "Library/Logs/Tool/x", ".nvm/.cache/x", ".nvm/versions/node/v18.0.0/x", ".nvm/versions/node/v20.0.0/x",
            "Downloads/Tool.dmg", "Downloads/photos.zip", ".vscode/extensions/a.b-1.0.0/x", ".vscode/extensions/a.b-2.0.0/x",
        ] {
            try fx.file(rel, bytes: 2000)
        }
        let rules = RuleCatalog.all.filter { !Self.rulesThatRunTools.contains($0.id) }
        try fx.file("Downloads/old.pdf", bytes: 2000)
        let report = await Scanner(rules: rules, context: fx.context(daysFromNow: 200)).scan()
        #expect(report.errors.isEmpty, "\(report.errors)")
        let urls = report.findings.map { ($0.ruleID, $0.url.standardizedFileURL.path) }
        for (i, a) in urls.enumerated() {
            for b in urls[(i + 1)...] {
                let overlap = a.1 == b.1 || a.1.hasPrefix(b.1 + "/") || b.1.hasPrefix(a.1 + "/")
                #expect(!overlap, "\(a.0) \(a.1) overlaps \(b.0) \(b.1)")
            }
        }
        #expect(Set(report.findings.map(\.ruleID)).count >= 12)
    }
}
