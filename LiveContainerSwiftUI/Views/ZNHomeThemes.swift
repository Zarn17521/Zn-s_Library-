import SwiftUI
import AVFoundation
import UniformTypeIdentifiers

/// Home Screen themes, stored as the wallpaper style. Built-in artwork is original
/// and procedural; the custom theme uses the person's own photo, video or colours.
enum ZNHomeTheme: String, CaseIterable, Identifiable {
    case light = "theme.light"
    case dark = "theme.dark"
    case aurora = "theme.aurora"
    case neon = "theme.neon"
    case retro = "theme.retro"
    case carbon = "theme.carbon"
    case custom = "theme.custom"
    case customDarkText = "theme.custom.darktext"

    var id: String { rawValue }
    var title: String {
        switch self {
        case .light: return "Light"
        case .dark: return "Dark"
        case .aurora: return "Aurora Wave"
        case .neon: return "Neon Grid"
        case .retro: return "Pixel Retro"
        case .carbon: return "Carbon Green"
        case .custom, .customDarkText: return "Custom"
        }
    }
    /// Pale wallpapers take dark text and the light appearance.
    var isLight: Bool { self == .light || self == .customDarkText }
    var isCustom: Bool { self == .custom || self == .customDarkText }
    static let builtIn: [ZNHomeTheme] = [.light, .dark, .aurora, .neon, .retro, .carbon]
}

/// Settings > Themes.
struct ZNThemeSettings: View {
    @AppStorage("LiveBoardWallpaperStyle", store: LCUtils.appGroupUserDefault) private var wallpaperStyle = "red"
    @AppStorage("StrataSelectedWallpaper", store: LCUtils.appGroupUserDefault) private var selectedWallpaper = ""
    @AppStorage("StrataSwitchboardAMOLEDDark", store: LCUtils.appGroupUserDefault) private var switchboardDark = false

    var body: some View {
        Form {
            Section("Themes") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 12)], spacing: 12) {
                    Button {
                        wallpaperStyle = "red"
                        selectedWallpaper = ""
                        switchboardDark = false
                    } label: {
                        VStack(spacing: 5) {
                            LinearGradient(colors: [Color(red: 0.035, green: 0.30, blue: 0.58), Color(red: 0.20, green: 0.72, blue: 0.86)], startPoint: .topLeading, endPoint: .bottomTrailing)
                                .aspectRatio(0.65, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 14))
                                .overlay(alignment: .topTrailing) { if ZNHomeTheme(rawValue: wallpaperStyle) == nil { Image(systemName: "checkmark.circle.fill").padding(6).foregroundStyle(.white) } }
                            Text("Original").font(.caption).lineLimit(1)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Apply Original theme")
                    ForEach(ZNHomeTheme.builtIn) { theme in
                        Button {
                            wallpaperStyle = theme.rawValue
                            selectedWallpaper = ""
                            if theme == .light { switchboardDark = false }
                            if theme == .dark { switchboardDark = true }
                        } label: {
                            VStack(spacing: 5) {
                                ZNThemeWallpaper(theme: theme)
                                    .aspectRatio(0.65, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 14))
                                    .overlay(alignment: .topTrailing) { if wallpaperStyle == theme.rawValue { Image(systemName: "checkmark.circle.fill").padding(6).foregroundStyle(.blue) } }
                                Text(theme.title.loc).font(.caption).lineLimit(1)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Apply \(theme.title) theme")
                    }
                }
                .padding(.vertical, 8)
                Text("Themes change the Home Screen and Settings and apply immediately.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            ZNCustomThemeSection()
            ZNWallpaperMusicSection()
        }
    }
}

