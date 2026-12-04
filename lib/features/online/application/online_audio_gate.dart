/// Coordinates cache mutations with publication of native plans. Instances are
/// scoped to the same database object, never to a global filesystem path.
class OnlineAudioGate {
  static final _scopes = Expando<OnlineAudioGate>();
  static OnlineAudioGate forScope(Object scope) =>
      _scopes[scope] ??= OnlineAudioGate();
  Future<void> _tail = Future<void>.value();

  Future<T> run<T>(Future<T> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }
}
