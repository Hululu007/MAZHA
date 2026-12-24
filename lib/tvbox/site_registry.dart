import 'dart:async';

import 'package:m3_catvod/config/tvbox_config.dart';

enum SiteLifecycle { registered, initializing, ready, running, error, disabled }

/// Per-site state. A failure on one site is stored here and never mutates the
/// state of another site in the same config.
class SiteBinding {
  SiteBinding({required this.site})
    : state = SiteLifecycle.registered,
      updatedAt = DateTime.now();

  TvBoxSite site;
  SiteLifecycle state;
  String error = '';
  DateTime updatedAt;
  int generation = 0;

  /// A failed site stays retryable; only an explicitly disabled site is gated.
  bool get usable => state != SiteLifecycle.disabled;
}

/// P10-E2: registry + lifecycle gate for TVBox sites.
class SiteRegistry {
  SiteRegistry({
    this.maxConcurrent = 4,
    this.acquireTimeout = const Duration(seconds: 30),
  });

  final int maxConcurrent;

  /// A caller waiting for a concurrency slot must not wait forever when other
  /// sites are stuck in slow upstream calls.
  final Duration acquireTimeout;
  final Map<String, SiteBinding> _bindings = <String, SiteBinding>{};
  final Map<String, Future<void>> _locks = <String, Future<void>>{};
  final Set<String> _disabled = <String>{};

  int _running = 0;
  final List<Completer<void>> _waiters = <Completer<void>>[];

  Iterable<SiteBinding> get bindings => _bindings.values;
  List<TvBoxSite> get sites => _bindings.values
      .where((SiteBinding b) => b.usable)
      .map((SiteBinding b) => b.site)
      .toList();
  SiteBinding? of(String key) => _bindings[key];

  /// Replace the registry from a new config while keeping active site objects
  /// untouched when the site still exists; old removed sites are disabled.
  List<SiteBinding> update(List<TvBoxSite> sites) {
    final Set<String> incoming = <String>{};
    final List<SiteBinding> result = <SiteBinding>[];
    for (final TvBoxSite site in sites) {
      if (site.key.isEmpty || !incoming.add(site.key)) continue;
      final SiteBinding? old = _bindings[site.key];
      if (old != null && old.site.api == site.api && old.site.ext == site.ext) {
        old.site = site;
        old.generation++;
        old.error = '';
        if (old.state == SiteLifecycle.error ||
            (old.state == SiteLifecycle.disabled &&
                !_disabled.contains(site.key))) {
          old.state = SiteLifecycle.ready;
        }
        result.add(old);
      } else {
        final SiteBinding binding = SiteBinding(site: site);
        if (old != null) old.generation++;
        _bindings[site.key] = binding;
        result.add(binding);
      }
    }
    for (final SiteBinding old in _bindings.values) {
      if (!incoming.contains(old.site.key)) {
        old.state = SiteLifecycle.disabled;
        old.generation++;
      }
    }
    // Keep disabled tombstones in the map so UI can explain why they vanished.
    for (final String key in _disabled) {
      final SiteBinding? b = _bindings[key];
      if (b != null) b.state = SiteLifecycle.disabled;
    }
    return result;
  }

  void setDisabled(String key, bool disabled) {
    final SiteBinding? b = _bindings[key];
    if (b == null) return;
    if (disabled) {
      _disabled.add(key);
      b.state = SiteLifecycle.disabled;
    } else {
      _disabled.remove(key);
      b.state = SiteLifecycle.ready;
    }
    b.updatedAt = DateTime.now();
  }

  void transition(String key, SiteLifecycle next, {String error = ''}) {
    final SiteBinding? b = _bindings[key];
    if (b == null) return;
    if (_disabled.contains(key) && next != SiteLifecycle.disabled) return;
    b.state = next;
    if (error.isNotEmpty) b.error = error;
    if (next == SiteLifecycle.ready) b.error = '';
    b.updatedAt = DateTime.now();
  }

  /// Run a site-scoped operation with per-site serialization and a global
  /// concurrency cap. Different sites never share their request state.
  Future<T> run<T>(
    String key,
    Future<T> Function(TvBoxSite site) action,
  ) async {
    final SiteBinding? binding = _bindings[key];
    if (binding == null) {
      throw StateError('站点未注册: $key');
    }
    if (!binding.usable) {
      throw StateError('站点不可用: $key (${binding.state.name})');
    }
    final int generation = binding.generation;
    // Serialize mutations for the same site.
    final Future<void> previous = _locks[key] ?? Future<void>.value();
    final Completer<void> gate = Completer<void>();
    _locks[key] = gate.future;
    await previous;
    try {
      await _acquire();
      try {
        if (binding.generation != generation) {
          throw StateError('站点已更新: $key');
        }
        transition(key, SiteLifecycle.running);
        final T value = await action(binding.site);
        if (binding.generation == generation &&
            binding.state == SiteLifecycle.running) {
          transition(key, SiteLifecycle.ready);
        }
        return value;
      } catch (error) {
        if (binding.generation == generation) {
          transition(key, SiteLifecycle.error, error: _clean(error));
        }
        rethrow;
      } finally {
        _release();
      }
    } finally {
      if (!gate.isCompleted) gate.complete();
      if (identical(_locks[key], gate.future)) {
        _locks.remove(key)?.ignore();
      }
    }
  }

  Future<void> _acquire() async {
    while (_running >= maxConcurrent) {
      final Completer<void> waiter = Completer<void>();
      _waiters.add(waiter);
      try {
        await waiter.future.timeout(acquireTimeout);
      } on TimeoutException {
        _waiters.remove(waiter);
        // A slot may have been granted at the same moment the timeout fired.
        // Forward it to the next waiter instead of leaking it.
        if (waiter.isCompleted) _release();
        throw TimeoutException(
          '站点并发队列等待超过 ${acquireTimeout.inSeconds}s '
          '(maxConcurrent=$maxConcurrent)',
          acquireTimeout,
        );
      }
    }
    _running++;
  }

  void _release() {
    if (_running > 0) _running--;
    if (_waiters.isNotEmpty) {
      final Completer<void> waiter = _waiters.removeAt(0);
      if (!waiter.isCompleted) waiter.complete();
    }
  }

  String _clean(Object error) {
    final String text = error.toString();
    return text.length > 240 ? '${text.substring(0, 240)}…' : text;
  }
}
