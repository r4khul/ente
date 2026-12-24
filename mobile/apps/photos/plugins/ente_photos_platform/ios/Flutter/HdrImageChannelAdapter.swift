@preconcurrency import Flutter
import ImageIO
import Photos
import UIKit

@MainActor
final class HdrImageChannelAdapter: NSObject {
    private let channel: FlutterMethodChannel
    private var images: [String: UIImage] = [:]
    private var loading: Set<String> = []

    init(registrar: FlutterPluginRegistrar) {
        channel = FlutterMethodChannel(name: Self.name, binaryMessenger: registrar.messenger())
        super.init()
        channel.setMethodCallHandler { [weak self] call, result in
            self?.handle(call, result: result)
        }
        registrar.register(HdrImageViewFactory(adapter: self), withId: Self.name)
    }

    func detach() {
        channel.setMethodCallHandler(nil)
        images.removeAll()
        loading.removeAll()
    }

    fileprivate func image(for id: String) -> UIImage? {
        images[id]
    }

    private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch call.method {
        case "prepare":
            prepare(arguments: call.arguments, result: result)
        case "release":
            if let id = call.arguments as? String {
                images[id] = nil
                loading.remove(id)
            }
            result(nil)
        default:
            result(FlutterMethodNotImplemented)
        }
    }

    private func prepare(arguments: Any?, result: @escaping FlutterResult) {
        guard let args = arguments as? [String: Any],
            let id = args["id"] as? String,
            let maxPixelSize = args["maxPixelSize"] as? Int
        else {
            result(FlutterError(code: "INVALID_ARGS", message: nil, details: nil))
            return
        }
        guard #available(iOS 17.0, *), Self.screenShowsHdr() else {
            result(nil)
            return
        }
        let path = args["path"] as? String
        let localId = args["localId"] as? String
        loading.insert(id)
        Task {
            let image = await Self.load(path: path, localId: localId, maxPixelSize: maxPixelSize)
            guard loading.remove(id) != nil, let image, image.isHighDynamicRange else {
                result(nil)
                return
            }
            images[id] = image
            result(["width": image.size.width, "height": image.size.height])
        }
    }

    @available(iOS 17.0, *)
    private static func screenShowsHdr() -> Bool {
        UIApplication.shared.connectedScenes.contains {
            (($0 as? UIWindowScene)?.screen.potentialEDRHeadroom ?? 1) > 1
        }
    }

    @available(iOS 17.0, *)
    private nonisolated static func load(
        path: String?, localId: String?, maxPixelSize: Int
    ) async -> UIImage? {
        var configuration = UIImageReader.Configuration()
        configuration.prefersHighDynamicRange = true
        configuration.preparesImagesForDisplay = true
        configuration.preferredThumbnailSize = CGSize(width: maxPixelSize, height: maxPixelSize)
        let reader = UIImageReader(configuration: configuration)
        if let path {
            let url = URL(fileURLWithPath: path)
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), mayBeHdr(source)
            else { return nil }
            return await reader.image(contentsOf: url)
        }
        guard let localId, let data = await assetData(localId: localId),
            let source = CGImageSourceCreateWithData(data as CFData, nil), mayBeHdr(source)
        else { return nil }
        return await reader.image(data: data)
    }

    private nonisolated static func mayBeHdr(_ source: CGImageSource) -> Bool {
        let primary = CGImageSourceGetPrimaryImageIndex(source)
        let properties = CGImageSourceCopyProperties(source, nil) as? [CFString: Any]
        let contents = properties?[kCGImagePropertyFileContentsDictionary] as? [CFString: Any]
        let images = contents?[kCGImagePropertyImages] as? [[CFString: Any]] ?? []
        let auxiliary =
            primary < images.count
            ? images[primary][kCGImagePropertyAuxiliaryData] as? [[CFString: Any]] ?? [] : []
        var gainMaps = [kCGImageAuxiliaryDataTypeHDRGainMap as String]
        if #available(iOS 18.0, *) {
            gainMaps.append(kCGImageAuxiliaryDataTypeISOGainMap as String)
        }
        let hasGainMap = auxiliary.contains {
            gainMaps.contains($0[kCGImagePropertyAuxiliaryDataType] as? String ?? "")
        }
        if hasGainMap { return true }
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let colorSpace = CGImageSourceCreateImageAtIndex(source, primary, options)?.colorSpace
        else { return false }
        return CGColorSpaceUsesITUR_2100TF(colorSpace)
    }

    private nonisolated static func assetData(localId: String) async -> Data? {
        guard
            let asset = PHAsset.fetchAssets(withLocalIdentifiers: [localId], options: nil)
                .firstObject
        else { return nil }
        let options = PHImageRequestOptions()
        options.version = .current
        options.deliveryMode = .highQualityFormat
        options.isNetworkAccessAllowed = true
        return await withCheckedContinuation { continuation in
            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) {
                data, _, _, _ in
                continuation.resume(returning: data)
            }
        }
    }

    private static let name = "io.ente.photos.platform/hdr_image"
}

@MainActor
private final class HdrImageViewFactory: NSObject, @preconcurrency FlutterPlatformViewFactory {
    private weak var adapter: HdrImageChannelAdapter?

    init(adapter: HdrImageChannelAdapter) {
        self.adapter = adapter
        super.init()
    }

    func create(
        withFrame frame: CGRect,
        viewIdentifier viewId: Int64,
        arguments args: Any?
    ) -> FlutterPlatformView {
        let view = HdrImageView(image: (args as? String).flatMap { adapter?.image(for: $0) })
        if #available(iOS 17.0, *) {
            view.preferredImageDynamicRange = .high
        }
        return view
    }

    func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
        FlutterStandardMessageCodec.sharedInstance()
    }
}

private final class HdrImageView: UIImageView, FlutterPlatformView {
    func view() -> UIView {
        self
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { return }
        letTouchesReachFlutterView()
        alpha = 0
        UIView.animate(withDuration: 0.2) { self.alpha = 1 }
    }

    private func letTouchesReachFlutterView() {
        var wrappers: [UIView] = []
        var ancestor = superview
        while let view = ancestor, !(view.next is FlutterViewController) {
            wrappers.append(view)
            ancestor = view.superview
        }
        guard ancestor != nil else { return }
        for wrapper in wrappers {
            wrapper.isUserInteractionEnabled = false
        }
    }
}
