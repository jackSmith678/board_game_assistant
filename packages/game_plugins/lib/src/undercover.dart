import 'package:game_core/game_core.dart';
import 'package:game_models/game_models.dart';

import 'word_pairs.dart';

const _invalid = GameError('INVALID_ACTION');
typedef _Deal = ({String spy, String commonWord, String spyWord});
typedef _Outcome = ({String winner, String reason});

/// The deal and individual ballots never enter a public projection.
final class UndercoverState {
  UndercoverState._(
    this._deal,
    this.alive, {
    this.round = 1,
    this.clues = const {},
    this.candidates = const [],
    this._votes = const {},
    this.tallies = const [],
    this.runoff = false,
    this._outcome,
  });
  final _Deal _deal;
  final List<String> alive, candidates;
  final int round;
  final bool runoff;
  final Map<String, String?> clues, _votes;
  final List<Fields> tallies;
  final _Outcome? _outcome;
  String? get speaker => alive.where((p) => !clues.containsKey(p)).firstOrNull;

  UndercoverState _change({
    List<String>? alive,
    Map<String, String?>? clues,
    List<String>? candidates,
    Map<String, String?>? votes,
    List<Fields>? tallies,
    bool? runoff,
    _Outcome? outcome,
  }) => UndercoverState._(
    _deal,
    alive ?? this.alive,
    round: round,
    clues: clues ?? this.clues,
    candidates: candidates ?? this.candidates,
    votes: votes ?? _votes,
    tallies: tallies ?? this.tallies,
    runoff: runoff ?? this.runoff,
    outcome: outcome ?? _outcome,
  );

  UndercoverState _nextRound() =>
      UndercoverState._(_deal, alive, round: round + 1, tallies: tallies);
  UndercoverState _end(String winner, String reason) =>
      _change(outcome: (winner: winner, reason: reason));
}

final class Undercover implements GamePlugin<UndercoverState> {
  const Undercover({this.pairs = wordPairs, this.contentVersion = '1.0.0'});
  final Map<String, List<(String, String)>> pairs;
  final String contentVersion;
  static const themes = {
    'all': '随机混合',
    'daily': '生活好物',
    'food': '人间烟火',
    'outside': '出门走走',
  };

  @override
  GameMetadata get metadata => GameMetadata(
    contentVersion: contentVersion,
    rules: '1 名卧底，其他人拿到相同的词。轮流描述 45 秒，匿名投票 30 秒。平票加投一次，再平或全弃票则平局。找出卧底，普通方获胜。卧底坚持到只剩一名普通玩家就获胜。',
    options: const {'theme': ChoiceOption('选择词库', themes)},
    id: 'undercover_original',
    name: '词间暗号',
    version: '1.0.0',
    min: 3,
    max: 10,
    minutes: 12,
    category: '语言推理',
    source: '同桌原创',
    defaults: const {'theme': 'all'},
  );

  @override
  void validateOptions(Fields options, String contentVersion) {
    if (contentVersion != metadata.contentVersion ||
        options.length != 1 ||
        !themes.containsKey(options['theme'])) {
      throw _invalid;
    }
  }

  @override
  void validatePlayers(List<GameSeat> players, HostMode mode, Fields options) {
    if (players.length < metadata.min ||
        players.length > metadata.max ||
        !metadata.modes.contains(mode)) {
      throw const GameError('INVALID_STATE');
    }
  }

  @override
  UndercoverState createInitialState(GameSetup setup) {
    final theme = setup.options['theme'];
    final pool = theme == 'all'
        ? pairs.values.expand((items) => items).toList()
        : pairs[theme]!;
    final (a, b) = pool[setup.random.nextInt(pool.length)];
    final flip = setup.random.nextBool();
    final ids = List<String>.unmodifiable(setup.players.map((p) => p.id));
    final deal = (
      spy: ids[setup.random.nextInt(ids.length)],
      commonWord: flip ? b : a,
      spyWord: flip ? a : b,
    );
    return UndercoverState._(deal, ids);
  }

  @override
  String phase(UndercoverState s) => isFinished(s)
      ? 'finished'
      : s.candidates.isEmpty
      ? 'describe'
      : s.runoff
      ? 'runoff'
      : 'vote';

  @override
  int? durationMs(UndercoverState s) => isFinished(s)
      ? null
      : s.candidates.isEmpty
      ? 45000
      : 30000;

