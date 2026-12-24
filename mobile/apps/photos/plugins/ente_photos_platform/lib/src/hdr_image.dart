import "package:flutter/services.dart";
import "package:flutter/widgets.dart";

class EnteHdrImage {
  EnteHdrImage._();

  static const _name = "io.ente.photos.platform/hdr_image";
  static const _channel = MethodChannel(_name);

  static Future<Size?> prepare(
    String id, {
    String? path,
    String? localId,
    required int maxPixelSize,
  }) async {
    try {
      final size = await _channel.invokeMapMethod<String, double>("prepare", {
        "id": id,
        "path": ?path,
        "localId": ?localId,
        "maxPixelSize": maxPixelSize,
      });
      return size == null ? null : Size(size["width"]!, size["height"]!);
    } on MissingPluginException {
      return null;
    }
  }

  static Future<void> release(String id) =>
      _channel.invokeMethod<void>("release", id);
}

class EnteHdrImageView extends StatelessWidget {
  final String id;

  const EnteHdrImageView(this.id, {super.key});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: UiKitView(
        viewType: EnteHdrImage._name,
        creationParams: id,
        creationParamsCodec: const StandardMessageCodec(),
      ),
    );
  }
}
