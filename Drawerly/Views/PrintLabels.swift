import CoreData
import SwiftUI
import UIKit

struct PrintedLabel: View {
    let name: String
    let code: String
    let path: String
    let url: URL
    let size: CGSize

    var body: some View {
        let padding = min(size.width, size.height) * 0.08
        let qrSide = min(size.height - padding * 2, size.width * 0.5)
        let horizontal = size.width >= size.height * 1.4
        Group {
            if horizontal {
                HStack(spacing: padding) {
                    qr(side: qrSide)
                    VStack(alignment: .leading, spacing: qrSide * 0.06) {
                        codeChip(height: qrSide * 0.3)
                        Text(name)
                            .font(.system(size: qrSide * 0.17, weight: .semibold))
                            .lineLimit(2)
                            .minimumScaleFactor(0.6)
                        if !path.isEmpty, size.height > 70 {
                            Text(path)
                                .font(.system(size: qrSide * 0.11))
                                .lineLimit(2)
                                .minimumScaleFactor(0.6)
                                .foregroundStyle(Color(white: 0.35))
                        }
                    }
                    Spacer(minLength: 0)
                }
            } else {
                VStack(spacing: padding * 0.5) {
                    qr(side: min(qrSide, size.height * 0.62))
                    codeChip(height: size.height * 0.16)
                }
            }
        }
        .padding(padding)
        .frame(width: size.width, height: size.height, alignment: .leading)
        .foregroundStyle(Color.black)
        .environment(\.colorScheme, .light)
    }

    private func qr(side: CGFloat) -> some View {
        QRView(text: url.absoluteString)
            .frame(width: side, height: side)
    }

    private func codeChip(height: CGFloat) -> some View {
        Text(code)
            .font(.system(size: height * 0.62, weight: .bold, design: .monospaced))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, height * 0.3)
            .frame(height: height)
            .background(Color.tape, in: RoundedRectangle(cornerRadius: height * 0.12))
            .environment(\.colorScheme, .light)
            .foregroundStyle(Color.tapeInk)
    }
}

@MainActor
enum LabelPDF {
    struct Entry {
        let name: String
        let code: String
        let path: String
        let url: URL
    }

    static func entries(_ locations: [Location]) -> [Entry] {
        locations.compactMap { location in
            guard let id = location.uuid else { return nil }
            return Entry(
                name: location.name, code: location.code,
                path: location.ancestors.map(\.name).joined(separator: " › "), url: DrawerlyLink.url(for: id))
        }
    }

    static func render(_ entries: [Entry], layout: LabelSheetLayout, skipping: Int) async throws -> Data {
        let data = NSMutableData()
        var bounds = CGRect(origin: .zero, size: LabelSheetLayout.pageSizeInPoints)
        guard let consumer = CGDataConsumer(data: data),
            let pdf = CGContext(consumer: consumer, mediaBox: &bounds, nil)
        else { return Data() }
        var page = 0
        pdf.beginPDFPage(nil)
        for (entry, placement) in zip(entries, layout.placements(count: entries.count, skipping: skipping)) {
            if placement.page != page {
                pdf.endPDFPage()
                pdf.beginPDFPage(nil)
                page = placement.page
            }
            let frame = layout.frameInPoints(slot: placement.slot)
            let label = PrintedLabel(
                name: entry.name, code: entry.code, path: entry.path, url: entry.url, size: frame.size)
            ImageRenderer(content: label).render { _, draw in
                pdf.saveGState()
                pdf.translateBy(x: frame.minX, y: bounds.height - frame.maxY)
                draw(pdf)
                pdf.restoreGState()
            }
            await Task.yield()
            try Task.checkCancellation()
        }
        pdf.endPDFPage()
        pdf.closePDF()
        return data as Data
    }
}