  @override
  GameStep<UndercoverState> handleAction(
    UndercoverState s,
    ActionContext context,
    GameEvent event,
  ) {
    if (isFinished(s)) throw const GameError('INVALID_STATE');
    switch (event) {
      case EndMatch():
        return GameStep(s._end('aborted', 'host'));
      case Departures(:final ids):
        return _depart(s, ids);
      case PhaseTimeout():
        return GameStep(s.candidates.isEmpty ? _describe(s, null) : _count(s));
      case Play(:final type, :final params):
        final id = context.playerId;
        if (id == null || !s.alive.contains(id)) throw _invalid;
        if (s.candidates.isEmpty) {
          if (type != 'describe') throw _invalid;
          if (s.speaker != id) throw const GameError('NOT_YOUR_TURN');
          final text = params['text'];
          if (params.length != 1 ||
              text is! String ||
              text.trim().isEmpty ||
              text.runes.length > 80 ||
              RegExp(
                r'[\x00-\x1F\x7F-\x9F\u200B-\u200F\u2028-\u202E\u2066-\u2069\uFEFF]',
              ).hasMatch(text)) {
            throw _invalid;
          }
          return GameStep(_describe(s, text.trim()));
        }
        if (s._votes.containsKey(id)) throw _invalid;
        String? choice;
        if (type == 'vote') {
          final target = params['targetPlayerId'];
          if (params.length != 1 ||
              target is! String ||
              target == id ||
              !s.candidates.contains(target)) {
            throw _invalid;
          }
          choice = target;
        } else if (type != 'abstain' || params.isNotEmpty) {
          throw _invalid;
        }
        final voted = s._change(
          votes: Map<String, String?>.unmodifiable({...s._votes, id: choice}),
        );
        if (voted._votes.length == s.alive.length) {
          return GameStep(_count(voted));
        }
        return GameStep(voted, nextPhase: false);
    }
  }

  UndercoverState _describe(UndercoverState s, String? text) {
    final next = s._change(
      clues: Map<String, String?>.unmodifiable({...s.clues, s.speaker!: text}),
    );
    return next.speaker == null ? next._change(candidates: next.alive) : next;
  }

  UndercoverState _count(UndercoverState s) {
    final counts = {for (final id in s.candidates) id: 0};
    var abstained = s.alive.length;
    for (final target in s._votes.values.whereType<String>()) {
      counts[target] = counts[target]! + 1;
      abstained--;
    }
    final high = counts.values.reduce((a, b) => a > b ? a : b);
    final leaders = List<String>.unmodifiable(
      s.candidates.where((id) => high > 0 && counts[id] == high),
    );
    final out = leaders.length == 1 ? leaders.single : null;
    final record = Map<String, Object?>.unmodifiable({
      'round': s.round,
      'runoff': s.runoff,
      'counts': Map<String, int>.unmodifiable(counts),
      'abstained': abstained,
      'eliminatedId': out,
    });
    final next = s._change(
      tallies: List<Fields>.unmodifiable([...s.tallies, record]),
      votes: const {},
    );
    if (leaders.isEmpty) return next._end('draw', 'abstained');
    if (out == null) {
      if (s.runoff) return next._end('draw', 'tie');
      return next._change(candidates: leaders, runoff: true);
    }
    final reduced = _remove(next, {out});
    return isFinished(reduced) ? reduced : reduced._nextRound();
  }

  UndercoverState _remove(UndercoverState s, Set<String> ids) {
    final alive = List<String>.unmodifiable(
      s.alive.where((id) => !ids.contains(id)),
    );
    final next = s._change(alive: alive);
    if (alive.isEmpty) return next._end('aborted', 'empty');
    if (!alive.contains(s._deal.spy)) return next._end('civilian', 'found');
    if (alive.length <= 2) return next._end('spy', 'parity');
    return next;
  }

  GameStep<UndercoverState> _depart(UndercoverState s, Set<String> ids) {
    if (!s.alive.any(ids.contains)) return GameStep(s, nextPhase: false);
    final next = _remove(s, ids);
    if (isFinished(next)) return GameStep(next);
    if (s.candidates.isNotEmpty) return GameStep(next._nextRound());
    if (next.speaker == null) {
      return GameStep(next._change(candidates: next.alive));
    }
    return GameStep(next, nextPhase: s.speaker != next.speaker);
  }

  @override
  Fields buildPublicState(UndercoverState s) => {
    'round': s.round,
    'aliveIds': s.alive,
    'speakerId': isFinished(s) ? null : s.speaker,
    'clues': s.clues,
    'candidateIds': s.candidates,
    'submitted': s._votes.length,
    'tallies': s.tallies,
  };

  @override
  Fields? buildPrivateState(UndercoverState s, String playerId) {
    if (isFinished(s) || !s.alive.contains(playerId)) return null;
    final spy = s._deal.spy == playerId;
    final mayVote = s.candidates.isNotEmpty && !s._votes.containsKey(playerId);
    return {
      'role': spy ? 'spy' : 'civilian',
      'word': spy ? s._deal.spyWord : s._deal.commonWord,
      'actions': [
        if (s.speaker == playerId) 'describe',
        if (mayVote) ...['vote', 'abstain'],
      ],
      'targets': [
        if (mayVote)
          for (final id in s.candidates)
            if (id != playerId) id,
      ],
    };
  }

  @override
  Fields buildHostViewState(UndercoverState s) => {'living': s.alive.length};

  @override
  bool isFinished(UndercoverState s) => s._outcome != null;
  @override
  Fields buildResult(UndercoverState s) {
    final outcome = s._outcome;
    if (outcome == null) throw const GameError('INVALID_STATE');
    return {
      'winner': outcome.winner,
      'reason': outcome.reason,
      if (outcome.winner != 'aborted') ...{
        'spyId': s._deal.spy,
        'spyWord': s._deal.spyWord,
        'commonWord': s._deal.commonWord,
        'tallies': s.tallies,
      },
    };
  }
}
