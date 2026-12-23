import "dart:async";
import "dart:math" as math;
import "dart:typed_data";
import "dart:ui" as ui;

import "package:flutter/scheduler.dart";
import "package:logging/logging.dart";
import "package:material_ui/material_ui.dart";

typedef _Vector = (double, double, double);

enum _Scene {
  mist(0.32),
  sea(0.12),
  city(0.17),
  night(0.7),
  summit(0.35),
  lake(1),
  desert(0.3);

  const _Scene(this.cost);

  final double cost;

  bool get isSideLit => index > night.index;
}

class _Light {
  const _Light({
    required this.sun,
    required this.side,
    required this.sunlight,
    required this.overhead,
    required this.skyline,
  });

  static const golden = _Light(
    sun: (-0.45, 0.13, 1),
    side: (-0.86, 0.34, -0.16),
    sunlight: (2.6, 1.61, 0.83),
    overhead: (0.17, 0.27, 0.46),
    skyline: (0.84, 0.62, 0.45),
  );
  static const sunset = _Light(
    sun: (0.1, 0.055, 1),
    side: (-0.86, 0.24, -0.16),
    sunlight: (2.2, 0.92, 0.37),
    overhead: (0.085, 0.135, 0.27),
    skyline: (0.74, 0.42, 0.29),
  );
  static const noon = _Light(
    sun: (-0.75, 0.62, 0.35),
    side: (-0.75, 0.62, 0.35),
    sunlight: (2.7, 2.51, 2.21),
    overhead: (0.075, 0.2, 0.47),
    skyline: (0.46, 0.6, 0.74),
  );
  static const dusk = _Light(
    sun: (0.5, 0.05, 0.9),
    side: (0.8, 0.3, -0.2),
    sunlight: (0.65, 0.47, 0.5),
    overhead: (0.055, 0.09, 0.19),
    skyline: (0.4, 0.37, 0.46),
  );
  static const moon = _Light(
    sun: (-0.72, 0.4, -0.3),
    side: (-0.72, 0.4, -0.3),
    sunlight: (0.16, 0.19, 0.24),
    overhead: (0.01, 0.016, 0.034),
    skyline: (0.05, 0.058, 0.072),
  );

  final _Vector sun;
  final _Vector side;
  final _Vector sunlight;
  final _Vector overhead;
  final _Vector skyline;
}

enum ChangeLogPhoto {
  milkyWay._(
    _Scene.night,
    5.75,
    _Light.moon,
    isLarge: true,
    tint: [Color(0xFF313346), Color(0xFF0F1219)],
  ),
  alpineLake._(
    _Scene.lake,
    6.67,
    _Light.noon,
    isLarge: true,
    tint: [Color(0xFF9FBAD2), Color(0xFF58758C)],
  ),
  duneSunset._(
    _Scene.desert,
    22.08,
    _Light.sunset,
    isLarge: true,
    tint: [Color(0xFFC5A8A3), Color(0xFFD7975E)],
  ),
  lakeSunset._(
    _Scene.lake,
    7.82,
    _Light.sunset,
    isLarge: true,
    tint: [Color(0xFFB8A2AA), Color(0xFF6C5C5E)],
  ),
  openSea._(
    _Scene.sea,
    1.15,
    _Light.noon,
    tint: [Color(0xFFBACDDD), Color(0xFF86A3BC)],
  ),
  seaSunset._(
    _Scene.sea,
    2.3,
    _Light.sunset,
    tint: [Color(0xFFE5CCBC), Color(0xFFA99A96)],
  ),
  blueRidges._(
    _Scene.mist,
    17.02,
    _Light.noon,
    tint: [Color(0xFFADC3D6), Color(0xFF697D82)],
  ),
  warmRidges._(
    _Scene.mist,
    18.17,
    _Light.sunset,
    tint: [Color(0xFFD6B9B1), Color(0xFF8A6E59)],
  ),
  cityLights._(
    _Scene.city,
    14.26,
    _Light.golden,
    tint: [Color(0xFF322325), Color(0xFF4A3226)],
  ),
  snowPeaks._(
    _Scene.summit,
    22.54,
    _Light.noon,
    tint: [Color(0xFFBACCDE), Color(0xFF687C92)],
  ),
  peaksSunset._(
    _Scene.summit,
    4.37,
    _Light.sunset,
    tint: [Color(0xFFCCB1AC), Color(0xFF755E5C)],
  ),
  paleDunes._(
    _Scene.desert,
    20.93,
    _Light.noon,
    tint: [Color(0xFFC0CDD9), Color(0xFFE9DCC9)],
  ),
  greenLake._(
    _Scene.lake,
    11.04,
    _Light.golden,
    tint: [Color(0xFFCFC8C7), Color(0xFF8C8580)],
  ),
  amberLake._(
    _Scene.lake,
    11.5,
    _Light.sunset,
    tint: [Color(0xFFBDA4A7), Color(0xFF83655F)],
  ),
  peaksDusk._(
    _Scene.summit,
    14.03,
    _Light.dusk,
    tint: [Color(0xFF858BAD), Color(0xFF404256)],
  );

