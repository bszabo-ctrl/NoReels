import SwiftUI
import Photos
import PhotosUI
import UIKit

/// Az „Új bejegyzés” képernyő, az Instagram app mintájára: felül X · cím · Tovább, alatta a
/// kiválasztott fotó nagyban, a fotók rácsa (az első csempe a kamera), alul Bejegyzés/Történet
/// kapcsoló. A „Tovább” az Instagram saját feltöltésének adja át a fotót (vágás, szűrő, felirat
/// onnan az Instagram szerkesztőjében folytatódik).
struct CreatePostView: View {
    let store: WebViewStore
    @Environment(\.dismiss) private var dismiss

    @State private var library = PhotoLibraryModel()
    @State private var selection: Selection?
    @State private var mode: Mode = .post
    @State private var preview: UIImage?
    @State private var sending = false
    @State private var showCamera = false
    @State private var sendFailed = false

    /// Az alsó váltó módjai, mint az Instagram appban (weben csak ez a kettő hozható létre).
    enum Mode: CaseIterable, Identifiable {
        case post, story
        var id: Self { self }

        var label: LocalizedStringKey { self == .post ? "POST" : "STORY" }
        var title: LocalizedStringKey { self == .post ? "New post" : "New story" }
        var webKind: WebViewStore.CreateKind { self == .post ? .post : .story }
    }

