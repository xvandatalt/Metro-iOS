import SwiftUI
import MediaPlayer
import UniformTypeIdentifiers

/// 100% faithful port of Metro Android `PermissionActivity` (`activity_permission.xml` + `item_permission.xml`)
/// adapted for iOS 15's two local music sources:
/// 1. iTunes local synced library (strictly non-DRM / non-cloud Apple Music)
/// 2. App Sandbox Documents folder (`Files -> On My iPhone -> Metro`)
struct WelcomeView: View {
    @EnvironmentObject var prefs: PreferencesStore
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var l10n: LocalizationManager
    @Environment(\.colorScheme) var colorScheme

    @State private var iTunesDenied = false
    @State private var previewITunesCount: Int?
    @State private var previewDocumentsCount: Int?
    @State private var showingFileImporter = false
    @State private var isCheckingITunes = false
    @State private var isCheckingDocs = false

    private var theme: MetroThemeColors {
        MetroThemeColors.resolve(prefs: prefs, systemColorScheme: colorScheme)
    }

    private var canProceed: Bool {
        prefs.iTunesSourceEnabled || prefs.documentsSourceEnabled
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header (`BaselineGridTextView`, padding 32pt, 24sp Headline5)
            VStack(alignment: .leading, spacing: 4) {
                Text(welcomeHeaderText)
                    .font(CustomFontManager.shared.font(size: 24, weight: .regular))
                    .lineSpacing(6)
                    .foregroundColor(theme.textPrimary)
            }
            .padding(32)

            Rectangle()
                .fill(theme.divider)
                .frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    // Item 1: iTunes local synced library (non-DRM)
                    permissionRow(
                        number: "1",
                        title: l10n.string("welcome_itunes_title"),
                        summary: l10n.string("welcome_itunes_summary"),
                        buttonTitle: prefs.iTunesSourceEnabled
                            ? (previewITunesCount.map { l10n.format("welcome_itunes_granted", $0) } ?? l10n.string("welcome_itunes_button"))
                            : l10n.string("welcome_itunes_button"),
                        iconName: "music.note.house.fill",
                        isGranted: prefs.iTunesSourceEnabled,
                        isLoading: isCheckingITunes,
                        action: handleITunesTap
                    )

                    if iTunesDenied {
                        Text(l10n.string("permission_external_storage_denied"))
                            .font(CustomFontManager.shared.font(size: 12))
                            .foregroundColor(.red)
                            .padding(.leading, 56)
                            .padding(.trailing, 16)
                            .padding(.bottom, 8)
                    }

                    // Item 2: App Sandbox Documents folder
                    permissionRow(
                        number: "2",
                        title: l10n.string("welcome_documents_title"),
                        summary: l10n.string("welcome_documents_summary"),
                        buttonTitle: prefs.documentsSourceEnabled
                            ? (previewDocumentsCount.map { l10n.format("welcome_documents_enabled", $0) } ?? l10n.string("welcome_documents_button"))
                            : l10n.string("welcome_documents_button"),
                        iconName: "folder.fill",
                        isGranted: prefs.documentsSourceEnabled,
                        isLoading: isCheckingDocs,
                        action: handleDocumentsTap
                    )

                    // Optional quick import button under Documents source
                    Button {
                        showingFileImporter = true
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "square.and.arrow.down")
                                .font(.system(size: 14, weight: .semibold))
                            Text(l10n.string("welcome_import_files_button"))
                                .font(CustomFontManager.shared.font(size: 13, weight: .medium))
                        }
                        .foregroundColor(theme.accent)
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.plain)
                    .padding(.leading, 56)
                    .padding(.bottom, 16)
                }
                .padding(.top, 8)
            }

            if !canProceed {
                Text(l10n.string("welcome_select_one_hint"))
                    .font(CustomFontManager.shared.font(size: 12))
                    .foregroundColor(theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 4)
            }

            // Bottom Full-Width CTA (`finish`: Let's go)
            MetroFilledButton(
                title: l10n.string("lets_go"),
                backgroundColor: theme.accent,
                foregroundColor: theme.onAccent,
                isEnabled: canProceed
            ) {
                prefs.hasCompletedWelcome = true
                library.rescan()
            }
            .padding(16)
        }
        .background(theme.surface.ignoresSafeArea())
        .sheet(isPresented: $showingFileImporter) {
            DocumentPickerView(
                contentTypes: [.audio, .folder],
                allowsMultipleSelection: true
            ) { urls in
                guard !urls.isEmpty else { return }
                isCheckingDocs = true
                DispatchQueue.global(qos: .userInitiated).async {
                    _ = LibraryScanner.shared.importFilesToDocuments(urls)
                    let count = LibraryScanner.shared.scanDocumentsSandbox(blacklistPaths: [], minDurationSec: prefs.filterSongSeconds).count
                    DispatchQueue.main.async {
                        prefs.documentsSourceEnabled = true
                        previewDocumentsCount = count
                        isCheckingDocs = false
                    }
                }
            }
        }
    }

    private var welcomeHeaderText: AttributedString {
        let raw = l10n.format("message_welcome", "Metro")
        var attr = AttributedString(raw)
        if let range = attr.range(of: "Metro") {
            attr[range].font = CustomFontManager.shared.font(size: 24, weight: .bold)
        }
        return attr
    }

    @ViewBuilder
    private func permissionRow(
        number: String,
        title: String,
        summary: String,
        buttonTitle: String,
        iconName: String,
        isGranted: Bool,
        isLoading: Bool,
        action: @escaping () -> Void
    ) -> some View {
        HStack(alignment: .top, spacing: 16) {
            // 24x24 circular number badge tinted accent @ 22% (`item_permission.xml`)
            ZStack {
                Circle()
                    .fill(theme.badgeCircleFill)
                    .frame(width: 24, height: 24)
                Text(number)
                    .font(CustomFontManager.shared.font(size: 13, weight: .semibold))
                    .foregroundColor(theme.accent)
            }
            .padding(.top, 2)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(CustomFontManager.shared.font(size: 16, weight: .medium))
                    .foregroundColor(theme.textPrimary)

                Text(summary)
                    .font(CustomFontManager.shared.font(size: 14, weight: .regular))
                    .foregroundColor(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                if isLoading {
                    ProgressView()
                        .tint(theme.accent)
                        .padding(.top, 10)
                } else {
                    MetroOutlinedActionButton(
                        title: buttonTitle,
                        iconName: iconName,
                        accentColor: theme.accent,
                        isGranted: isGranted,
                        action: action
                    )
                    .padding(.top, 8)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 16)
    }

    private func handleITunesTap() {
        iTunesDenied = false
        if prefs.iTunesSourceEnabled {
            prefs.iTunesSourceEnabled = false
            previewITunesCount = nil
            return
        }
        isCheckingITunes = true
        LibraryScanner.shared.requestITunesAuthorization { status in
            if status == .authorized {
                DispatchQueue.global(qos: .userInitiated).async {
                    let count = LibraryScanner.shared.scanITunesLibrary(minDurationSec: prefs.filterSongSeconds).count
                    DispatchQueue.main.async {
                        prefs.iTunesSourceEnabled = true
                        previewITunesCount = count
                        isCheckingITunes = false
                    }
                }
            } else {
                isCheckingITunes = false
                iTunesDenied = true
            }
        }
    }

    private func handleDocumentsTap() {
        if prefs.documentsSourceEnabled {
            prefs.documentsSourceEnabled = false
            previewDocumentsCount = nil
            return
        }
        isCheckingDocs = true
        DispatchQueue.global(qos: .userInitiated).async {
            _ = LibraryScanner.shared.documentsDirectoryURL
            let count = LibraryScanner.shared.scanDocumentsSandbox(blacklistPaths: [], minDurationSec: prefs.filterSongSeconds).count
            DispatchQueue.main.async {
                prefs.documentsSourceEnabled = true
                previewDocumentsCount = count
                isCheckingDocs = false
            }
        }
    }
}
