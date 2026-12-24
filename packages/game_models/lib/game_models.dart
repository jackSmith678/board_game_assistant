/// The host's role, independent from the identity of a player seat.
enum HostMode { player, spectator }

enum RoomStatus {
  creating,
  waiting,
  preparing,
  playing,
  paused,
  finished,
  closed,
}

const avatars = ['leaf', 'sun', 'wave', 'star', 'moon', 'fire'];

/// Only these fields can appear on a public seat.
final class Seat {
  Seat(
    this.playerId,
    this.seatIndex,
    this.nickname,
    this.avatarId, {
    this.connected = false,
  });
  final String playerId, nickname, avatarId;
  final int seatIndex;
  bool connected;
  bool isReady = false;

  Map<String, Object> toJson() => {
    'playerId': playerId,
    'nickname': nickname,
    'avatarId': avatarId,
    'seatIndex': seatIndex,
    'isReady': isReady,
    'connectionStatus': connected ? 'connected' : 'disconnected',
  };
}
