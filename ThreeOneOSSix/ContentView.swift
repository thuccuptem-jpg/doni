import SwiftUI
import UIKit
import AVFoundation

// MARK: - Theme configuration
private struct RemoteThemeEnvelope: Decodable { let theme: RemoteThemeConfig? }

private struct RemoteThemeConfig: Codable {
    var accent: String?
    var cardColor: String?
    var cardBorderColor: String?
    var primaryTextColor: String?
    var secondaryTextColor: String?
    var backgroundColor: String?
    var tabBarColor: String?
    var tabBarBorderColor: String?
    var tabHome: String?
    var tabFeatures: String?
    var tabSettings: String?
    var title: String?
    var subtitle: String?
}

@MainActor
private final class RemoteAppTheme: ObservableObject {
    static let shared = RemoteAppTheme()
    @Published private(set) var config = RemoteThemeConfig()

    private init() {}
}

private extension Color {
    init(remoteHex: String?) {
        let raw = (remoteHex ?? "#FFFFFF").trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        let value = UInt64(raw, radix: 16) ?? 0xFFFFFF
        self.init(.sRGB,
                  red: Double((value >> 16) & 0xFF) / 255,
                  green: Double((value >> 8) & 0xFF) / 255,
                  blue: Double(value & 0xFF) / 255,
                  opacity: 1)
    }
}

private func primaryText(_ theme: RemoteThemeConfig) -> Color {
    Color(remoteHex: theme.primaryTextColor ?? "#FFFFFF")
}

private func secondaryText(_ theme: RemoteThemeConfig) -> Color {
    Color(remoteHex: theme.secondaryTextColor ?? "#A6AFBF")
}

private func accentColor(_ theme: RemoteThemeConfig) -> Color {
    Color(remoteHex: theme.accent ?? "#39D98A")
}

private func configureTabBarAppearance() {
    let appearance = UITabBarAppearance()
    appearance.configureWithOpaqueBackground()
    appearance.backgroundColor = .clear
    appearance.shadowColor = UIColor.white.withAlphaComponent(0.10)

    let item = UITabBarItemAppearance()
    item.normal.iconColor = UIColor.white.withAlphaComponent(0.55)
    item.normal.titleTextAttributes = [.foregroundColor: UIColor.white.withAlphaComponent(0.55)]
    item.selected.iconColor = UIColor.systemGreen
    item.selected.titleTextAttributes = [.foregroundColor: UIColor.systemGreen]

    appearance.stackedLayoutAppearance = item
    appearance.inlineLayoutAppearance = item
    appearance.compactInlineLayoutAppearance = item
    UITabBar.appearance().standardAppearance = appearance
    if #available(iOS 15.0, *) {
        UITabBar.appearance().scrollEdgeAppearance = appearance
    }
}

// MARK: - Main content
struct ContentView: View {
    @EnvironmentObject private var licenseManager: LicenseManager

    var body: some View {
        LicensedContentView(licenseManager: licenseManager)
    }
}

private struct LicensedContentView: View {
    @EnvironmentObject private var appState: AppState
    @StateObject private var patchStore: PatchProjectStore
    @ObservedObject private var theme = RemoteAppTheme.shared
    @ObservedObject private var licenseManager: LicenseManager
    @State private var selectedTab = 0

    init(licenseManager: LicenseManager) {
        _licenseManager = ObservedObject(wrappedValue: licenseManager)
        _patchStore = StateObject(wrappedValue: PatchProjectStore(licenseManager: licenseManager))
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.055, green: 0.085, blue: 0.14), .black],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            TabView(selection: $selectedTab) {
                HomeView(licenseManager: licenseManager, patchStore: patchStore)
                    .tabItem {
                        Label(theme.config.tabHome ?? "Trang chủ", systemImage: "house.fill")
                    }
                    .tag(0)

                FeaturesView(patchStore: patchStore)
                    .tabItem {
                        Label(theme.config.tabFeatures ?? "Tính năng", systemImage: "square.grid.2x2.fill")
                    }
                    .tag(1)

                SettingsView()
                    .tabItem {
                        Label(theme.config.tabSettings ?? "Cài đặt", systemImage: "gearshape.fill")
                    }
                    .tag(2)
            }
            .tint(accentColor(theme.config))
        }
        .preferredColorScheme(.dark)
        .onAppear {
            configureTabBarAppearance()
            appState.detectSupport()
        }
    }
}

