import SwiftUI

extension Color {
    static let tape = Color(light: 0xF2C94C, dark: 0xD8B13E)
    static let tapeInk = Color(red: 0x1F / 255, green: 0x1A / 255, blue: 0x10 / 255)

    init(light: UInt32, dark: UInt32) {
        self.init(
            uiColor: UIColor { traits in
                let hex = traits.userInterfaceStyle == .dark ? dark : light
                return UIColor(
                    red: CGFloat((hex >> 16) & 0xFF) / 255,
                    green: CGFloat((hex >> 8) & 0xFF) / 255,
                    blue: CGFloat(hex & 0xFF) / 255,
                    alpha: 1)
            })
    }
}

struct CodeChip: View {
    enum Size { case row, header, label }

    let code: String
    var size: Size = .row

    var body: some View {
        Text(code.isEmpty ? "—" : code)
            .font(font)
            .monospaced()
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(Color.tapeInk)
            .padding(.horizontal, size == .row ? 6 : 10)
            .padding(.vertical, size == .row ? 2 : 4)
            .background(Color.tape, in: RoundedRectangle(cornerRadius: size == .row ? 3 : 4, style: .continuous))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("編號 \(code)"))
    }

    private var font: Font {
        switch size {
        case .row: .caption.weight(.semibold)
        case .header: .title3.weight(.bold)
        case .label: .title.weight(.bold)
        }
    }
}

extension Location {
    var pathText: String {
        (ancestors + [self]).map(\.name).joined(separator: " › ")
    }
}

extension Item {
    var pathText: String {
        location?.pathText ?? ""
    }
}
