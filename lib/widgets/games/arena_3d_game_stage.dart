import 'package:flutter/material.dart';
import '../../models/arena_game_models.dart';
import '../../theme/islamic_theme.dart';
import 'arena_3d_backdrop.dart';
import 'arena_match_pause_scope.dart';
import 'engine_memory_path_3d.dart';
import 'engine_runner_target_3d.dart';
import 'engine_strategy_rhythm_3d.dart';
import 'engine_word_astrolabe_3d.dart';
import 'gfx/arena_live_events_controller.dart';
import 'gfx/arena_stage_fx.dart';
import 'gfx/arena_4k_stage_compositor.dart';

/// الموجّه الموحد الذي يشغّل المحرك ثلاثي الأبعاد المناسب لكل واحدة من الـ 30 لعبة
/// مع طبقة الأحداث الحية وصناديق الجوائز وتدفئة الخلفيات والمؤثرات.
class Arena3DGameStage extends StatefulWidget {
  final ArenaMatchConfig config;
  final ThemePalette palette;
  final ArenaGameFinishCallback onFinished;
  final ValueNotifier<bool>? matchPaused;
  final bool visualEffectsEnabled;
  final bool lowPowerMode;

  const Arena3DGameStage({
    super.key,
    required this.config,
    required this.palette,
    required this.onFinished,
    this.matchPaused,
    this.visualEffectsEnabled = true,
    this.lowPowerMode = false,
  });

  @override
  State<Arena3DGameStage> createState() => _Arena3DGameStageState();
}

class _Arena3DGameStageState extends State<Arena3DGameStage> {
  final ArenaStageFxController _fxController = ArenaStageFxController();
  final ValueNotifier<bool> _localPauseNotifier = ValueNotifier<bool>(false);
  bool _isMatchPaused = false;

  ValueNotifier<bool> get _pauseNotifier =>
      widget.matchPaused ?? _localPauseNotifier;

  @override
  void initState() {
    super.initState();
    _isMatchPaused = _pauseNotifier.value;
    _pauseNotifier.addListener(_handlePauseChanged);
    _applyGraphicsPreferences();
    _fxController.setPaused(_isMatchPaused);
    _warmScenes();
  }

  void _applyGraphicsPreferences() {
    _fxController.setVisualEffectsEnabled(widget.visualEffectsEnabled);
    _fxController.setBatterySaverMode(widget.lowPowerMode);
  }

  void _handlePauseChanged() {
    if (!mounted || _isMatchPaused == _pauseNotifier.value) return;
    setState(() => _isMatchPaused = _pauseNotifier.value);
    _fxController.setPaused(_isMatchPaused);
  }

  void _warmScenes() {
    final source = widget.config.resolvedBackdropAsset;
    Arena4KStageCompositor.prepareFallback(
      source,
      Arena4KStageAssets.fallbackForGame(
        widget.config.game,
        worldIndex: widget.config.worldIndex,
      ),
    ).then((_) {
      if (mounted) setState(() {});
    });
    Arena4KStageCompositor.warmBackdropImage(
      source,
      targetWidth: widget.lowPowerMode ? 640 : 1080,
    ).then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(covariant Arena3DGameStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.matchPaused != widget.matchPaused) {
      (oldWidget.matchPaused ?? _localPauseNotifier)
          .removeListener(_handlePauseChanged);
      _isMatchPaused = _pauseNotifier.value;
      _pauseNotifier.addListener(_handlePauseChanged);
      _fxController.setPaused(_isMatchPaused);
    }
    if (oldWidget.config.resolvedBackdropAsset !=
            widget.config.resolvedBackdropAsset ||
        oldWidget.lowPowerMode != widget.lowPowerMode) {
      _warmScenes();
    }
    if (oldWidget.visualEffectsEnabled != widget.visualEffectsEnabled ||
        oldWidget.lowPowerMode != widget.lowPowerMode) {
      _applyGraphicsPreferences();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _fxController.setReducedMotion(MediaQuery.disableAnimationsOf(context));
  }

  @override
  void dispose() {
    _pauseNotifier.removeListener(_handlePauseChanged);
    _localPauseNotifier.dispose();
    _fxController.dispose();
    super.dispose();
  }

  Widget _buildEngine() {
    switch (widget.config.game.engineType) {
      case ArenaEngineType.runner3D:
        return Runner3DEngineWidget(
          config: widget.config,
          palette: widget.palette,
          onFinished: widget.onFinished,
        );
      case ArenaEngineType.target3D:
        return Target3DEngineWidget(
          config: widget.config,
          palette: widget.palette,
          onFinished: widget.onFinished,
        );
      case ArenaEngineType.memory3D:
        return Memory3DEngineWidget(
          config: widget.config,
          palette: widget.palette,
          onFinished: widget.onFinished,
        );
      case ArenaEngineType.path3D:
        return Path3DEngineWidget(
          config: widget.config,
          palette: widget.palette,
          onFinished: widget.onFinished,
        );
      case ArenaEngineType.wordForge3D:
        return WordForge3DEngineWidget(
          config: widget.config,
          palette: widget.palette,
          onFinished: widget.onFinished,
        );
      case ArenaEngineType.astrolabe3D:
        return Astrolabe3DEngineWidget(
          config: widget.config,
          palette: widget.palette,
          onFinished: widget.onFinished,
        );
      case ArenaEngineType.strategyGrid3D:
        return StrategyGrid3DEngineWidget(
          config: widget.config,
          palette: widget.palette,
          onFinished: widget.onFinished,
        );
      case ArenaEngineType.rhythmPulse3D:
        return RhythmPulse3DEngineWidget(
          config: widget.config,
          palette: widget.palette,
          onFinished: widget.onFinished,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return TickerMode(
      enabled: !_isMatchPaused,
      child: ArenaMatchPauseScope(
        pauseNotifier: _pauseNotifier,
        child: AbsorbPointer(
          absorbing: _isMatchPaused,
          child: ArenaStageFxScope(
            controller: _fxController,
            child: Stack(
              children: [
                Positioned.fill(
                  child: AnimatedBuilder(
                    animation: _fxController,
                    builder: (_, child) => Transform.translate(
                      offset: reduceMotion
                          ? Offset.zero
                          : _fxController.shakeOffset,
                      child: child,
                    ),
                    child: RepaintBoundary(child: _buildEngine()),
                  ),
                ),
                Positioned.fill(
                  child: ArenaLiveEventsOverlay(
                    config: widget.config,
                    reduceMotion: reduceMotion,
                    isPaused: _isMatchPaused,
                  ),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: ArenaStageFxOverlay(controller: _fxController),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