/// The classic blue of the Original look, matching the Home Screen.
struct ZNOriginalWallpaper: View {
    var body: some View {
        LinearGradient(colors: [Color(red: 0.035, green: 0.30, blue: 0.58), Color(red: 0.04, green: 0.52, blue: 0.76), Color(red: 0.20, green: 0.72, blue: 0.86)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

@MainActor struct ZNThemeWallpaper: View {
    let theme: ZNHomeTheme
    /// False shows a live wallpaper as a still frame.
    var playing = false
    var body: some View {
        GeometryReader { geometry in
            art(width: geometry.size.width, height: geometry.size.height)
                .frame(width: geometry.size.width, height: geometry.size.height)
                .clipped()
        }
    }

    @ViewBuilder private func art(width: CGFloat, height: CGFloat) -> some View {
        switch theme {
        case .light:
            LinearGradient(colors: [Color(white: 0.97), Color(red: 0.86, green: 0.89, blue: 0.94)], startPoint: .top, endPoint: .bottom)
        case .dark:
            LinearGradient(colors: [Color(white: 0.11), .black], startPoint: .top, endPoint: .bottom)
        case .aurora:
            ZStack {
                LinearGradient(colors: [Color(red: 0.01, green: 0.09, blue: 0.27), Color(red: 0.02, green: 0.28, blue: 0.55)], startPoint: .top, endPoint: .bottom)
                ForEach(0..<4, id: \.self) { index in
                    ZNWaveShape(level: 0.42 + CGFloat(index) * 0.13, height: 0.09, phase: CGFloat(index) * 0.23)
                        .fill(Color(red: 0.35, green: 0.75, blue: 0.95).opacity(0.13))
                }
            }
        case .neon:
            ZStack {
                LinearGradient(colors: [Color(red: 0.07, green: 0.01, blue: 0.18), Color(red: 0.32, green: 0.03, blue: 0.36), .black], startPoint: .top, endPoint: .bottom)
                ZNPerspectiveGrid().stroke(Color(red: 0.95, green: 0.25, blue: 0.85).opacity(0.55), lineWidth: 1)
            }
        case .retro:
            ZStack {
                Color(red: 0.08, green: 0.17, blue: 0.09)
                ZNPixelChecker(size: 14).fill(Color(red: 0.55, green: 0.72, blue: 0.3).opacity(0.09))
            }
        case .custom, .customDarkText:
            ZNCustomWallpaper(playing: playing)
        case .carbon:
            ZStack {
                Color(white: 0.055)
                RadialGradient(colors: [Color(red: 0.25, green: 0.8, blue: 0.2).opacity(0.42), .clear], center: .bottomLeading, startRadius: 0, endRadius: max(width, height) * 0.75)
                ZNDiagonalLines(spacing: 18).stroke(.white.opacity(0.035), lineWidth: 5)
            }
        }
    }
}

private enum ZNCustomThemeKey {
    static let media = "ZNCustomWallpaperID"
    static let top = "ZNCustomThemeTop"
    static let bottom = "ZNCustomThemeBottom"
    static let defaultTop = "0.20,0.10,0.35"
    static let defaultBottom = "0.03,0.03,0.10"

    static func color(_ value: String) -> Color {
        let parts = value.split(separator: ",").compactMap { Double($0) }
        guard parts.count == 3 else { return .black }
        return Color(red: parts[0], green: parts[1], blue: parts[2])
    }
    static func string(_ color: Color) -> String {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return "\(red),\(green),\(blue)"
    }
}

/// The person's photo or looping video, or their two colours when neither is set.
@MainActor private struct ZNCustomWallpaper: View {
    let playing: Bool
    @ObservedObject private var wallpapers = StrataWallpapers.shared
    @AppStorage(ZNCustomThemeKey.media, store: LCUtils.appGroupUserDefault) private var mediaID = ""
    @AppStorage(ZNCustomThemeKey.top, store: LCUtils.appGroupUserDefault) private var top = ZNCustomThemeKey.defaultTop
    @AppStorage(ZNCustomThemeKey.bottom, store: LCUtils.appGroupUserDefault) private var bottom = ZNCustomThemeKey.defaultBottom

    var body: some View {
        ZStack {
            LinearGradient(colors: [ZNCustomThemeKey.color(top), ZNCustomThemeKey.color(bottom)], startPoint: .top, endPoint: .bottom)
            if let item = wallpapers.items.first(where: { $0.id == mediaID }) {
                // The still frame stays underneath until the video is ready.
                if let image = wallpapers.image(item) {
                    Color.clear.overlay(Image(uiImage: image).resizable().scaledToFill()).clipped()
                }
                if item.live && playing {
                    StrataLiveWallpaper(url: wallpapers.url(item), playing: true)
                }
            }
        }
        .allowsHitTesting(false)
    }
}

@MainActor private struct ZNCustomThemeSection: View {
    @ObservedObject private var wallpapers = StrataWallpapers.shared
    @AppStorage("LiveBoardWallpaperStyle", store: LCUtils.appGroupUserDefault) private var wallpaperStyle = "red"
    @AppStorage(ZNCustomThemeKey.media, store: LCUtils.appGroupUserDefault) private var mediaID = ""
    @AppStorage(ZNCustomThemeKey.top, store: LCUtils.appGroupUserDefault) private var top = ZNCustomThemeKey.defaultTop
    @AppStorage(ZNCustomThemeKey.bottom, store: LCUtils.appGroupUserDefault) private var bottom = ZNCustomThemeKey.defaultBottom
    @State private var choosing = false
    @State private var importing = false
    @State private var errorText: String?

    private var theme: ZNHomeTheme? { ZNHomeTheme(rawValue: wallpaperStyle) }
    private var isSelected: Bool { theme?.isCustom == true }

    private func select() {
        if !isSelected { wallpaperStyle = ZNHomeTheme.custom.rawValue }
    }
    private func colorBinding(_ value: Binding<String>) -> Binding<Color> {
        Binding(get: { ZNCustomThemeKey.color(value.wrappedValue) },
                set: { value.wrappedValue = ZNCustomThemeKey.string($0); select() })
    }
    private func replaceMedia(with id: String) {
        if let old = wallpapers.items.first(where: { $0.id == mediaID }) { wallpapers.remove(old) }
        mediaID = id
    }

    var body: some View {
        Section("Custom theme") {
            Button {
                select()
            } label: {
                HStack {
                    ZNThemeWallpaper(theme: .custom)
                        .frame(width: 44, height: 68).clipShape(RoundedRectangle(cornerRadius: 8))
                    Text("Use custom theme").foregroundStyle(.primary)
                    Spacer()
                    if isSelected { Image(systemName: "checkmark.circle.fill").foregroundStyle(.blue) }
                }
            }
            Button {
                errorText = nil
                choosing = true
            } label: { Label("Choose photo or live wallpaper (video)", systemImage: "photo.on.rectangle.angled") }
                .disabled(importing)
            if importing { ProgressView("Adding wallpaper…") }
            if let errorText { Text(errorText).font(.footnote).foregroundStyle(.red) }
            if !mediaID.isEmpty {
                Button(role: .destructive) { replaceMedia(with: "") } label: { Label("Remove photo or video", systemImage: "trash") }
            }
            ColorPicker("Top colour", selection: colorBinding($top), supportsOpacity: false)
            ColorPicker("Bottom colour", selection: colorBinding($bottom), supportsOpacity: false)
            Toggle("Dark text (for bright wallpapers)", isOn: Binding(
                get: { theme == .customDarkText },
                set: { wallpaperStyle = ($0 ? ZNHomeTheme.customDarkText : .custom).rawValue }))
            Text("A short video loops silently as a live wallpaper. It uses more battery and memory, and pauses in Low Memory Mode, with Reduce Motion, or when the phone is hot. Colours show when no photo or video is chosen.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .sheet(isPresented: $choosing) {
            StrataWallpaperMediaPicker { image, video, error in
                choosing = false
                if let error { errorText = error }
                if let image {
                    do { replaceMedia(with: try wallpapers.add(image: image).id); select() }
                    catch { errorText = error.localizedDescription }
                } else if let video {
                    importing = true
                    Task { @MainActor in
                        defer { importing = false; try? FileManager.default.removeItem(at: video) }
                        do { replaceMedia(with: try await wallpapers.add(video: video).id); select() }
                        catch { errorText = error.localizedDescription }
                    }
                }
            }
        }
    }
}

private enum ZNWallpaperMusicKey {
    static let enabled = "ZNWallpaperMusicEnabled"
    static let file = "ZNWallpaperMusicFile"
    static let name = "ZNWallpaperMusicName"
    static let volume = "ZNWallpaperMusicVolume"
}

/// Loops music behind the custom wallpaper on the Home Screen. It uses the ambient audio
/// category, so the silent switch mutes it and other apps' audio keeps playing.
@MainActor final class ZNWallpaperMusic {
    static let shared = ZNWallpaperMusic()
    static let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Artwork/Music", isDirectory: true)
    private var player: AVQueuePlayer?
    private var looper: AVPlayerLooper?
    private var current: URL?
    private var monitor: Timer?

    /// nil stops the music.
    func play(_ url: URL?, volume: Float) {
        guard let url else { return stop() }
        if url != current {
            stop()
            let player = AVQueuePlayer()
            looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
            self.player = player
            current = url
            // Multitask windows sit over the Home Screen without hiding it, so check for them.
            monitor = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
                Task { @MainActor in ZNWallpaperMusic.shared.resumeUnlessMultitasking() }
            }
        }
        player?.volume = volume
        resumeUnlessMultitasking()
    }

    private func resumeUnlessMultitasking() {
        guard let player else { return }
        if MultitaskManager.isMultitasking() {
            player.pause()
        } else if player.timeControlStatus == .paused {
            try? AVAudioSession.sharedInstance().setCategory(.ambient)
            player.play()
        }
    }

    private func stop() {
        monitor?.invalidate(); monitor = nil
        player?.pause(); player = nil; looper = nil; current = nil
    }

    /// Copies the chosen file into the app, replacing the previous one.
    static func importFile(_ source: URL) throws -> String {
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = UUID().uuidString + "." + source.pathExtension.lowercased()
        try FileManager.default.copyItem(at: source, to: directory.appendingPathComponent(file))
        return file
    }
}

/// Keeps the music in step with the settings while `active` says the Home Screen is showing.
@MainActor struct ZNWallpaperMusicPlayback: ViewModifier {
    let active: Bool
    @ObservedObject private var wallpapers = StrataWallpapers.shared
    @AppStorage(ZNWallpaperMusicKey.enabled, store: LCUtils.appGroupUserDefault) private var enabled = false
    @AppStorage(ZNWallpaperMusicKey.file, store: LCUtils.appGroupUserDefault) private var file = ""
    @AppStorage(ZNWallpaperMusicKey.volume, store: LCUtils.appGroupUserDefault) private var volume = 0.5
    @AppStorage(ZNCustomThemeKey.media, store: LCUtils.appGroupUserDefault) private var mediaID = ""

    init(active: Bool) { self.active = active }

    /// The chosen music file, or else the live wallpaper's own sound.
    private var source: URL? {
        guard active, enabled else { return nil }
        if !file.isEmpty { return ZNWallpaperMusic.directory.appendingPathComponent(file) }
        return wallpapers.items.first(where: { $0.id == mediaID && $0.live }).map { wallpapers.url($0) }
    }

    private struct Target: Equatable {
        let source: URL?
        let volume: Double
    }

    func body(content: Content) -> some View {
        let target = Target(source: source, volume: volume)
        content
            .onAppear { sync(target) }
            // Use the value passed in: before iOS 17 this closure still sees the previous view.
            .onChange(of: target) { sync($0) }
            .onDisappear { ZNWallpaperMusic.shared.play(nil, volume: 0) }
    }

    private func sync(_ target: Target) { ZNWallpaperMusic.shared.play(target.source, volume: Float(target.volume)) }
}

@MainActor private struct ZNWallpaperMusicSection: View {
    @AppStorage(ZNWallpaperMusicKey.enabled, store: LCUtils.appGroupUserDefault) private var enabled = false
    @AppStorage(ZNWallpaperMusicKey.file, store: LCUtils.appGroupUserDefault) private var file = ""
    @AppStorage(ZNWallpaperMusicKey.name, store: LCUtils.appGroupUserDefault) private var name = ""
    @AppStorage(ZNWallpaperMusicKey.volume, store: LCUtils.appGroupUserDefault) private var volume = 0.5
    @State private var choosing = false
    @State private var errorText: String?

    private func replaceFile(with new: String, name newName: String) {
        if !file.isEmpty { try? FileManager.default.removeItem(at: ZNWallpaperMusic.directory.appendingPathComponent(file)) }
        file = new
        name = newName
    }

    var body: some View {
        Section("Background music") {
            Toggle("Play background music", isOn: $enabled)
            if enabled {
                Button { errorText = nil; choosing = true } label: { Label("Choose music file", systemImage: "music.note") }
                if !file.isEmpty {
                    Text(name).font(.footnote).lineLimit(1)
                    Button(role: .destructive) { replaceFile(with: "", name: "") } label: { Label("Remove music", systemImage: "trash") }
                }
                HStack {
                    Image(systemName: "speaker.fill")
                    Slider(value: $volume, in: 0...1)
                    Image(systemName: "speaker.wave.3.fill")
                }
                if let errorText { Text(errorText).font(.footnote).foregroundStyle(.red) }
            }
            Text("Plays on the Home Screen while the custom theme is selected. Without a music file, the live wallpaper video's own sound is used. The silent switch mutes it.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.audio, .movie]) { result in
            do {
                let source = try result.get()
                replaceFile(with: try ZNWallpaperMusic.importFile(source), name: source.lastPathComponent)
            } catch { errorText = error.localizedDescription }
        }
    }
}

private struct ZNWaveShape: Shape {
    let level: CGFloat
    let height: CGFloat
    let phase: CGFloat
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let start = rect.height * (level + height * sin(phase * 2 * .pi))
        path.move(to: CGPoint(x: 0, y: start))
        for step in 1...40 {
            let t = CGFloat(step) / 40
            path.addLine(to: CGPoint(x: rect.width * t, y: rect.height * (level + height * sin((t + phase) * 2 * .pi))))
        }
        path.addLine(to: CGPoint(x: rect.width, y: rect.height))
        path.addLine(to: CGPoint(x: 0, y: rect.height))
        path.closeSubpath()
        return path
    }
}

private struct ZNPerspectiveGrid: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let horizon = rect.height * 0.58
        var offset: CGFloat = 0
        var gap: CGFloat = 6
        while horizon + offset < rect.height {
            path.move(to: CGPoint(x: 0, y: horizon + offset))
            path.addLine(to: CGPoint(x: rect.width, y: horizon + offset))
            offset += gap
            gap *= 1.28
        }
        for index in -8...8 {
            path.move(to: CGPoint(x: rect.midX + CGFloat(index) * 14, y: horizon))
            path.addLine(to: CGPoint(x: rect.midX + CGFloat(index) * rect.width * 0.22, y: rect.height))
        }
        return path
    }
}

private struct ZNPixelChecker: Shape {
    let size: CGFloat
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let columns = Int(rect.width / size) + 1
        let rows = Int(rect.height / size) + 1
        for row in 0..<rows {
            for column in 0..<columns where (row + column) % 2 == 0 {
                path.addRect(CGRect(x: CGFloat(column) * size, y: CGFloat(row) * size, width: size, height: size))
            }
        }
        return path
    }
}

private struct ZNDiagonalLines: Shape {
    let spacing: CGFloat
    func path(in rect: CGRect) -> Path {
        var path = Path()
        var x = -rect.height
        while x < rect.width {
            path.move(to: CGPoint(x: x, y: rect.height))
            path.addLine(to: CGPoint(x: x + rect.height, y: 0))
            x += spacing
        }
        return path
    }
}
