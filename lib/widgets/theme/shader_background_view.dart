import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import '../../theme/theme_presets.dart';

/// Renders a hardware-accelerated animated GLSL fragment shader background.
///
/// Automatically handles FragmentProgram compilation caching, 60fps time ticking,
/// and graceful fallback rendering while loading.
class ShaderBackgroundView extends StatefulWidget {
  final AppThemePreset preset;
  final bool animate;
  final double opacity;
  final Widget? child;

  const ShaderBackgroundView({
    super.key,
    required this.preset,
    this.animate = true,
    this.opacity = 1.0,
    this.child,
  });

  /// Global static cache of loaded FragmentPrograms to avoid redundant asset loading.
  static final Map<String, ui.FragmentProgram> _programCache = {};

  @override
  State<ShaderBackgroundView> createState() => _ShaderBackgroundViewState();
}

/// How long the shader clock runs before it starts again from zero.
///
/// None of the shaders loop seamlessly, so the picture jumps when the clock
/// wraps. An hour keeps that jump rare while uTime stays small enough for
/// 32-bit float precision.
const _shaderTimeLoop = Duration(hours: 1);

class _ShaderBackgroundViewState extends State<ShaderBackgroundView>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late AnimationController _timeController;
  ui.FragmentProgram? _currentProgram;
  ui.FragmentShader? _shader;
  bool _isAppResumed = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _timeController = AnimationController(
      duration: _shaderTimeLoop,
      vsync: this,
    );

    if (widget.preset.shaderType != ShaderType.none &&
        widget.preset.shaderAsset.isNotEmpty) {
      if (widget.animate) {
        _timeController.repeat();
      }
      _loadShader(widget.preset.shaderAsset);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final isResumed = state == AppLifecycleState.resumed;
    if (_isAppResumed != isResumed) {
      _isAppResumed = isResumed;
      _syncAnimationState();
    }
  }

  void _syncAnimationState() {
    if (widget.preset.shaderType == ShaderType.none ||
        widget.preset.shaderAsset.isEmpty) {
      if (_timeController.isAnimating) {
        _timeController.stop();
      }
      return;
    }

    final shouldAnimate = widget.animate && _isAppResumed;
    if (shouldAnimate) {
      if (!_timeController.isAnimating) {
        _timeController.repeat();
      }
    } else {
      if (_timeController.isAnimating) {
        _timeController.stop();
      }
    }
  }

  @override
  void didUpdateWidget(covariant ShaderBackgroundView oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.preset.shaderType == ShaderType.none ||
        widget.preset.shaderAsset.isEmpty) {
      if (_timeController.isAnimating) {
        _timeController.stop();
      }
      _useProgram(null);
    } else {
      if (oldWidget.preset.shaderAsset != widget.preset.shaderAsset ||
          _currentProgram == null) {
        _loadShader(widget.preset.shaderAsset);
      }
      _syncAnimationState();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timeController.dispose();
    _shader?.dispose();
    super.dispose();
  }

  /// Switches to [program] and creates the one shader that is reused for
  /// every frame drawn with it.
  void _useProgram(ui.FragmentProgram? program) {
    if (program == _currentProgram) return;
    _shader?.dispose();
    _currentProgram = program;
    _shader = program?.fragmentShader();
  }

  Future<void> _loadShader(String assetPath) async {
    if (assetPath.isEmpty) return;

    if (ShaderBackgroundView._programCache.containsKey(assetPath)) {
      if (mounted) {
        setState(() {
          _useProgram(ShaderBackgroundView._programCache[assetPath]);
        });
      }
      return;
    }

    try {
      final program = await ui.FragmentProgram.fromAsset(assetPath);
      ShaderBackgroundView._programCache[assetPath] = program;

      // Another preset may have been picked while this one was loading.
      if (!mounted || widget.preset.shaderAsset != assetPath) return;
      setState(() {
        _useProgram(program);
      });
    } catch (e) {
      debugPrint('Error loading fragment shader $assetPath: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.preset.shaderType == ShaderType.none ||
        widget.preset.shaderAsset.isEmpty) {
      return widget.child ?? const SizedBox.shrink();
    }

    Widget content;

    final shader = _shader;
    if (shader != null) {
      content = RepaintBoundary(
        child: AnimatedBuilder(
          animation: _timeController,
          builder: (context, _) {
            return CustomPaint(
              painter: _ShaderPainter(
                shader: shader,
                time: _timeController.value * _shaderTimeLoop.inSeconds,
                preset: widget.preset,
              ),
              size: Size.infinite,
            );
          },
        ),
      );
    } else {
      // Graceful fallback during asset loading or on unsupported environments
      content = Container(
        decoration: BoxDecoration(
          color: widget.preset.bgColor,
          gradient: RadialGradient(
            center: const Alignment(0.4, -0.4),
            radius: 1.2,
            colors: [
              widget.preset.lineColor.withValues(alpha: 0.25),
              widget.preset.bgColor,
            ],
          ),
        ),
      );
    }

    if (widget.opacity < 1.0) {
      content = Opacity(opacity: widget.opacity, child: content);
    }

    if (widget.child != null) {
      return Stack(
        fit: StackFit.expand,
        children: [
          content,
          widget.child!,
        ],
      );
    }

    return content;
  }
}

class _ShaderPainter extends CustomPainter {
  final ui.FragmentShader shader;
  final double time;
  final AppThemePreset preset;

  _ShaderPainter({
    required this.shader,
    required this.time,
    required this.preset,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    // uniform vec2 uResolution; (index 0, 1)
    shader.setFloat(0, size.width);
    shader.setFloat(1, size.height);

    // uniform float uTime; (index 2)
    shader.setFloat(2, time);

    // uniform vec4 uLineColor; (index 3, 4, 5, 6)
    shader.setFloat(3, preset.lineColor.r);
    shader.setFloat(4, preset.lineColor.g);
    shader.setFloat(5, preset.lineColor.b);
    shader.setFloat(6, preset.lineColor.a);

    // uniform vec4 uBgColor; (index 7, 8, 9, 10)
    shader.setFloat(7, preset.bgColor.r);
    shader.setFloat(8, preset.bgColor.g);
    shader.setFloat(9, preset.bgColor.b);
    shader.setFloat(10, preset.bgColor.a);

    final paint = Paint()..shader = shader;
    canvas.drawRect(Offset.zero & size, paint);
  }

  @override
  bool shouldRepaint(covariant _ShaderPainter oldDelegate) {
    return oldDelegate.time != time ||
        oldDelegate.preset.id != preset.id ||
        oldDelegate.shader != shader;
  }
}
