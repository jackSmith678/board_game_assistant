/// Logs accept only stable events. Credentials and exception text stay out.
enum AppEvent { assetsReady, assetsUnavailable }

typedef AppLogger = void Function(AppEvent event);

enum FailureCode { invalidEnvironment, invalidBundle }

final class AppFailure implements Exception {
  const AppFailure(this.code);
  final FailureCode code;

  @override
  String toString() => 'AppFailure(${code.name})';
}

enum AppEnvironment {
  development,
  production;

  static AppEnvironment parse(String value) => switch (value) {
    'development' => development,
    'production' => production,
    _ => throw const AppFailure(FailureCode.invalidEnvironment),
  };

  static AppEnvironment get current => parse(
    const String.fromEnvironment('APP_ENV', defaultValue: 'production'),
  );
}
