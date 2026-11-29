/// Transport-independent cancellation used by the copied debounce/facet logic.
class SearchCancellation {
  bool _cancelled = false;
  bool get isCancelled => _cancelled;
  void cancel() => _cancelled = true;
  void throwIfCancelled() {
    if (_cancelled) throw StateError('Search request cancelled');
  }
}
