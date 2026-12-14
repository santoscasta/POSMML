import AVFoundation
import UIKit
import VisionKit

@MainActor
final class BarcodeScanner: NSObject, DataScannerViewControllerDelegate {
    private var completion: ((Result<String?, Error>) -> Void)?
    private var scanner: DataScannerViewController?

    func scan(from presenter: UIViewController, completion: @escaping (Result<String?, Error>) -> Void) {
        guard self.completion == nil, scanner == nil else {
            completion(.failure(ScannerError.alreadyScanning))
            return
        }
        guard DataScannerViewController.isSupported else {
            completion(.failure(ScannerError.unsupported))
            return
        }
        self.completion = completion

        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            presentScanner(from: presenter)
        case .notDetermined:
            Task { [weak self, weak presenter] in
                guard await AVCaptureDevice.requestAccess(for: .video) else {
                    self?.finish(.failure(ScannerError.permissionDenied))
                    return
                }
                guard let presenter else {
                    self?.finish(.failure(ScannerError.unavailable))
                    return
                }
                self?.presentScanner(from: presenter)
            }
        case .denied:
            finish(.failure(ScannerError.permissionDenied))
        case .restricted:
            finish(.failure(ScannerError.permissionRestricted))
        @unknown default:
            finish(.failure(ScannerError.unavailable))
        }
    }

    private func presentScanner(from presenter: UIViewController) {
        guard DataScannerViewController.isAvailable,
              presenter.viewIfLoaded?.window != nil,
              presenter.presentedViewController == nil else {
            finish(.failure(ScannerError.unavailable))
            return
        }

        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode()],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isGuidanceEnabled: true,
            isHighlightingEnabled: true
        )
        scanner.delegate = self
        scanner.title = "Escanear código"
        scanner.navigationItem.leftBarButtonItem = UIBarButtonItem(
            title: "Cancelar", style: .plain, target: self, action: #selector(cancel)
        )
        self.scanner = scanner

        let navigation = UINavigationController(rootViewController: scanner)
        navigation.modalPresentationStyle = .fullScreen
        presenter.present(navigation, animated: true) { [weak self] in
            guard let self, self.scanner === scanner, self.completion != nil else { return }
            do {
                try scanner.startScanning()
            } catch {
                self.finish(.failure(ScannerError.unavailable))
            }
        }
    }

    func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
        guard scanner === dataScanner else { return }
        for item in addedItems {
            if case let .barcode(barcode) = item,
               let value = barcode.payloadStringValue, !value.isEmpty {
                finish(.success(value))
                return
            }
        }
    }

    func dataScanner(_ dataScanner: DataScannerViewController, becameUnavailableWithError error: DataScannerViewController.ScanningUnavailable) {
        guard scanner === dataScanner else { return }
        let reason: ScannerError = AVCaptureDevice.authorizationStatus(for: .video) == .denied ? .permissionDenied : .unavailable
        finish(.failure(reason))
    }

    @objc private func cancel() {
        finish(.success(nil))
    }

    private func finish(_ result: Result<String?, Error>) {
        guard let completion else { return }
        self.completion = nil
        guard let scanner else {
            completion(result)
            return
        }
        scanner.stopScanning()
        guard let navigation = scanner.navigationController else {
            self.scanner = nil
            completion(result)
            return
        }
        navigation.dismiss(animated: true) { [weak self] in
            self?.scanner = nil
            completion(result)
        }
    }

    private enum ScannerError: LocalizedError {
        case alreadyScanning
        case unsupported
        case permissionDenied
        case permissionRestricted
        case unavailable

        var errorDescription: String? {
            switch self {
            case .alreadyScanning: return "Ya hay un escaneo en curso."
            case .unsupported: return "Este iPhone no es compatible con el escáner de cámara."
            case .permissionDenied: return "Permite el acceso a la cámara en Ajustes para escanear códigos."
            case .permissionRestricted: return "El acceso a la cámara está restringido en este iPhone."
            case .unavailable: return "La cámara no está disponible en este momento."
            }
        }
    }
}