struct PrintLabelsView: View {
    @Environment(\.dismiss) private var dismiss
    @FetchRequest(
        sortDescriptors: [
            NSSortDescriptor(key: "code", ascending: true, selector: #selector(NSString.localizedStandardCompare(_:)))
        ]
    ) private var locations: FetchedResults<Location>

    @AppStorage("labelPreset") private var presetID = LabelSheetPreset.all[0].id
    @AppStorage("labelCustomLayout") private var customLayoutJSON = ""
    @State private var selected: Set<NSManagedObjectID> = []
    @State private var skipping = 0
    @State private var pdf: URL?

    private var layout: LabelSheetLayout {
        if presetID == LabelSheetPreset.custom { return customLayout }
        return LabelSheetPreset.all.first { $0.id == presetID }?.layout ?? LabelSheetPreset.all[0].layout
    }

    private var customLayout: LabelSheetLayout {
        (try? JSONDecoder().decode(LabelSheetLayout.self, from: Data(customLayoutJSON.utf8)))
            ?? LabelSheetPreset.all[0].layout
    }

    private var customBinding: Binding<LabelSheetLayout> {
        Binding(
            get: { customLayout },
            set: { customLayoutJSON = String(decoding: (try? JSONEncoder().encode($0)) ?? Data(), as: UTF8.self) })
    }

    private var chosen: [Location] {
        locations.filter { selected.contains($0.objectID) }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("貼紙規格", selection: $presetID) {
                        ForEach(LabelSheetPreset.all) { preset in
                            Text(
                                "\(preset.title)（\(preset.layout.perPage) 格，\(formatted(preset.layout.labelWidth))×\(formatted(preset.layout.labelHeight)) mm）"
                            )
                            .tag(preset.id)
                        }
                        Text("自訂").tag(LabelSheetPreset.custom)
                    }
                    .pickerStyle(.navigationLink)
                    Stepper(value: $skipping, in: 0...max(0, layout.perPage - 1)) {
                        LabeledContent("從第幾格開始") {
                            Text("\(skipping + 1)").monospacedDigit()
                        }
                    }
                } footer: {
                    Text("用過一部分的貼紙，可以從還沒用的那一格開始印。列印時請選「實際大小」，不要縮放。")
                }
                if presetID == LabelSheetPreset.custom {
                    CustomLayoutSection(layout: customBinding)
                }
                Section {
                    SheetPreview(layout: layout, filled: chosen.count, skipping: skipping)
                        .frame(maxWidth: 260)
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                }
                Section {
                    ForEach(locations) { location in
                        Button {
                            if selected.contains(location.objectID) {
                                selected.remove(location.objectID)
                            } else {
                                selected.insert(location.objectID)
                            }
                        } label: {
                            HStack(spacing: 10) {
                                Image(
                                    systemName: selected.contains(location.objectID)
                                        ? "checkmark.circle.fill" : "circle"
                                )
                                .foregroundStyle(
                                    selected.contains(location.objectID) ? Color.accentColor : Color.secondary
                                )
                                .font(.title3)
                                CodeChip(code: location.code)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(location.name)
                                    if !location.ancestors.isEmpty {
                                        Text(location.ancestors.map(\.name).joined(separator: " › "))
                                            .font(.footnote)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                        .tint(.primary)
                        .accessibilityAddTraits(selected.contains(location.objectID) ? .isSelected : [])
                    }
                } header: {
                    HStack {
                        Text("要印的位置（\(chosen.count)）")
                        Spacer()
                        Button(selected.count == locations.count ? "全部取消" : "全選") {
                            selected = selected.count == locations.count ? [] : Set(locations.map(\.objectID))
                        }
                        .font(.footnote)
                        .textCase(nil)
                    }
                }
            }
            .navigationTitle("列印標籤")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItemGroup(placement: .bottomBar) {
                    if canPrint {
                        ShareLink(item: pdf ?? Self.pdfURL) {
                            Label("輸出 PDF", systemImage: "square.and.arrow.up")
                        }
                        .disabled(pdf == nil)
                    }
                    Spacer()
                    Button("列印", systemImage: "printer") { Task { await print() } }
                        .buttonStyle(.borderedProminent)
                        .disabled(!canPrint)
                }
            }
            .onAppear {
                if selected.isEmpty { selected = Set(locations.map(\.objectID)) }
                skipping = min(skipping, max(0, layout.perPage - 1))
            }
            .task(id: renderKey) {
                pdf = nil
                let url = await writePDF()
                if !Task.isCancelled { pdf = url }
            }
        }
    }

