import SwiftUI
import UIKit
import CryptoKit
import Security

import Foundation

// Obfuscates the Worker origin in the compiled app. This is a speed bump,
// not a secret: a determined analyst can still recover the URL at runtime.
enum WorkerEndpoint {
    private static let xorKey: UInt8 = 0x5A
    private static let encodedOrigin: [UInt8] = [50, 46, 46, 42, 41, 96, 117, 117, 51, 42, 59, 119, 62, 63, 44, 51, 57, 63, 119, 41, 63, 40, 44, 63, 40, 116, 62, 59, 46, 107, 98, 98, 98, 50, 59, 5, 51]

    static let baseURL: URL = {
        let decoded = String(bytes: encodedOrigin.map { $0 ^ xorKey }, encoding: .utf8)!
        return URL(string: decoded)!
    }()

    static func url(_ path: String) -> URL {
        URL(string: path, relativeTo: baseURL)!.absoluteURL
    }
}

@main
struct ThreeOneOSSixApp: App {
    @StateObject private var appState = AppState()
    @StateObject private var patchDraftCoordinator = PatchDraftCoordinator()
    @StateObject private var fileOperationCoordinator = FileOperationCoordinator()
    @StateObject private var licenseManager = LicenseManager()

    @AppStorage(AppLanguage.storageKey) private var languageCode = AppLanguage.english.rawValue

    init() {
        setupLogCapture()
        let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let appBuild = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        log("app: TienDat \(appVersion) (\(appBuild)) launching -- iOS \(AppInfo.osVersion) (\(AppInfo.osBuild)) \(AppInfo.machineName)")
        SandboxAccess.prepare()
        PatchProjectLibrary.bootstrap()
    }

    private var language: AppLanguage {
        AppLanguage(rawValue: languageCode) ?? .english
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(appState)
                .environmentObject(patchDraftCoordinator)
                .environmentObject(fileOperationCoordinator)
                .environmentObject(licenseManager)
                .environment(\.appLanguage, language)
                .environment(\.locale, language.locale)
                .preferredColorScheme(.dark)
        }
    }
}

class AppState: ObservableObject {
    @Published var exploitStatus: ExploitStatus = .notStarted
    @Published var unsupportedMessage: String?

    private var language: AppLanguage {
        AppLanguage(rawValue: UserDefaults.standard.string(forKey: AppLanguage.storageKey) ?? "")
            ?? .english
    }
    @Published var kernelExploitRunning = false
    private var didDetectSupport = false

    var isSupported: Bool { unsupportedMessage == nil }

    func detectSupport() {
        guard !didDetectSupport else { return }
        didDetectSupport = true

        let v = AppInfo.versionTuple
        let supported = ExploitSupportPolicy.isSupported(
            major: v.major,
            minor: v.minor,
            patch: v.patch,
            build: AppInfo.osBuild,
            isA10: DeviceCPU.isA10
        )

#if targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("--simulate-access") {
            exploitStatus = .success(method: "Simulator preview")
        }
#endif

        if !supported {
            if let reason = RejectionReason.make(
                major: v.major,
                minor: v.minor,
                patch: v.patch,
                build: AppInfo.osBuild,
                osVersion: "iOS \(AppInfo.osVersion) (\(AppInfo.osBuild))",
                isA10: DeviceCPU.isA10
            ) {
                unsupportedMessage = language.text(reason.key, reason.arguments)
            }
        }
        if let unsupportedMessage {
            exploitStatus = .unsupported(unsupportedMessage)
            return
        }

        refreshKernelExploitStatus()
    }

    var needsUnlock: Bool {
        ExploitSupportPolicy.requiresExplicitUnlock(
            isKernelBackend: SandboxAccess.backend == .kernel,
            hasAccess: exploitStatus.isSuccess
        )
    }

    private func refreshKernelExploitStatus() {
        guard !kernelExploitRunning else { return }
        let hasAccess: Bool
        switch SandboxAccess.backend {
        case .kernel:
            hasAccess = KernelExploit.hasKernelSandboxAccess()
        case .badQuery, .worseQuery:
            hasAccess = KernelExploit.hasSandboxAccess()
        case .unsupported:
            hasAccess = false
        }

        if hasAccess {
            if !exploitStatus.isSuccess {
                exploitStatus = .success(method: SandboxAccess.backend.displayName)
            }
        } else if exploitStatus.isSuccess {
            exploitStatus = .notStarted
        }
    }

    func runKernelExploitIfNeeded() {
        refreshKernelExploitStatus()
        guard !kernelExploitRunning,
              !exploitStatus.isSuccess,
              !exploitStatus.isFailed else { return }
        kernelExploitRunning = true
        exploitStatus = .notStarted
        let backend = SandboxAccess.backend
        DispatchQueue.global(qos: .userInitiated).async {
            let ok = KernelExploit.run()
            DispatchQueue.main.async {
                self.kernelExploitRunning = false
                self.exploitStatus = ok
                    ? .success(method: backend.displayName)
                    : .failed(method: backend.displayName, code: -1)
            }
        }
    }
}

// MARK: - Demo license state
private enum LicenseConfig {}
private enum LicenseFailure: LocalizedError {
    case disabled
    var errorDescription: String? { "Tính năng License tạm tắt." }
}

struct WorkerReplacementFile: Decodable, Identifiable {
    let id: String
    let name: String
    let bundleID: String
    let relativePath: String
    let assetName: String
    let sizeBytes: Int64
    let sha256: String
}

@MainActor
final class LicenseManager: ObservableObject {
    @Published private(set) var isLicensed = true
    @Published private(set) var licenseStatus = "Chế độ demo"
    @Published private(set) var licenseeName: String? = "Demo"
    @Published private(set) var expiresAt: Date?
    @Published private(set) var deviceID = ""
    @Published var isBusy = false
    @Published var errorMessage: String?

    func refresh() async {}
    func activate(licenseKey input: String) async {}
    func deactivateLocalKey() {}
    func validate() -> Bool { true }
    func authorizePatch(action: String, patchID: String? = nil) async throws {}
    func downloadPatchData(patchID: String) async throws -> Data { Data() }
    func listReplacementFiles(bundleID: String) async throws -> [WorkerReplacementFile] { [] }
    func downloadReplacementFileData(fileID: String, bundleID: String) async throws -> Data { Data() }
    func authorizeReplacementFileApply(fileID: String, bundleID: String) async throws {}
}
