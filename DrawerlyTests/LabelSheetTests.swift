import CoreGraphics
import Foundation
import PDFKit
import Testing

@testable import Drawerly

struct LabelSheetTests {
    @Test(arguments: LabelSheetPreset.all)
    func everyPresetFitsOnA4(_ preset: LabelSheetPreset) {
        #expect(preset.layout.fitsOnPage, "\(preset.title) would print labels off the sheet")
    }

    @Test func herwoodL36102PutsTheSecondColumnAtItsPublishedPitch() {
        let layout = LabelSheetPreset.all.first { $0.id == "herwood-l36102" }!.layout
        let second = layout.frameInMillimeters(slot: 1)
        let third = layout.frameInMillimeters(slot: 2)
        #expect(second.minX == 106)
        #expect(third.minY == 40.5)
    }

    @Test func calibrationOffsetMovesEveryLabel() {
        var layout = LabelSheetPreset.all[0].layout
        layout.offsetX = 1.5
        layout.offsetY = -1
        #expect(layout.frameInMillimeters(slot: 0).origin == CGPoint(x: 5.5, y: 3.5))
    }

    @Test func skippingStartsMidSheetAndSpillsOntoTheNextPage() {
        let layout = LabelSheetLayout(
            labelWidth: 70, labelHeight: 36, columns: 3, rows: 8, top: 4.5, left: 0, horizontalPitch: 70,
            verticalPitch: 36)
        let placements = layout.placements(count: 3, skipping: 22)
        #expect(placements.map(\.page) == [0, 0, 1])
        #expect(placements.map(\.slot) == [22, 23, 0])
    }

    @Test func aLayoutThatOverflowsThePageIsRejected() {
        var layout = LabelSheetPreset.all[0].layout
        layout.rows = 9
        #expect(!layout.fitsOnPage)
    }

    @MainActor
    @Test func renderedPDFHasOnePageAtA4PerSheet() async throws {
        let entries = (1...20).map {
            LabelPDF.Entry(
                name: "抽屜 \($0)", code: String(format: "A-%02d", $0), path: "主臥 › 衣櫃",
                url: DrawerlyLink.url(for: UUID()))
        }
        let layout = LabelSheetPreset.all.first { $0.id == "herwood-l36102" }!.layout
        let data = try await LabelPDF.render(entries, layout: layout, skipping: 0)
        let document = try #require(PDFDocument(data: data))
        #expect(document.pageCount == 2)
        let bounds = try #require(document.page(at: 0)).bounds(for: .mediaBox)
        #expect(abs(bounds.width - 595.28) < 0.1 && abs(bounds.height - 841.89) < 0.1)
        try? data.write(to: URL(fileURLWithPath: "/tmp/drawerly-labels-test.pdf"))
    }
}
