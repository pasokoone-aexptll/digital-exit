import SwiftUI
import AVFoundation

struct InviteCamera: UIViewControllerRepresentable {
    let scanned: (String) -> Void
    let denied: () -> Void
    func makeUIViewController(context: Context) -> Scanner {
        Scanner(scanned: scanned, denied: denied)
    }
    func updateUIViewController(_ controller: Scanner, context: Context) {}
    static func dismantleUIViewController(_ controller: Scanner, coordinator: ()) { controller.stop() }
    final class Scanner: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
        private let capture = CameraSession()
        private var preview: AVCaptureVideoPreviewLayer?
        private var permission: Task<Void, Never>?
        let scanned: (String) -> Void
        let denied: () -> Void
        init(scanned: @escaping (String) -> Void, denied: @escaping () -> Void) {
            self.scanned = scanned; self.denied = denied
            super.init(nibName: nil, bundle: nil)
        }
        required init?(coder: NSCoder) { fatalError() }
        override func viewDidLoad() {
            super.viewDidLoad()
            permission = Task { [weak self] in
                let allowed = await AVCaptureDevice.requestAccess(for: .video)
                guard let self, !Task.isCancelled else { return }
                guard allowed else { denied(); return }
                guard let layer = capture.configure(delegate: self) else { denied(); return }
                preview = layer; view.layer.addSublayer(layer); layer.frame = view.bounds
                capture.start()
            }
        }
        override func viewDidLayoutSubviews() { super.viewDidLayoutSubviews(); preview?.frame = view.bounds }
        func stop() { permission?.cancel(); capture.stop() }
        nonisolated func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject], from connection: AVCaptureConnection) {
            if let value = (objects.first as? AVMetadataMachineReadableCodeObject)?.stringValue { Task { @MainActor [weak self] in self?.scanned(value) } }
        }
    }
}
// AVCaptureSession の開始と終了は専用の直列キューで行う。
private final class CameraSession: @unchecked Sendable {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "InviteCamera")
    @MainActor func configure(delegate: any AVCaptureMetadataOutputObjectsDelegate) -> AVCaptureVideoPreviewLayer? {
        guard let device = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else { return nil }
        session.addInput(input)
        let output = AVCaptureMetadataOutput()
        guard session.canAddOutput(output) else { return nil }
        session.addOutput(output); output.setMetadataObjectsDelegate(delegate, queue: .main)
        output.metadataObjectTypes = [.qr]
        let layer = AVCaptureVideoPreviewLayer(session: session); layer.videoGravity = .resizeAspectFill
        return layer
    }
    func start() { queue.async { self.session.startRunning() } }
    func stop() { queue.async { self.session.stopRunning() } }
}
