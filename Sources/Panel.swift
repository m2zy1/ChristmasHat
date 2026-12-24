import SwiftUI

final class Localizer: ObservableObject {
    @Published var language = Language(rawValue: UserDefaults.standard.string(forKey: "language") ?? "") ?? .zh {
        didSet { UserDefaults.standard.set(language.rawValue, forKey: "language") }
    }
    func callAsFunction(_ key: Msg) -> String { key.text(language) }
    func toggle() { language = language == .zh ? .en : .zh }
}

private let red = Color(red: 0.741, green: 0.188, blue: 0.267)
private let github = URL(string: "https://github.com/m2zy1/ChristmasHat")!
private let original = URL(string: "https://github.com/biexiaozhi/santa-hat-instrumentality-project")!
private let bilibili = URL(string: "https://space.bilibili.com/56322976")!

struct Panel: View {
    @ObservedObject var engine: Engine
    @ObservedObject var t: Localizer
    @State private var showsAbout = false

    var body: some View {
        VStack(spacing: 0) {
            header
            VStack(alignment: .leading, spacing: 14) {
                statusRow
                Divider()
                HStack(alignment: .top, spacing: 28) {
                    column(.areas) {
                        check(.icons, \.desktop)
                        check(.dock, \.dock)
                        check(.menuBar, \.menuBar)
                    }
                    Divider()
                    column(.effects) {
                        check(.santa, \.santa)
                        check(.snow, \.snow)
                        // Snow needs a Dock to lie on, the penguin needs snow.
                        check(.drift, \.drift).disabled(!engine.options.dock)
                        check(.penguin, \.penguin).disabled(!engine.options.dock || !engine.options.drift)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                Divider()
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(t(.background))
                        Text(t(.hint)).font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button { engine.toggle() } label: {
                        Text(t(engine.state == .idle ? .start : .pause))
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 128, height: 40)
                            .background(red, in: RoundedRectangle(cornerRadius: 10))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.defaultAction)
                    .disabled(engine.state == .idle && !engine.options.anyArea)
                    .opacity(engine.state == .idle && !engine.options.anyArea ? 0.45 : 1)
                }
                Divider()
                HStack(spacing: 18) {
                    Text("v\(version)").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Link("GitHub", destination: github)
                    Button(t(.about)) { showsAbout = true }.buttonStyle(.link)
                }
            }
            .padding(EdgeInsets(top: 12, leading: 28, bottom: 14, trailing: 28))
        }
        .frame(width: 448)
        .fixedSize()
        .sheet(isPresented: $showsAbout) { About(t: t) }
    }

    private var header: some View {
        Image(decorative: Art.banner, scale: 3)
            .overlay(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(t(.title)).font(.system(size: 28, weight: .bold)).foregroundStyle(.white)
                    Text(t(.subtitle)).font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color(red: 1, green: 0.89, blue: 0.74))
                }
                .padding(EdgeInsets(top: 24, leading: 28, bottom: 0, trailing: 0))
            }
    }

    private var statusRow: some View {
        HStack {
            Text(status).font(.callout).foregroundStyle(.secondary).lineLimit(2)
            Spacer()
            if engine.state == .needsPermission {
                Button(t(.permissionButton)) {
                    NSWorkspace.shared.open(
                        URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                }
            }
            Button(t(.switchLanguage)) { t.toggle() }
        }
        .frame(minHeight: 28)
    }

    private var status: String {
        switch engine.state {
        case .idle: return t(engine.options.anyArea ? .paused : .choose)
        case .needsPermission: return t(.permission)
        case .searching: return t(.searching)
        case let .running(desktop, dock, menuBar):
            return [(Msg.desktop, desktop), (.dock, dock), (.menuBar, menuBar)]
                .compactMap { key, count in count.map { "\(t(key)) \($0)" } }.joined(separator: " · ")
        }
    }

    private func column(_ title: Msg, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(t(title)).font(.system(size: 15, weight: .bold))
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func check(_ key: Msg, _ path: WritableKeyPath<Options, Bool>) -> some View {
        Toggle(t(key), isOn: $engine.options[dynamicMember: path]).toggleStyle(.checkbox)
    }
}

private let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""

struct About: View {
    @ObservedObject var t: Localizer
    @Environment(\.dismiss) private var dismiss

    private var license: String {
        guard let url = Bundle.main.url(forResource: "LICENSE", withExtension: nil),
            let text = try? String(contentsOf: url, encoding: .utf8)
        else { return "" }
        let parts = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n---\n")
        return (t.language == .zh ? parts.first : parts.last)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 48, height: 48)
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(t(.title)) v\(version)").font(.headline)
                    Text("\(t(.author))  别小枝")
                    Text(t(.port)).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 5) {
                    Link(t(.originalProject), destination: original)
                    Link(t(.bili), destination: bilibili)
                }
            }
            ScrollView { Text(license).font(.callout).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
                .frame(height: 170)
            HStack {
                Spacer()
                Button(t(.close)) { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(width: 420)
    }
}
