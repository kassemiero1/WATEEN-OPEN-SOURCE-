import PhotosUI
import SwiftUI

/// Settings, opened over everything from Profile's gear (WHOOP). Held outside the Profile
/// page so a language switch, which rebuilds the views, keeps it open.
@MainActor
final class SettingsPresenter: ObservableObject {
    static let shared = SettingsPresenter()
    @Published var isOpen = false
}

/// The profile picture, kept on this iPhone only (it is never uploaded or sent anywhere).
@MainActor
final class ProfilePhoto: ObservableObject {
    static let shared = ProfilePhoto()
    @Published private(set) var image: UIImage?

    private static var url: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("profile-photo.jpg")
    }

    private init() {
        image = (try? Data(contentsOf: Self.url)).flatMap(UIImage.init(data:))
    }

    /// Saves a picked photo, cut to a centred square of 600 px.
    func set(_ data: Data) {
        guard let picked = UIImage(data: data) else { return }
        let side = min(picked.size.width, picked.size.height)
        let crop = CGRect(x: (picked.size.width - side) / 2, y: (picked.size.height - side) / 2, width: side, height: side)
        let out = UIGraphicsImageRenderer(size: CGSize(width: 600, height: 600)).image { _ in
            picked.draw(in: CGRect(x: -crop.minX * 600 / side, y: -crop.minY * 600 / side,
                                   width: picked.size.width * 600 / side, height: picked.size.height * 600 / side))
        }
        guard let jpg = out.jpegData(compressionQuality: 0.85), (try? jpg.write(to: Self.url, options: .atomic)) != nil else { return }
        image = out
    }

    func remove() {
        try? FileManager.default.removeItem(at: Self.url)
        image = nil
    }
}

/// The round profile picture: the photo, or the name's first letter on black (WHOOP shows
/// a black circle until a photo is set).
struct ProfileAvatar: View {
    var size: CGFloat = 32
    @ObservedObject private var photo = ProfilePhoto.shared
    @AppStorage(SettingsKey.name) private var name = ""

    var body: some View {
        Group {
            if let img = photo.image {
                Image(uiImage: img).resizable().scaledToFill()
            } else {
                Text(String((name.isEmpty ? "و" : name).prefix(1)))
                    .font(.w(size * 0.4, .semibold)).foregroundStyle(.white.opacity(0.85))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(hex: 0x050505))
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}

/// Profile's big picture: tap to choose a photo; press and hold to remove it.
struct ProfilePhotoButton: View {
    var size: CGFloat = 100
    @ObservedObject private var photo = ProfilePhoto.shared
    @State private var item: PhotosPickerItem?

    var body: some View {
        PhotosPicker(selection: $item, matching: .images) {
            ProfileAvatar(size: size)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tr("Profile picture"))
        .accessibilityHint(tr("Choose a photo"))
        .contextMenu {
            if photo.image != nil {
                Button(tr("Remove photo"), systemImage: "trash", role: .destructive) { photo.remove() }
            }
        }
        .onChange(of: item) { _, new in
            guard let new else { return }
            Task {
                if let data = try? await new.loadTransferable(type: Data.self) { photo.set(data) }
                item = nil
            }
        }
    }
}

/// A toolbar button drawn bare, as WHOOP's are: no iOS 26 glass bubble behind it.
struct BareToolbarItem<Label: View>: ViewModifier {
    let placement: ToolbarItemPlacement
    let label: () -> Label

    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content.toolbar { ToolbarItem(placement: placement) { label() }.sharedBackgroundVisibility(.hidden) }
        } else {
            content.toolbar { ToolbarItem(placement: placement) { label() } }
        }
    }
}

extension View {
    func bareToolbarItem<L: View>(_ placement: ToolbarItemPlacement, @ViewBuilder _ label: @escaping () -> L) -> some View {
        modifier(BareToolbarItem(placement: placement, label: label))
    }
}
