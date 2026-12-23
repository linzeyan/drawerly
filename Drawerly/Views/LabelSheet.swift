import CoreData
import CoreImage.CIFilterBuiltins
import SwiftUI

enum QRCode {
    private static let context = CIContext(options: [.useSoftwareRenderer: true])

    static func modules(for text: String) -> [[Bool]] {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage,
            let cgImage = context.createCGImage(output, from: output.extent)
        else { return [] }
        let width = cgImage.width
        let height = cgImage.height
        var pixels = [UInt8](repeating: 0, count: width * height)
        guard
            let context = CGContext(
                data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
        else { return [] }
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        return (0..<height).map { row in (0..<width).map { column in pixels[row * width + column] < 128 } }
    }
}

struct QRShape: Shape {
    let modules: [[Bool]]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard let count = modules.first?.count, count > 0 else { return path }
        let side = min(rect.width, rect.height) / CGFloat(count)
        for (row, line) in modules.enumerated() {
            for (column, dark) in line.enumerated() where dark {
                path.addRect(
                    CGRect(
                        x: rect.minX + CGFloat(column) * side, y: rect.minY + CGFloat(row) * side, width: side,
                        height: side))
            }
        }
        return path
    }
}

struct QRView: View {
    let text: String

    var body: some View {
        QRShape(modules: QRCode.modules(for: text))
            .fill(Color.black)
            .aspectRatio(1, contentMode: .fit)
            .background(Color.white)
    }
}

struct StickerView: View {
    let location: Location

    var body: some View {
        VStack(spacing: 12) {
            if let uuid = location.uuid {
                QRView(text: DrawerlyLink.url(for: uuid).absoluteString)
                    .frame(width: 200, height: 200)
                    .accessibilityLabel(Text("「\(location.name)」的 QR code"))
            }
            CodeChip(code: location.code, size: .label)
            Text(location.name)
                .font(.headline)
                .foregroundStyle(Color.black)
                .multilineTextAlignment(.center)
                .lineLimit(2)
        }
        .padding(20)
        .frame(width: 260)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .environment(\.colorScheme, .light)
    }
}

struct LabelSheet: View {
    @ObservedObject var location: Location
    @Environment(\.dismiss) private var dismiss
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                StickerView(location: location)
                    .shadow(color: .black.opacity(0.08), radius: 1, y: 1)
                    .shadow(color: .black.opacity(0.08), radius: 12, y: 6)
                Text("貼在櫃子上，用 iPhone 相機掃描就會打開這個位置。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                if let image = renderedImage {
                    ShareLink(
                        item: image,
                        preview: SharePreview(Text(location.name), image: image)
                    ) {
                        Label("分享或列印標籤", systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }
            }
            .padding(24)
            .frame(maxWidth: 420)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(.systemGroupedBackground))
            .navigationTitle("標籤")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private var renderedImage: Image? {
        let renderer = ImageRenderer(content: StickerView(location: location))
        renderer.scale = max(displayScale, 3)
        return renderer.uiImage.map { Image(uiImage: $0) }
    }
}
