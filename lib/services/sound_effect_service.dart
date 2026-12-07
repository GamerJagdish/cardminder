import 'package:audioplayers/audioplayers.dart';

/// Sound effect service using [audioplayers] configured for low-latency
/// media audio playback that routes to Bluetooth headphones, wired headsets,
/// or device speakers, respecting system media volume and mute.
class SoundEffectService {
  /// Players being set up or ready, shared by every caller.
  static Future<List<AudioPlayer>>? _players;
  static int _playerIndex = 0;

  /// Sets up the players ahead of the first honk.
  static Future<void> init() => _loadPlayers();

  static Future<List<AudioPlayer>> _loadPlayers() async {
    final pending = _players ??= _createPlayers();
    final players = await pending;
    // Forget a failed setup so the next honk tries again.
    if (players.isEmpty && identical(_players, pending)) {
      _players = null;
    }
    return players;
  }

  /// Returns the ready players, or an empty list if setup failed.
  static Future<List<AudioPlayer>> _createPlayers() async {
    final players = <AudioPlayer>[];
    try {
      await AudioPlayer.global.setAudioContext(
        AudioContext(
          android: const AudioContextAndroid(
            isSpeakerphoneOn: false,
            stayAwake: false,
            contentType: AndroidContentType.music,
            usageType: AndroidUsageType.media,
            audioFocus: AndroidAudioFocus.none,
          ),
          iOS: AudioContextIOS(
            category: AVAudioSessionCategory.ambient,
            options: const {
              AVAudioSessionOptions.mixWithOthers,
              AVAudioSessionOptions.defaultToSpeaker,
            },
          ),
        ),
      );

      for (int i = 0; i < 4; i++) {
        final player = AudioPlayer();
        players.add(player);
        await player.setPlayerMode(PlayerMode.lowLatency);
      }
      return players;
    } catch (_) {
      await _disposeAll(players);
      return [];
    }
  }

  static Future<void> playHonk() async {
    final players = await _loadPlayers();
    if (players.isEmpty) return;

    try {
      final player = players[_playerIndex % players.length];
      _playerIndex++;
      await player.stop();
      await player.play(
        AssetSource('clown-horn-honks.mp3'),
        mode: PlayerMode.lowLatency,
      );
    } catch (_) {}
  }

  static Future<void> dispose() async {
    final pending = _players;
    _players = null;
    if (pending == null) return;
    await _disposeAll(await pending);
  }

  static Future<void> _disposeAll(List<AudioPlayer> players) async {
    for (final player in players) {
      try {
        await player.dispose();
      } catch (_) {}
    }
  }
}
