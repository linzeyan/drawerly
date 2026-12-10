import SwiftUI
import VisionKit

struct ScannerSheet: View {
    let onFound: (UUID) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var notOurLabel = false

    var body: some View {
        NavigationStack {
            Group {
                if DataScannerViewController.isSupported && DataScannerViewController.isAvailable {
                    QRScanner { payload in
                        if let id = DrawerlyLink.locationID(from: payload) {
                            onFound(id)
                        } else {
                            notOurLabel = true
                        }
                    }
                    .ignoresSafeArea()
                    .overlay(alignment: .bottom) {
                        Text(notOurLabel ? "這不是收哪裡的標籤。" : "對準櫃子上的 QR 標籤。")
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(.regularMaterial, in: Capsule())
                            .padding(.bottom, 32)
                    }
                } else {
                    ContentUnavailableView {
                        Label("這台裝置不能在 App 裡掃描", systemImage: "camera")
                    } description: {
                        Text("用 iPhone 內建的相機掃標籤，也會直接打開收哪裡。若曾拒絕相機權限，可以到「設定」重新開啟。")
                    }
                }
            }
            .navigationTitle("掃描標籤")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
    }
}

private struct QRScanner: UIViewControllerRepresentable {
    let onPayload: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.qr])],
            qualityLevel: .balanced,
            isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        try? scanner.startScanning()
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onPayload: onPayload) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onPayload: (String) -> Void

        init(onPayload: @escaping (String) -> Void) {
            self.onPayload = onPayload
        }

        func dataScanner(
            _ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem],
            allItems: [RecognizedItem]
        ) {
            for item in addedItems {
                if case .barcode(let barcode) = item, let payload = barcode.payloadStringValue {
                    onPayload(payload)
                    return
                }
            }
        }
    }
}