    enum Selection: Equatable {
        case asset(PHAsset)
        case captured(UIImage)
    }

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 1.5), count: 4)

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                header
                previewBox
                content
            }

            modeSwitcher

            if sending {
                Color.black.opacity(0.45).ignoresSafeArea()
                ProgressView().controlSize(.large).tint(.white)
            }
        }
        .preferredColorScheme(.dark)
        .task { await library.prepare() }
        .onChange(of: library.assets) { _, assets in
            if selection == nil, let first = assets.first { select(.asset(first)) }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { image in
                if let image { select(.captured(image)) }
            }
            .ignoresSafeArea()
        }
        .alert("Couldn't send the photo to Instagram. Try again.", isPresented: $sendFailed) {
            Button("OK", role: .cancel) {}
        }
    }

    // MARK: Felső sor

    private var header: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .glassCircle()
            .accessibilityLabel("Close")

            Spacer()

            Button(action: send) {
                Text("Next")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(selection == nil ? Color.secondary : Color(red: 0.36, green: 0.55, blue: 1))
                    .padding(.horizontal, 16)
                    .frame(height: 44)
            }
            .buttonStyle(.plain)
            .glassCapsule()
            .disabled(selection == nil || sending)
        }
        .overlay {
            Text(mode.title)
                .font(.system(size: 17, weight: .bold))
                .contentTransition(.opacity)
                .allowsHitTesting(false)
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 10)
    }

    // MARK: Előnézet

    private var previewBox: some View {
        GeometryReader { geo in
            ZStack {
                Color(white: 0.06)
                if let preview {
                    Image(uiImage: preview)
                        .resizable()
                        .scaledToFit()
                        .transition(.opacity)
                }
            }
            .frame(width: geo.size.width, height: geo.size.width)
            .clipped()
        }
        .aspectRatio(1, contentMode: .fit)
        .animation(.easeOut(duration: 0.15), value: preview)
    }

    // MARK: Fotók

    @ViewBuilder
    private var content: some View {
        switch library.status {
        case .authorized, .limited:
            VStack(spacing: 0) {
                HStack {
                    HStack(spacing: 4) {
                        Text("Recents")
                        Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold))
                    }
                    .font(.system(size: 17, weight: .bold))
                    Spacer()
                    if library.status == .limited {
                        Button("Manage") { library.manageLimitedSelection() }
                            .font(.system(size: 15, weight: .semibold))
                            .buttonStyle(.plain)
                            .padding(.horizontal, 14)
                            .frame(height: 32)
                            .glassCapsule()
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

                ScrollView {
                    LazyVGrid(columns: columns, spacing: 1.5) {
                        cameraTile
                        ForEach(library.assets, id: \.localIdentifier) { asset in
                            AssetThumbnail(asset: asset, manager: library.imageManager)
                                .overlay {
                                    if selection == .asset(asset) {
                                        Color.white.opacity(0.35)
                                    }
                                }
                                .contentShape(Rectangle())
                                .onTapGesture { select(.asset(asset)) }
                        }
                    }
                    .padding(.bottom, 90)
                }
            }
        case .notDetermined:
            Spacer()
        default:
            VStack(spacing: 14) {
                Spacer()
                Image(systemName: "photo.on.rectangle.angled")
                    .font(.system(size: 44, weight: .light))
                    .foregroundStyle(.secondary)
                Text("Allow access to your photos")
                    .font(.system(size: 20, weight: .bold))
                Text("To post, NoReels needs access to your photos. They're only sent to Instagram when you tap Next.")
                    .font(.system(size: 15))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                .buttonStyle(.borderedProminent)
                .padding(.top, 6)
                Spacer()
            }
        }
    }

    private var cameraTile: some View {
        Button { showCamera = true } label: {
            Color(white: 0.14)
                .aspectRatio(1, contentMode: .fill)
                .overlay {
                    Image(systemName: "camera")
                        .font(.system(size: 24, weight: .regular))
                        .foregroundStyle(.white)
                }
        }
        .buttonStyle(.plain)
        .disabled(!UIImagePickerController.isSourceTypeAvailable(.camera))
        .accessibilityLabel("Camera")
    }

    // MARK: Bejegyzés · Történet

    /// Sima szöveges sor, mint az appban: a kiválasztott fehér és középen áll, a többi szürke.
    /// Koppintással vagy oldalra húzással lehet váltani.
    private var modeSwitcher: some View {
        GeometryReader { geo in
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 24) {
                        ForEach(Mode.allCases) { item in
                            Button { choose(item) } label: {
                                Text(item.label)
                                    .font(.system(size: 15, weight: .bold))
                                    .tracking(0.6)
                                    .foregroundStyle(mode == item ? Color.white : Color.white.opacity(0.55))
                                    .fixedSize()
                                    .frame(height: 44)
                            }
                            .buttonStyle(.plain)
                            .id(item)
                        }
                    }
                    .padding(.horizontal, geo.size.width / 2)
                }
                .scrollDisabled(true)
                .onAppear { proxy.scrollTo(mode, anchor: .center) }
                .onChange(of: mode) { _, new in
                    withAnimation(.snappy(duration: 0.28)) { proxy.scrollTo(new, anchor: .center) }
                }
            }
        }
        .frame(height: 44)
        .padding(.bottom, 6)
        .background(alignment: .bottom) {
            LinearGradient(colors: [.black.opacity(0), .black.opacity(0.85), .black],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: 110)
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false)
        }
        .gesture(
            DragGesture(minimumDistance: 24).onEnded { value in
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                step(value.translation.width < 0 ? 1 : -1)
            }
        )
    }

    private func choose(_ item: Mode) {
        guard item != mode else { return }
        UISelectionFeedbackGenerator().selectionChanged()
        withAnimation(.easeOut(duration: 0.18)) { mode = item }
    }

    private func step(_ delta: Int) {
        let all = Mode.allCases
        guard let i = all.firstIndex(of: mode) else { return }
        let j = min(max(i + delta, 0), all.count - 1)
        choose(all[j])
    }

    // MARK: Műveletek

    private func select(_ item: Selection) {
        selection = item
        switch item {
        case .captured(let image):
            preview = image
        case .asset(let asset):
            Task {
                let image = await library.image(for: asset, targetSize: CGSize(width: 1200, height: 1200))
                if selection == .asset(asset) { preview = image }
            }
        }
    }

    private func send() {
        guard let selection, !sending else { return }
        sending = true
        Task {
            let jpeg: Data?
            switch selection {
            case .captured(let image): jpeg = PhotoLibraryModel.jpeg(from: image)
            case .asset(let asset): jpeg = await library.jpegData(for: asset)
            }
            guard let jpeg else { sending = false; sendFailed = true; return }
            let ok = await store.create(mode.webKind, jpeg: jpeg)
            sending = false
            if ok { dismiss() } else { sendFailed = true }
        }
    }
}