// MARK: - Home
struct HomeView: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject var licenseManager: LicenseManager
    @ObservedObject var patchStore: PatchProjectStore

    @State private var showCleaner = false
    @State private var showUnlock = false

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    header

                    if appState.needsUnlock {
                        Button {
                            showUnlock = true
                        } label: {
                            Label("Mở khoá Sandbox", systemImage: "lock.open.fill")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(Color.green, in: RoundedRectangle(cornerRadius: 16))
                                .foregroundStyle(.black)
                        }
                    }

                    statusCard
                    launchCard

                    Button {
                        showCleaner = true
                    } label: {
                        Label("Clean Cache & Temp", systemImage: "trash.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
                            .foregroundStyle(.white)
                            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.12)))
                    }
                }
                .padding(20)
            }
            .background(
                LinearGradient(colors: [Color(red: 0.055, green: 0.085, blue: 0.14), .black],
                               startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            )
            .navigationBarHidden(true)
        }
        .sheet(isPresented: $showCleaner) { CleanerView() }
        .sheet(isPresented: $showUnlock) { NavigationStack { UnlockView() } }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("TIENDAT")
                .font(.system(size: 27, weight: .black, design: .rounded))
                .foregroundStyle(.white)
            Text("PATCH CONTROL CENTER")
                .font(.caption.bold())
                .tracking(1.4)
                .foregroundStyle(.white.opacity(0.55))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 4)
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("DEVICE STATUS", systemImage: "shield.checkered")
                .font(.caption.bold())
                .foregroundStyle(.green)

            statusRow("iOS", AppInfo.osVersion, icon: "apple.logo")
            statusRow("Device", AppInfo.displayMachineName, icon: "iphone")
            statusRow("Support", appState.isSupported ? "SUPPORTED" : "UNSUPPORTED",
                      icon: "checkmark.seal.fill",
                      valueColor: appState.isSupported ? .green : .red)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.white.opacity(0.10)))
    }

    private var launchCard: some View {
        Button {
            openGame(scheme: "freefirevn")
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                Label("LAUNCH GAME", systemImage: "arrow.up.forward.app.fill")
                    .font(.caption.bold())
                    .foregroundStyle(.green)
                Text("Free Fire VN")
                    .font(.title3.bold())
                    .foregroundStyle(.white)
                Text("com.garena.ffvn")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.55))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.white.opacity(0.10)))
        }
    }

    private func statusRow(_ title: String, _ value: String, icon: String, valueColor: Color = .white) -> some View {
        HStack {
            Image(systemName: icon)
                .frame(width: 24)
                .foregroundStyle(.green)
            Text(title)
                .foregroundStyle(.white.opacity(0.55))
            Spacer()
            Text(value)
                .fontWeight(.bold)
                .foregroundStyle(valueColor)
        }
        .font(.subheadline)
    }

    private func openGame(scheme: String) {
        guard let url = URL(string: "\(scheme)://") else { return }
        UIApplication.shared.open(url, options: [:])
    }
}

// MARK: - Features
struct FeaturesView: View {
    @ObservedObject private var theme = RemoteAppTheme.shared
    @ObservedObject var patchStore: PatchProjectStore
    @EnvironmentObject private var licenseManager: LicenseManager

    @State private var selectedCategory: PatchCategory = .aim

    private enum PatchCategory: String, CaseIterable {
        case aim = "AIM"
        case mod = "MOD"
        case location = "ĐỊNH VỊ"

