import SwiftUI
import UIKit

enum OnboardingPhoto {
    // 新しいビットマップへ描画してメタデータ（GPSを含む）を引き継がない。
    @MainActor static func jpeg(_ data: Data) throws -> Data {
        guard let source = UIImage(data: data), source.size.width > 0, source.size.height > 0 else { throw APIError("invalid_input") }
        let side = min(source.size.width, source.size.height)
        let output = min(side * source.scale, CGFloat(DeviceRules.imageMaxSide))
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        let result = UIGraphicsImageRenderer(size: CGSize(width: output, height: output), format: format).image { context in
            UIColor.white.setFill(); context.fill(CGRect(x: 0, y: 0, width: output, height: output))
            let scale = output / side
            source.draw(in: CGRect(x: (side-source.size.width)*scale/2, y: (side-source.size.height)*scale/2,
                                  width: source.size.width*scale, height: source.size.height*scale))
        }
        guard let jpeg = result.jpegData(compressionQuality: 1), (1...DeviceRules.imageMaxBytes).contains(jpeg.count) else { throw APIError("invalid_input") }
        return jpeg
    }
}

// iPhone 標準の写真選択と正方形編集。未編集の originalImage は採用しない。
struct SquarePhotoPicker: UIViewControllerRepresentable {
    let completion: (Result<Data, Error>?) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(completion: completion) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .photoLibrary
        picker.mediaTypes = ["public.image"]
        picker.allowsEditing = true
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}
    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let completion: (Result<Data, Error>?) -> Void
        init(completion: @escaping (Result<Data, Error>?) -> Void) { self.completion = completion }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { completion(nil) }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            completion(Result {
                guard let image = info[.editedImage] as? UIImage, let data = image.pngData() else { throw ClientFailure.invalidResponse }
                return try OnboardingPhoto.jpeg(data)
            })
        }
    }
}
