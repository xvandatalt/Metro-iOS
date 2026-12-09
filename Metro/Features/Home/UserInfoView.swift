import SwiftUI
import UIKit
import PhotosUI

/// Manages `profile.jpg`, `banner.jpg`, and `custom_artist_images/` in Application Support.
final class UserImagesStore: ObservableObject {
    static let shared = UserImagesStore()

    @Published var profileImage: UIImage?
    @Published var bannerImage: UIImage?
    @Published var artistImageRevision: Int = 0

    private var baseDir: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("UserImages", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private var artistDir: URL {
        let dir = baseDir.appendingPathComponent("Artists", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    var profileURL: URL { baseDir.appendingPathComponent("profile.jpg") }
    var bannerURL: URL { baseDir.appendingPathComponent("banner.jpg") }

    private init() {
        reload()
    }

    func reload() {
        profileImage = UIImage(contentsOfFile: profileURL.path)
        bannerImage = UIImage(contentsOfFile: bannerURL.path)
        artistImageRevision += 1
    }

    func saveProfileImage(_ image: UIImage?) {
        if let img = image, let data = img.jpegData(compressionQuality: 0.9) {
            try? data.write(to: profileURL, options: .atomic)
            profileImage = img
        } else {
            try? FileManager.default.removeItem(at: profileURL)
            profileImage = nil
        }
    }

    func saveBannerImage(_ image: UIImage?) {
        if let img = image, let data = img.jpegData(compressionQuality: 0.9) {
            try? data.write(to: bannerURL, options: .atomic)
            bannerImage = img
        } else {
            try? FileManager.default.removeItem(at: bannerURL)
            bannerImage = nil
        }
    }

    func artistImageURL(for artistName: String) -> URL {
        let safe = artistName.lowercased().replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: ":", with: "_")
        return artistDir.appendingPathComponent("\(safe).jpg")
    }

    func customArtistImage(for artistName: String) -> UIImage? {
        UIImage(contentsOfFile: artistImageURL(for: artistName).path)
    }

    func saveCustomArtistImage(_ image: UIImage?, for artistName: String) {
        let url = artistImageURL(for: artistName)
        if let img = image, let data = img.jpegData(compressionQuality: 0.9) {
            try? data.write(to: url, options: .atomic)
        } else {
            try? FileManager.default.removeItem(at: url)
        }
        artistImageRevision += 1
    }
}

struct PhotoPickerView: UIViewControllerRepresentable {
    let onPick: (UIImage?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration()
        config.filter = .images
        config.selectionLimit = 1
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let onPick: (UIImage?) -> Void
        init(onPick: @escaping (UIImage?) -> Void) { self.onPick = onPick }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            picker.dismiss(animated: true)
            guard let provider = results.first?.itemProvider,
                  provider.canLoadObject(ofClass: UIImage.self) else {
                onPick(nil)
                return
            }
            provider.loadObject(ofClass: UIImage.self) { obj, _ in
                DispatchQueue.main.async {
                    self.onPick(obj as? UIImage)
                }
            }
        }
    }
}

struct UserInfoView: View {
    @EnvironmentObject var prefs: PreferencesStore
    @EnvironmentObject var l10n: LocalizationManager
    @ObservedObject private var images = UserImagesStore.shared
    @Environment(\.presentationMode) var presentationMode

    let theme: MetroThemeColors
    @State private var nameInput: String = ""
    @State private var pickingProfile = false
    @State private var pickingBanner = false

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 20) {
                    // Banner preview (21:10 card, 40pt corner radius)
                    ZStack(alignment: .bottomLeading) {
                        if let banner = images.bannerImage {
                            Image(uiImage: banner)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(height: 170)
                                .clipped()
                        } else {
                            LinearGradient(
                                colors: [theme.accent.opacity(0.65), theme.accent.opacity(0.2)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                            .frame(height: 170)
                        }

                        HStack(spacing: 12) {
                            Button { pickingBanner = true } label: {
                                Label(l10n.string("select_banner_photo"), systemImage: "photo")
                                    .font(CustomFontManager.shared.font(size: 13, weight: .semibold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(Color.black.opacity(0.55))
                                    .foregroundColor(.white)
                                    .clipShape(Capsule())
                            }
                            if images.bannerImage != nil {
                                Button { images.saveBannerImage(nil) } label: {
                                    Image(systemName: "trash")
                                        .padding(8)
                                        .background(Color.black.opacity(0.55))
                                        .foregroundColor(.white)
                                        .clipShape(Circle())
                                }
                            }
                        }
                        .padding(14)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                    .padding(.horizontal, 16)

                    // Circular profile avatar
                    VStack(spacing: 10) {
                        Group {
                            if let profile = images.profileImage {
                                Image(uiImage: profile)
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                            } else {
                                ZStack {
                                    Circle().fill(theme.badgeCircleFill)
                                    Image(systemName: "person.fill")
                                        .font(.system(size: 38))
                                        .foregroundColor(theme.accent)
                                }
                            }
                        }
                        .frame(width: 96, height: 96)
                        .clipShape(Circle())
                        .onTapGesture { pickingProfile = true }

                        HStack(spacing: 16) {
                            Button(l10n.string("set_photo")) { pickingProfile = true }
                                .font(CustomFontManager.shared.font(size: 14, weight: .semibold))
                                .foregroundColor(theme.accent)
                            if images.profileImage != nil {
                                Button(l10n.string("remove_photo")) { images.saveProfileImage(nil) }
                                    .font(CustomFontManager.shared.font(size: 14, weight: .medium))
                                    .foregroundColor(.red)
                            }
                        }
                    }

                    // Display name
                    VStack(alignment: .leading, spacing: 6) {
                        Text(l10n.string("user_name"))
                            .font(CustomFontManager.shared.font(size: 13, weight: .medium))
                            .foregroundColor(theme.textSecondary)
                        TextField(l10n.string("user_name"), text: $nameInput)
                            .font(CustomFontManager.shared.font(size: 16))
                            .padding(14)
                            .background(theme.cardSurface)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .padding(.horizontal, 16)

                    MetroFilledButton(
                        title: l10n.string("save"),
                        backgroundColor: theme.accent,
                        foregroundColor: theme.onAccent
                    ) {
                        prefs.userName = nameInput.trimmingCharacters(in: .whitespacesAndNewlines)
                        presentationMode.wrappedValue.dismiss()
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.vertical, 16)
            }
            .background(theme.surface.ignoresSafeArea())
            .navigationTitle(l10n.string("profile"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(l10n.string("close")) { presentationMode.wrappedValue.dismiss() }
                }
            }
        }
        .onAppear {
            nameInput = prefs.userName.isEmpty ? l10n.string("user_name") : prefs.userName
        }
        .sheet(isPresented: $pickingProfile) {
            PhotoPickerView { img in
                if let img = img { images.saveProfileImage(img) }
            }
        }
        .sheet(isPresented: $pickingBanner) {
            PhotoPickerView { img in
                if let img = img { images.saveBannerImage(img) }
            }
        }
    }
}
