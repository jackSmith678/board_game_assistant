import 'package:game_core/game_core.dart';
import 'package:game_models/game_models.dart';

import 'questions.dart';

const _invalid = GameError('INVALID_ACTION');

final class QuizState {
  QuizState._(
    this._deck,
    this.index,
    Map<String, int> scores, {
    Map<String, int> answers = const {},
    this.revealed = false,
    this.end,
  }) : scores = Map.unmodifiable(scores),
       _answers = Map.unmodifiable(answers);

  final List<Question> _deck;
  final Map<String, int> scores, _answers;
  final int index;
  final bool revealed;
  final String? end;
  Question get _current => _deck[index];

  QuizState _settle() {
    final correct = _current.answer;
    return QuizState._(
      _deck,
      index,
      {
        for (final e in scores.entries)
          e.key: e.value + (_answers[e.key] == correct ? 1 : 0),
      },
      answers: _answers,
      revealed: true,
      end: index == _deck.length - 1 ? 'complete' : null,
    );
  }

  GameStep<QuizState> _collect(
    Map<String, int> remaining,
    Map<String, int> votes,
  ) {
    final next = QuizState._(
      _deck,
      index,
      remaining,
      answers: votes,
      revealed: revealed,
    );
    if (remaining.isEmpty) return GameStep(next._abort('empty'));
    if (!revealed && votes.length == remaining.length) {
      return GameStep(next._settle());
    }
    return GameStep(next, nextPhase: false);
  }

  QuizState _abort(String reason) =>
      QuizState._(_deck, index, scores, end: reason);
}

final class Quiz implements GamePlugin<QuizState> {
  const Quiz({this.bank = questions, this.contentVersion = '1.0.0'});
  final List<Question> bank;
  final String contentVersion;
  @override
  GameMetadata get metadata => GameMetadata(
    id: 'quiz_original',
    name: '五题小赛',
    version: '1.0.0',
    contentVersion: contentVersion,
    min: 2,
    max: 10,
    minutes: 2,
    category: '知识问答',
    source: '同桌原创',
    rules: '随机五道四选一，每题 20 秒。每人只能提交一次，答对加 1 分，超时不得分。每题结束后揭晓答案，最高分可并列。退出者不参与排名。',
  );
  @override
  void validateOptions(Fields options, String contentVersion) {
    if (options.isNotEmpty ||
        contentVersion != this.contentVersion ||
        bank.length < 5) {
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
  QuizState createInitialState(GameSetup setup) {
    final pool = bank.toList()..shuffle(setup.random);
    final deck = pool.take(5).map((q) {
      final order = [0, 1, 2, 3]..shuffle(setup.random);
      return (
        prompt: q.prompt,
        choices: List<String>.unmodifiable(order.map((i) => q.choices[i])),
        answer: order.indexOf(q.answer),
      );
    });
    return QuizState._(List.unmodifiable(deck), 0, {
      for (final p in setup.players) p.id: 0,
    });
  }

  @override
  String phase(QuizState s) => isFinished(s)
      ? 'finished'
      : s.revealed
      ? 'reveal'
      : 'question';
  @override
  int? durationMs(QuizState s) => isFinished(s)
      ? null
      : s.revealed
      ? 4000
      : 20000;
  @override
  GameStep<QuizState> handleAction(
    QuizState s,
    ActionContext ctx,
    GameEvent event,
  ) {
    if (isFinished(s)) throw const GameError('INVALID_STATE');
    switch (event) {
      case EndMatch():
        return GameStep(s._abort('host'));
      case PhaseTimeout():
        return GameStep(
          s.revealed
              ? QuizState._(s._deck, s.index + 1, s.scores)
              : s._settle(),
        );
      case Departures(:final ids):
        return s._collect(
          {...s.scores}..removeWhere((id, _) => ids.contains(id)),
          {...s._answers}..removeWhere((id, _) => ids.contains(id)),
        );
      case Play(:final type, :final params):
        final id = ctx.playerId, choice = params['index'];
        if (id == null ||
            !s.scores.containsKey(id) ||
            s.revealed ||
            s._answers.containsKey(id) ||
            type != 'answer' ||
            params.length != 1 ||
            choice is! int ||
            choice < 0 ||
            choice >= 4) {
          throw _invalid;
        }
        return s._collect(s.scores, {...s._answers, id: choice});
    }
  }

  @override
  Fields buildPublicState(QuizState s) => {
    'number': s.index + 1,
    'total': s._deck.length,
    'prompt': s._current.prompt,
    'choices': s._current.choices,
    'submitted': s._answers.length,
    'scores': s.scores,
    if (s.revealed) 'correctIndex': s._current.answer,
  };
  @override
  Fields? buildPrivateState(QuizState s, String playerId) {
    if (isFinished(s) || !s.scores.containsKey(playerId)) return null;
    return {
      'selected': s._answers[playerId],
      'actions': [
        if (!s.revealed && !s._answers.containsKey(playerId)) 'answer',
      ],
    };
  }

  @override
  Fields buildHostViewState(QuizState s) => {'players': s.scores.length};
  @override
  bool isFinished(QuizState s) => s.end != null;
  @override
  Fields buildResult(QuizState s) {
    if (!isFinished(s)) throw const GameError('INVALID_STATE');
    if (s.end != 'complete') return {'winner': 'aborted', 'reason': s.end};
    final best = s.scores.values.reduce((a, b) => a > b ? a : b);
    return {
      'reason': 'complete',
      'best': best,
      'winnerIds': [
        for (final e in s.scores.entries)
          if (e.value == best) e.key,
      ],
    };
  }
}