  const ChangeLogPhoto._(
    this._scene,
    this._seed,
    this._light, {
    required this.tint,
    this.isLarge = false,
  });

  final _Scene _scene;
  final double _seed;
  final _Light _light;
  final bool isLarge;
  final List<Color> tint;

  Size get _size => isLarge ? const Size(720, 1080) : const Size.square(360);
}

@visibleForTesting
class ChangeLogPacer {
  static const slowestPace = 2048.0;
  static const startPace = 4096.0;
  static const untimedPace = 8192.0;
  static const fullPace = 131072.0;
  static const budgetMicros = 4000.0;
  static const steadiestBaselineMicros = 8000.0;
  static const patience = Duration(seconds: 1);
  static const _baselineSamples = 3;
  static const _missesAllowed = 3;
  static const _longestRest = 64;

  final _baselines = <double>[];
  double pace = startPace;
  bool canTune = false;
  bool isTiming = false;
  bool isStalled = false;
  double _limit = fullPace;
  int _misses = 0;
  int _rest = 0;
  int _restStrips = 4;
  bool _hasTrials = false;
  Duration? _waitingSince;

  bool get wantsTrial => canTune && _rest <= 0;

  bool get hasBaseline => _baselines.length >= _baselineSamples;

  bool holdsFrame(Duration now) {
    if (!isTiming) {
      _waitingSince = null;
      return false;
    }
    if (now - (_waitingSince ??= now) > patience) isStalled = true;
    return true;
  }

  void rest() => _rest--;

  void addBaseline(double micros) {
    _baselines
      ..add(micros)
      ..sort();
    if (hasBaseline && _baselines[1] > steadiestBaselineMicros) stopTuning();
  }

  void stopTuning() {
    canTune = false;
    if (!_hasTrials) pace = untimedPace;
  }

  void addTrial(double micros) {
    _hasTrials = true;
    if (micros - _baselines[1] <= budgetMicros) {
      _misses = 0;
      if (pace < _limit) {
        pace *= 2;
      } else {
        _settle();
      }
    } else if (++_misses >= _missesAllowed) {
      _misses = 0;
      if (pace <= slowestPace) {
        _settle();
      } else {
        pace /= 2;
        _limit = pace;
      }
    }
  }

  void _settle() {
    _rest = _restStrips;
    _restStrips = math.min(_restStrips * 2, _longestRest);
    _limit = math.min(pace * 2, fullPace);
    _baselines.clear();
  }
}

class ChangeLogArt extends ChangeNotifier {
  static final _logger = Logger("ChangeLogArt");
  static const _probeScene = 7.0;
  static const _probeSeed = 327.0;
  static const _probeColor = [39, 223, 214];
  static const _probeTolerance = 3;
  static final _pacer = ChangeLogPacer();
  static ui.FragmentProgram? _program;
  static Future<void>? _ready;
  static bool _isVerified = true;
  static bool _isVerifying = false;
  static double _detail = 1;

  @visibleForTesting
  static double debugScale = 1;

  final _images = <ChangeLogPhoto, ui.Image>{};
  final _requested = <ChangeLogPhoto>[];
  final _upcoming = <ChangeLogPhoto>[];
  final _strips = <ui.Image>[];
  late final AppLifecycleListener _lifecycle;
  ChangeLogPhoto? _current;
  int _rows = 0;
  bool _isScheduled = false;
  bool _isDisposed = false;

