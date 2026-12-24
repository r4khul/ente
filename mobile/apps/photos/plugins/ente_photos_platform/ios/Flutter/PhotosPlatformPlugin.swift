@preconcurrency import Flutter
import Foundation

@MainActor
public final class PhotosPlatformPlugin: NSObject, @preconcurrency FlutterPlugin {
    private let countryNamesAdapter: CountryNamesChannelAdapter
    private let deviceHealthAdapter: DeviceHealthChannelAdapter
    private let hdrImageAdapter: HdrImageChannelAdapter
    private let pipAdapter: PipChannelAdapter
    private let processLockAdapter: ProcessLockChannelAdapter

    private init(registrar: FlutterPluginRegistrar) {
        countryNamesAdapter = CountryNamesChannelAdapter(registrar: registrar)
        deviceHealthAdapter = DeviceHealthChannelAdapter(registrar: registrar)
        hdrImageAdapter = HdrImageChannelAdapter(registrar: registrar)
        pipAdapter = PipChannelAdapter(registrar: registrar)
        processLockAdapter = ProcessLockChannelAdapter(registrar: registrar)
        super.init()
    }

    public static func register(with registrar: FlutterPluginRegistrar) {
        registrar.publish(PhotosPlatformPlugin(registrar: registrar))
    }

    public func detachFromEngine(for registrar: FlutterPluginRegistrar) {
        countryNamesAdapter.detach()
        deviceHealthAdapter.detach()
        hdrImageAdapter.detach()
        pipAdapter.detach()
        processLockAdapter.detach()
    }
}