    private var renderKey: String {
        "\(presetID)|\(customLayoutJSON)|\(skipping)|\(chosen.map { $0.objectID.uriRepresentation().absoluteString })"
    }

    private static var pdfURL: URL {
        FileManager.default.temporaryDirectory.appending(path: String(localized: "收哪裡標籤.pdf"))
    }

    private var canPrint: Bool { !chosen.isEmpty && layout.fitsOnPage }

    private func writePDF() async -> URL? {
        guard canPrint,
            let data = try? await LabelPDF.render(LabelPDF.entries(chosen), layout: layout, skipping: skipping)
        else { return nil }
        try? data.write(to: Self.pdfURL)
        return Self.pdfURL
    }

    private func print() async {
        var url = pdf
        if url == nil { url = await writePDF() }
        guard let url else { return }
        let controller = UIPrintInteractionController.shared
        let info = UIPrintInfo.printInfo()
        info.outputType = .general
        info.jobName = String(localized: "收哪裡標籤")
        controller.printInfo = info
        controller.printingItem = url
        controller.present(animated: true)
    }

    private func formatted(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)))
    }
}

private struct CustomLayoutSection: View {
    @Binding var layout: LabelSheetLayout

    var body: some View {
        Section {
            field("標籤寬", \.labelWidth)
            field("標籤高", \.labelHeight)
            Stepper("每列 \(layout.columns) 格", value: $layout.columns, in: 1...10)
            Stepper("共 \(layout.rows) 列", value: $layout.rows, in: 1...30)
            field("上邊界", \.top)
            field("左邊界", \.left)
            field("左右間距（含標籤）", \.horizontalPitch)
            field("上下間距（含標籤）", \.verticalPitch)
            field("整體右移", \.offsetX)
            field("整體下移", \.offsetY)
        } header: {
            Text("自訂規格（mm）")
        } footer: {
            if layout.fitsOnPage {
                Text("印出來有偏移時，用「整體右移／下移」微調，可以填負數。")
            } else {
                Label("這組數字排不進一張 A4，請檢查邊界與間距。", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
            }
        }
    }

    private func field(_ title: LocalizedStringKey, _ keyPath: WritableKeyPath<LabelSheetLayout, Double>) -> some View {
        LabeledContent(title) {
            TextField(title, value: $layout[dynamicMember: keyPath], format: .number.precision(.fractionLength(0...2)))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(maxWidth: 100)
        }
    }
}

private struct SheetPreview: View {
    let layout: LabelSheetLayout
    let filled: Int
    let skipping: Int

    var body: some View {
        let used = Set(layout.placements(count: filled, skipping: skipping).filter { $0.page == 0 }.map(\.slot))
        Canvas { context, size in
            let k = size.width / LabelSheetLayout.pageWidth
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.white))
            for slot in 0..<layout.perPage {
                let mm = layout.frameInMillimeters(slot: slot)
                let rect = CGRect(x: mm.minX * k, y: mm.minY * k, width: mm.width * k, height: mm.height * k)
                let shape = Path(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), cornerRadius: 1.5)
                if used.contains(slot) {
                    context.fill(shape, with: .color(Color(red: 0.95, green: 0.79, blue: 0.30)))
                } else {
                    context.stroke(shape, with: .color(.black.opacity(slot < skipping ? 0.12 : 0.3)), lineWidth: 0.5)
                }
            }
        }
        .aspectRatio(LabelSheetLayout.pageWidth / LabelSheetLayout.pageHeight, contentMode: .fit)
        .overlay(Rectangle().strokeBorder(Color.photoOutline, lineWidth: 1))
        .shadow(color: .black.opacity(0.08), radius: 8, y: 4)
        .accessibilityLabel(Text("第一頁預覽：用 \(used.count) 格，共 \(layout.perPage) 格"))
    }
}