  ChangeLogArt() {
    _lifecycle = AppLifecycleListener(onResume: _schedule);
  }

  static Future<void> loadProgram() async {
    _program ??= await ui.FragmentProgram.fromAsset(
      "lib/ui/notification/update/kit/change_log_art.frag",
    );
  }

  static Future<void> warmUp() async {
    try {
      await (_ready ??= _verify()).timeout(const Duration(seconds: 3));
    } on TimeoutException {
      _logger.info("The changelog art is still warming up");
    }
  }

  static Future<void> _verify() async {
    _isVerifying = true;
    try {
      await loadProgram();
      final picture = _draw(
        _program!,
        size: const Size.square(1),
        scene: _probeScene,
        seed: _probeSeed,
        light: _Light.noon,
      );
      final ui.Image image;
      try {
        image = await picture.toImage(1, 1);
      } finally {
        picture.dispose();
      }
      final ByteData? pixels;
      try {
        pixels = await image.toByteData();
      } finally {
        image.dispose();
      }
      _isVerified = pixels != null && _matchesProbe(pixels);
      if (!_isVerified) {
        _logger.warning("The changelog art failed its self-check");
        _ready = null;
        return;
      }
      final view = ui.PlatformDispatcher.instance.views.firstOrNull;
      _detail = ((view?.devicePixelRatio ?? 3) / 3).clamp(0.5, 1.0);
      _pacer.canTune = true;
    } catch (e, s) {
      _logger.warning("Failed to warm up the changelog art", e, s);
      _isVerified = false;
      _ready = null;
    } finally {
      _isVerifying = false;
    }
  }

  static bool _matchesProbe(ByteData pixels) {
    for (var channel = 0; channel < _probeColor.length; channel++) {
      final off = pixels.getUint8(channel) - _probeColor[channel];
      if (off.abs() > _probeTolerance) return false;
    }
    return true;
  }

  Future<void> load() async {
    try {
      await (_ready ?? loadProgram());
      if (!_isDisposed) _schedule();
    } catch (e, s) {
      _logger.warning("Failed to load the changelog art", e, s);
    }
  }

  ui.Image? image(ChangeLogPhoto photo) {
    final image = _images[photo];
    if (image == null && photo != _current && !_requested.contains(photo)) {
      _upcoming.remove(photo);
      _requested.add(photo);
      _schedule();
    }
    return image;
  }

  void prepare(Iterable<ChangeLogPhoto> photos) {
    for (final photo in photos) {
      if (_images.containsKey(photo) ||
          photo == _current ||
          _requested.contains(photo) ||
          _upcoming.contains(photo)) {
        continue;
      }
      _upcoming.add(photo);
    }
    _schedule();
  }

  bool get _isVisible {
    final state = SchedulerBinding.instance.lifecycleState;
    return state == null || state == AppLifecycleState.resumed;
  }

  void _schedule() {
    final isIdle = _current == null && _requested.isEmpty && _upcoming.isEmpty;
    final canDraw =
        _program != null && _isVerified && !_isVerifying && !_pacer.isStalled;
    if (_isScheduled || _isDisposed || !canDraw || !_isVisible || isIdle) {
      return;
    }
    _isScheduled = true;
    SchedulerBinding.instance
      ..addPostFrameCallback((timeStamp) {
        _isScheduled = false;
        if (_isDisposed) return;
        if (_isVisible && !_pacer.holdsFrame(timeStamp)) {
          _paintNextStrip(_program!);
        }
        _schedule();
      })
      ..scheduleFrame();
  }

