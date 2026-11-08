import Foundation
import VenedigModel

public enum RuleCatalog {
    public static let all: [any CleanupRule] = [
        XcodeDerivedDataRule(),
        XcodeArchivesRule(),
        XcodeDeviceSupportRule(),
        XcodeCachesRule(),
        SimulatorDevicesRule(),
        SimulatorRuntimesRule(),
        SimulatorCachesRule(),
        AndroidImagesRule(),
        AndroidAVDSnapshotsRule(),
        AndroidSDKRule(),
        GradleCachesRule(),
        PackageManagerCachesRule(),
        SDKManVersionsRule(),
        HomebrewCleanupRule(),
        ClaudeWorktreesRule(),
        BuildArtifactsRule(),
        NodeCompileCacheRule(),
        ClaudeCodeScratchRule(),
        BrowserCodeSignClonesRule(),
        BrowserCachesRule(),
        ClaudeDesktopRule(),
        AgentRuntimesRule(),
        ElectronCachesRule(),
        JetBrainsCachesRule(),
        DockerRule(),
        DownloadsInstallersRule(),
        ElectronUpdaterLeftoversRule(),
        OrphanedAppDataRule(),
        UserLogsRule(),
        DiagnosticReportsRule(),
        AppCachesRule(),
        IOSBackupsRule(),
        MailDownloadsRule(),
        EditorCachesRule(),
        ToolchainVersionsRule(),
        OldDownloadsRule(),
        LargeOldFilesRule(),
    ]

    public static func rule(_ id: RuleID) -> (any CleanupRule)? {
        all.first { $0.id == id }
    }

    public static func rules(in category: JunkCategory) -> [any CleanupRule] {
        all.filter { $0.category == category }
    }
}