        var icon: String {
            switch self {
            case .aim: return "scope"
            case .mod: return "slider.horizontal.3"
            case .location: return "location.fill"
            }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 12) {
                    HStack(spacing: 10) {
                        ForEach(PatchCategory.allCases, id: \.self) { category in
                            Button {
                                selectedCategory = category
                            } label: {
                                VStack(spacing: 8) {
                                    Image(systemName: category.icon)
                                        .font(.title2)
                                    Text(category.rawValue)
                                        .font(.caption.bold())
                                }
                                .frame(maxWidth: .infinity, minHeight: 92)
                                .background(selectedCategory == category
                                            ? Color.green.opacity(0.28)
                                            : Color.white.opacity(0.07),
                                            in: RoundedRectangle(cornerRadius: 16))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16)
                                        .stroke(selectedCategory == category ? Color.green : Color.white.opacity(0.10))
                                )
                            }
                            .foregroundStyle(.white)
                        }
                    }

                    Text("PATCH")
                        .font(.caption.bold())
                        .foregroundStyle(.green)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if patchStore.adminPatches.isEmpty {
                        Text("Chưa có Patch")
                            .foregroundStyle(.white.opacity(0.55))
                            .frame(maxWidth: .infinity, minHeight: 120)
                    } else {
                        ForEach(patchStore.adminPatches) { patch in
                            HStack {
                                Image(systemName: "scope")
                                    .foregroundStyle(.green)
                                Text(patch.name)
                                    .foregroundStyle(.white)
                                Spacer()
                                Toggle("", isOn: Binding(
                                    get: { patchStore.isPatchActive(patch) },
                                    set: { enabled in
                                        if enabled { patchStore.applyAdminPatch(patch) }
                                        else if let item = patchStore.localItem(for: patch) { patchStore.restorePatch(item) }
                                    }
                                ))
                                .labelsHidden()
                                .tint(.green)
                            }
                            .padding(14)
                            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16))
                        }
                    }
                }
                .padding(20)
            }
            .background(
                LinearGradient(colors: [Color(red: 0.055, green: 0.085, blue: 0.14), .black],
                               startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            )
            .navigationTitle("Tính năng")
        }
    }
}

// MARK: - Settings
struct SettingsView: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject private var appLog = AppLog.shared
    @State private var showDiag = false
    @State private var showLogs = false
    @State private var showUnlock = false

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 12) {
                    settingsRow("Model", AppInfo.displayMachineName, icon: "cpu")
                    settingsRow("Phiên bản iOS", AppInfo.osVersion, icon: "apple.logo")

                    if appState.needsUnlock {
                        settingsButton("Mở khoá Sandbox", icon: "lock.open.fill") {
                            showUnlock = true
                        }
                    }

                    settingsButton("Sandbox Diagnostics", icon: "stethoscope") { showDiag = true }
                    settingsButton("Nhật ký hoạt động", icon: "doc.text.magnifyingglass") { showLogs = true }
                }
                .padding(20)
            }
            .background(
                LinearGradient(colors: [Color(red: 0.055, green: 0.085, blue: 0.14), .black],
                               startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            )
            .navigationTitle("Cài đặt")
        }
        .sheet(isPresented: $showDiag) { SandboxDiagnosticsView() }
        .sheet(isPresented: $showLogs) { LogView() }
        .sheet(isPresented: $showUnlock) { NavigationStack { UnlockView() } }
    }

    private func settingsRow(_ title: String, _ value: String, icon: String) -> some View {
        HStack {
            Image(systemName: icon).foregroundStyle(.green).frame(width: 24)
            Text(title).foregroundStyle(.white)
            Spacer()
            Text(value).foregroundStyle(.white.opacity(0.55))
        }
        .padding(14)
        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16))
    }

    private func settingsButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Image(systemName: icon).foregroundStyle(.green).frame(width: 24)
                Text(title).foregroundStyle(.white)
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.white.opacity(0.35))
            }
            .padding(14)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16))
        }
    }
}