  void _paintNextStrip(ui.FragmentProgram program) {
    final photo = _current ??= (_requested.isEmpty ? _upcoming : _requested)
        .removeAt(0);
    final size = _sizeOf(photo);
    final rows = math.max(1, _pacer.pace / photo._scene.cost ~/ size.width);
    final area = Rect.fromLTRB(
      0,
      _rows.toDouble(),
      size.width,
      math.min(size.height, _rows.toDouble() + rows),
    );
    final isTrial = _pacer.wantsTrial && area.height == rows;
    if (isTrial && !_pacer.hasBaseline) {
      unawaited(_time(null, _pacer.addBaseline));
      return;
    }
    final strip = _rasterize(
      _drawPhoto(program, photo, size, area: area),
      area.size,
    );
    if (isTrial) {
      unawaited(_time(strip, _pacer.addTrial));
    } else {
      _pacer.rest();
    }
    _strips.add(strip);
    _rows = area.bottom.round();
    if (_rows < size.height) return;
    if (_strips.length == 1) {
      _images[photo] = _strips.removeLast();
    } else {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      var top = 0.0;
      for (final strip in _strips) {
        canvas.drawImage(strip, Offset(0, top), Paint());
        top += strip.height;
      }
      _images[photo] = _rasterize(recorder.endRecording(), size);
      _clearStrips();
    }
    _current = null;
    _rows = 0;
    notifyListeners();
  }

  static Future<void> _time(
    ui.Image? strip,
    void Function(double micros) onDone,
  ) async {
    _pacer.isTiming = true;
    final watch = Stopwatch()..start();
    try {
      const pixel = Rect.fromLTWH(0, 0, 1, 1);
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      if (strip != null) canvas.drawImageRect(strip, pixel, pixel, Paint());
      final picture = recorder.endRecording();
      final image = await picture.toImage(1, 1);
      picture.dispose();
      try {
        await image.toByteData();
      } finally {
        image.dispose();
      }
      onDone(watch.elapsedMicroseconds.toDouble());
    } catch (e, s) {
      _logger.warning("Failed to time the changelog art", e, s);
      _pacer.stopTuning();
    } finally {
      _pacer.isTiming = false;
    }
  }

  void _clearStrips() {
    for (final strip in _strips) {
      strip.dispose();
    }
    _strips.clear();
  }

  static Size _sizeOf(ChangeLogPhoto photo) {
    final scale = _detail * debugScale;
    return Size(
      math.max(1, (photo._size.width * scale).roundToDouble()),
      math.max(1, (photo._size.height * scale).roundToDouble()),
    );
  }

  static ui.Picture _drawPhoto(
    ui.FragmentProgram program,
    ChangeLogPhoto photo,
    Size size, {
    Rect? area,
  }) => _draw(
    program,
    size: size,
    area: area,
    scene: photo._scene.index.toDouble(),
    seed: photo._seed,
    light: photo._light,
    isSideLit: photo._scene.isSideLit,
  );

  static ui.Picture _draw(
    ui.FragmentProgram program, {
    required Size size,
    required double scene,
    required double seed,
    required _Light light,
    Rect? area,
    bool isSideLit = false,
  }) {
    final (x, y, z) = isSideLit ? light.side : light.sun;
    final length = math.sqrt(x * x + y * y + z * z);
    final gain = isSideLit ? 1.12 : 1.0;
    final values = [
      size.width,
      size.height,
      scene,
      seed,
      x / length,
      y / length,
      z / length,
      light.sunlight.$1 * gain,
      light.sunlight.$2 * gain,
      light.sunlight.$3 * gain,
      light.overhead.$1,
      light.overhead.$2,
      light.overhead.$3,
      light.skyline.$1,
      light.skyline.$2,
      light.skyline.$3,
    ];
    final shader = program.fragmentShader();
    for (final (index, value) in values.indexed) {
      shader.setFloat(index, value);
    }
    final bounds = area ?? Offset.zero & size;
    final recorder = ui.PictureRecorder();
    Canvas(recorder)
      ..translate(-bounds.left, -bounds.top)
      ..drawRect(bounds, Paint()..shader = shader);
    final picture = recorder.endRecording();
    shader.dispose();
    return picture;
  }

  static ui.Image _rasterize(ui.Picture picture, Size size) {
    final image = picture.toImageSync(size.width.round(), size.height.round());
    picture.dispose();
    return image;
  }

  @override
  void dispose() {
    _isDisposed = true;
    _lifecycle.dispose();
    _clearStrips();
    for (final image in _images.values) {
      image.dispose();
    }
    super.dispose();
  }
}