// MARK: - Fotótár

@MainActor
@Observable
final class PhotoLibraryModel {
    var status: PHAuthorizationStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    var assets: [PHAsset] = []
    @ObservationIgnored let imageManager = PHCachingImageManager()

    func prepare() async {
        if status == .notDetermined {
            status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        }
        load()
    }

    func load() {
        guard status == .authorized || status == .limited else { return }
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.fetchLimit = 500
        let result = PHAsset.fetchAssets(with: .image, options: options)
        var list: [PHAsset] = []
        result.enumerateObjects { asset, _, _ in list.append(asset) }
        assets = list
    }

    /// Korlátozott hozzáférésnél: a felhasználó további fotókat választhat ki.
    func manageLimitedSelection() {
        guard let root = UIApplication.shared.connectedScenes
            .compactMap({ ($0 as? UIWindowScene)?.keyWindow?.rootViewController }).first else { return }
        var top = root
        while let presented = top.presentedViewController { top = presented }
        PHPhotoLibrary.shared().presentLimitedLibraryPicker(from: top) { [weak self] _ in
            Task { @MainActor in self?.load() }
        }
    }

    func image(for asset: PHAsset, targetSize: CGSize) async -> UIImage? {
        await withCheckedContinuation { continuation in
            let options = PHImageRequestOptions()
            options.deliveryMode = .highQualityFormat
            options.isNetworkAccessAllowed = true
            options.resizeMode = .fast
            imageManager.requestImage(for: asset, targetSize: targetSize, contentMode: .aspectFit,
                                      options: options) { image, _ in
                continuation.resume(returning: image)
            }
        }
    }

    /// A feltöltéshez: legfeljebb 2160 pontos JPEG (az Instagram is ekkorára méretez).
    func jpegData(for asset: PHAsset) async -> Data? {
        guard let image = await image(for: asset, targetSize: CGSize(width: 2160, height: 2160)) else { return nil }
        return Self.jpeg(from: image)
    }

    nonisolated static func jpeg(from image: UIImage) -> Data? {
        let maxSide: CGFloat = 2160
        let size = image.size
        let scale = min(1, maxSide / max(size.width, size.height))
        let target = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return resized.jpegData(compressionQuality: 0.9)
    }
}

private struct AssetThumbnail: View {
    let asset: PHAsset
    let manager: PHCachingImageManager
    @State private var image: UIImage?

    var body: some View {
        Color(white: 0.1)
            .aspectRatio(1, contentMode: .fill)
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                }
            }
            .clipped()
            .task(id: asset.localIdentifier) {
                image = await withCheckedContinuation { continuation in
                    let options = PHImageRequestOptions()
                    options.deliveryMode = .highQualityFormat
                    options.isNetworkAccessAllowed = true
                    options.resizeMode = .fast
                    manager.requestImage(for: asset, targetSize: CGSize(width: 240, height: 240),
                                         contentMode: .aspectFill, options: options) { image, _ in
                        continuation.resume(returning: image)
                    }
                }
            }
    }
}

/// Fotó készítése a kamerával (az első csempe).
private struct CameraPicker: UIViewControllerRepresentable {
    let completion: (UIImage?) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            parent.completion(info[.originalImage] as? UIImage)
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.completion(nil)
            parent.dismiss()
        }
    }
}

private extension View {
    @ViewBuilder
    func glassCircle() -> some View {
        if #available(iOS 26.0, *) {
            glassEffect(.regular.interactive(), in: Circle())
        } else {
            background(.ultraThinMaterial, in: Circle())
        }
    }

    @ViewBuilder
    func glassCapsule() -> some View {
        if #available(iOS 26.0, *) {
            glassEffect(.regular.interactive(), in: Capsule())
        } else {
            background(.ultraThinMaterial, in: Capsule())
        }
    }
}
