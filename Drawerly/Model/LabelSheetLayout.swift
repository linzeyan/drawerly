import CoreGraphics
import Foundation

struct LabelSheetLayout: Codable, Equatable, Hashable {
    var labelWidth: Double
    var labelHeight: Double
    var columns: Int
    var rows: Int
    var top: Double
    var left: Double
    var horizontalPitch: Double
    var verticalPitch: Double
    var offsetX: Double = 0
    var offsetY: Double = 0

    static let pageWidth = 210.0
    static let pageHeight = 297.0
    static let pointsPerMillimeter = 72.0 / 25.4

    var perPage: Int { columns * rows }

    var fitsOnPage: Bool {
        guard columns > 0, rows > 0, labelWidth > 0, labelHeight > 0 else { return false }
        let right = left + horizontalPitch * Double(columns - 1) + labelWidth
        let bottom = top + verticalPitch * Double(rows - 1) + labelHeight
        let tolerance = 0.01
        return left >= -tolerance && top >= -tolerance
            && right <= Self.pageWidth + tolerance && bottom <= Self.pageHeight + tolerance
            && horizontalPitch + tolerance >= labelWidth && verticalPitch + tolerance >= labelHeight
    }

    func frameInMillimeters(slot: Int) -> CGRect {
        let column = slot % columns
        let row = slot / columns
        return CGRect(
            x: left + offsetX + horizontalPitch * Double(column),
            y: top + offsetY + verticalPitch * Double(row),
            width: labelWidth, height: labelHeight)
    }

    func frameInPoints(slot: Int) -> CGRect {
        let mm = frameInMillimeters(slot: slot)
        let k = Self.pointsPerMillimeter
        return CGRect(x: mm.minX * k, y: mm.minY * k, width: mm.width * k, height: mm.height * k)
    }

    static var pageSizeInPoints: CGSize {
        CGSize(width: pageWidth * pointsPerMillimeter, height: pageHeight * pointsPerMillimeter)
    }

    struct Placement: Equatable {
        let page: Int
        let slot: Int
    }

    func placements(count: Int, skipping skipped: Int) -> [Placement] {
        guard perPage > 0 else { return [] }
        let start = min(max(0, skipped), perPage - 1)
        return (0..<count).map { index in
            let absolute = start + index
            return Placement(page: absolute / perPage, slot: absolute % perPage)
        }
    }
}

struct LabelSheetPreset: Identifiable, Hashable {
    let id: String
    let brand: String
    let model: String
    let layout: LabelSheetLayout

    var title: String { "\(brand) \(model)" }

    static let custom = "custom"

    static let all: [LabelSheetPreset] = [
        LabelSheetPreset(
            id: "herwood-l36102", brand: "鶴屋", model: "L36102",
            layout: LabelSheetLayout(
                labelWidth: 100, labelHeight: 36, columns: 2, rows: 8, top: 4.5, left: 4,
                horizontalPitch: 102, verticalPitch: 36)),
        LabelSheetPreset(
            id: "herwood-l35105", brand: "鶴屋", model: "L35105",
            layout: LabelSheetLayout(
                labelWidth: 105, labelHeight: 35, columns: 2, rows: 8, top: 8.5, left: 0,
                horizontalPitch: 105, verticalPitch: 35)),
        LabelSheetPreset(
            id: "herwood-c2553", brand: "鶴屋", model: "C2553",
            layout: LabelSheetLayout(
                labelWidth: 52.5, labelHeight: 24.75, columns: 4, rows: 12, top: 0, left: 0,
                horizontalPitch: 52.5, verticalPitch: 24.75)),
        LabelSheetPreset(
            id: "longder-ld826", brand: "龍德", model: "LD-826",
            layout: LabelSheetLayout(
                labelWidth: 70, labelHeight: 36, columns: 3, rows: 8, top: 4.5, left: 0,
                horizontalPitch: 70, verticalPitch: 36)),
        LabelSheetPreset(
            id: "avery-l7160", brand: "Avery", model: "L7160",
            layout: LabelSheetLayout(
                labelWidth: 63.5, labelHeight: 38.1, columns: 3, rows: 7, top: 15.15, left: 7.25,
                horizontalPitch: 66.04, verticalPitch: 38.1)),
        LabelSheetPreset(
            id: "avery-l7163", brand: "Avery", model: "L7163",
            layout: LabelSheetLayout(
                labelWidth: 99.1, labelHeight: 38.1, columns: 2, rows: 7, top: 15.15, left: 4.65,
                horizontalPitch: 101.6, verticalPitch: 38.1)),
        LabelSheetPreset(
            id: "avery-l7165", brand: "Avery", model: "L7165",
            layout: LabelSheetLayout(
                labelWidth: 99.1, labelHeight: 67.7, columns: 2, rows: 4, top: 13.1, left: 4.65,
                horizontalPitch: 101.6, verticalPitch: 67.7)),
    ]
}
