import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:magicepaperapp/utils/epd/display_device.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Result of toggling a display's favorite status.
class FavoriteToggleResult {
  /// Whether the display is currently marked as a favorite in memory.
  final bool isFavorite;

  /// Whether the change was successfully persisted to local storage.
  final bool persisted;

  const FavoriteToggleResult({
    required this.isFavorite,
    required this.persisted,
  });
}

/// Persists and manages the user's favorite ePaper display identifiers.
class DisplayFavoritesProvider with ChangeNotifier {
  static const String storageKey = 'favorite_displays';

  final Future<SharedPreferences> Function() _prefsProvider;

  Set<String> _favoriteIds = <String>{};
  bool _isLoaded = false;
  bool _isDisposed = false;
  bool _clearedBeforeLoad = false;
  bool _hasUnpersistedChanges = false;
  int _clearEpoch = 0;
  int _mutationSeq = 0;
  int _pendingWrites = 0;
  int _pendingDeferredOps = 0;
  Future<bool>? _loadFuture;
  Future<void> _writeQueue = Future<void>.value();

  DisplayFavoritesProvider({
    Future<SharedPreferences> Function()? prefsProvider,
  }) : _prefsProvider = prefsProvider ?? SharedPreferences.getInstance;

  /// Returns an unmodifiable view of the stored favorite display IDs.
  Set<String> get favoriteIds => Set.unmodifiable(_favoriteIds);

  /// Whether initial loading from local storage has completed successfully.
  bool get isLoaded => _isLoaded;

  /// Stable, unique identifier for a [DisplayDevice] across brands.
  ///
  /// Uses both `brand.name` and `modelId` because different brands can expose
  /// displays that share the same `modelId` (for example `GDEY037Z03`).
  static String idFor(DisplayDevice display) =>
      '${display.brand.name}:${display.modelId}';

  /// Returns whether [display] is marked as a favorite.
  bool isFavorite(DisplayDevice display) =>
      _favoriteIds.contains(idFor(display));

  /// Returns whether [favoriteId] is marked as a favorite.
  bool isFavoriteId(String favoriteId) => _favoriteIds.contains(favoriteId);

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }

  void _notifyIfNotDisposed() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  /// Loads favorite display IDs from [SharedPreferences].
  ///
  /// Safely ignores missing, empty, or malformed stored data, and remains
  /// retryable if reading from storage fails.
  Future<void> loadFavorites() async {
    await _ensureLoaded();
  }

  Future<bool> _ensureLoaded() {
    if (_isLoaded) return Future<bool>.value(true);
    return _loadFuture ??= _performLoad();
  }

  Future<bool> _performLoad() async {
    final startEpoch = _clearEpoch;
    try {
      final prefs = await _prefsProvider();
      final raw = prefs.get(storageKey);
      final loadedIds = _parseStoredIds(raw);

      if (_isDisposed) return false;

      final wasCleared = _clearedBeforeLoad || _clearEpoch != startEpoch;
      if (!wasCleared) {
        _favoriteIds = loadedIds;
      }
      _isLoaded = true;
      _notifyIfNotDisposed();
      return true;
    } catch (error) {
      // Allow a later operation or loadFavorites() call to retry loading.
      _loadFuture = null;
      debugPrint('Error loading favorite displays: $error');
      return false;
    }
  }

  Set<String> _parseStoredIds(Object? raw) {
    if (raw == null) return <String>{};
    if (raw is! List) {
      debugPrint(
        'Ignoring malformed favorite displays value of type ${raw.runtimeType}',
      );
      return <String>{};
    }

    return raw
        .whereType<String>()
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet();
  }

  /// Toggles the favorite state of [display] and persists an immutable snapshot.
  ///
  /// When already loaded, updates in-memory state optimistically and queues the
  /// snapshot for serialized persistence. Before initial loading completes (or
  /// after a failed load), defers state calculation until storage loads so
  /// pre-existing favorites are respected.
  Future<FavoriteToggleResult> toggleFavorite(DisplayDevice display) {
    final id = idFor(display);
    if (_isLoaded && _pendingDeferredOps == 0) {
      final added = !_favoriteIds.contains(id);
      if (added) {
        _favoriteIds.add(id);
      } else {
        _favoriteIds.remove(id);
      }
      final seq = ++_mutationSeq;
      _hasUnpersistedChanges = true;
      _notifyIfNotDisposed();

      final snapshot = _favoriteIds.toList()..sort();
      return _enqueueOperation<FavoriteToggleResult>(
        fallbackValue: FavoriteToggleResult(
          isFavorite: added,
          persisted: false,
        ),
        operation: () async {
          final ok = await _writeSnapshot(snapshot, seq);
          return FavoriteToggleResult(isFavorite: added, persisted: ok);
        },
      );
    }

    final opEpoch = _clearEpoch;
    _pendingDeferredOps++;
    return _enqueueOperation<FavoriteToggleResult>(
      fallbackValue: FavoriteToggleResult(
        isFavorite: _favoriteIds.contains(id),
        persisted: false,
      ),
      operation: () async {
        var deferredCounted = true;
        try {
          final loaded = await _ensureLoaded();
          if (!loaded || _isDisposed || opEpoch != _clearEpoch) {
            deferredCounted = false;
            _pendingDeferredOps--;
            return FavoriteToggleResult(
              isFavorite: _favoriteIds.contains(id),
              persisted: false,
            );
          }

          final added = !_favoriteIds.contains(id);
          if (added) {
            _favoriteIds.add(id);
          } else {
            _favoriteIds.remove(id);
          }
          final seq = ++_mutationSeq;
          _hasUnpersistedChanges = true;
          _notifyIfNotDisposed();

          final snapshot = _favoriteIds.toList()..sort();
          deferredCounted = false;
          _pendingDeferredOps--;
          final ok = await _writeSnapshot(snapshot, seq);
          return FavoriteToggleResult(isFavorite: added, persisted: ok);
        } finally {
          if (deferredCounted) {
            _pendingDeferredOps--;
          }
        }
      },
    );
  }

  /// Adds [display] to favorites and persists the change.
  ///
  /// Retries persistence if an earlier write failed or is still pending, and
  /// ensures initial loading succeeds before treating the call as a no-op.
  Future<bool> addFavorite(DisplayDevice display) {
    final id = idFor(display);
    if (_isLoaded && _pendingDeferredOps == 0) {
      if (!_hasUnpersistedChanges &&
          _pendingWrites == 0 &&
          _favoriteIds.contains(id)) {
        return Future<bool>.value(true);
      }
      final changed = _favoriteIds.add(id);
      final seq = ++_mutationSeq;
      _hasUnpersistedChanges = true;
      if (changed) {
        _notifyIfNotDisposed();
      }
      final snapshot = _favoriteIds.toList()..sort();
      return _enqueueOperation<bool>(
        fallbackValue: false,
        operation: () => _writeSnapshot(snapshot, seq),
      );
    }

    final opEpoch = _clearEpoch;
    _pendingDeferredOps++;
    return _enqueueOperation<bool>(
      fallbackValue: false,
      operation: () async {
        var deferredCounted = true;
        try {
          final loaded = await _ensureLoaded();
          if (!loaded || _isDisposed || opEpoch != _clearEpoch) {
            deferredCounted = false;
            _pendingDeferredOps--;
            return false;
          }
          if (!_hasUnpersistedChanges && _favoriteIds.contains(id)) {
            deferredCounted = false;
            _pendingDeferredOps--;
            return true;
          }
          final changed = _favoriteIds.add(id);
          final seq = ++_mutationSeq;
          _hasUnpersistedChanges = true;
          if (changed) {
            _notifyIfNotDisposed();
          }
          final snapshot = _favoriteIds.toList()..sort();
          deferredCounted = false;
          _pendingDeferredOps--;
          return await _writeSnapshot(snapshot, seq);
        } finally {
          if (deferredCounted) {
            _pendingDeferredOps--;
          }
        }
      },
    );
  }

  /// Removes [display] from favorites and persists the change.
  ///
  /// Coordinates with initial loading so a pre-load removal is not lost, and
  /// retries persistence if an earlier write failed or is still pending.
  Future<bool> removeFavorite(DisplayDevice display) {
    final id = idFor(display);
    if (_isLoaded && _pendingDeferredOps == 0) {
      if (!_hasUnpersistedChanges &&
          _pendingWrites == 0 &&
          !_favoriteIds.contains(id)) {
        return Future<bool>.value(true);
      }
      final changed = _favoriteIds.remove(id);
      final seq = ++_mutationSeq;
      _hasUnpersistedChanges = true;
      if (changed) {
        _notifyIfNotDisposed();
      }
      final snapshot = _favoriteIds.toList()..sort();
      return _enqueueOperation<bool>(
        fallbackValue: false,
        operation: () => _writeSnapshot(snapshot, seq),
      );
    }

    final opEpoch = _clearEpoch;
    _pendingDeferredOps++;
    return _enqueueOperation<bool>(
      fallbackValue: false,
      operation: () async {
        var deferredCounted = true;
        try {
          final loaded = await _ensureLoaded();
          if (!loaded || _isDisposed || opEpoch != _clearEpoch) {
            deferredCounted = false;
            _pendingDeferredOps--;
            return false;
          }
          if (!_hasUnpersistedChanges && !_favoriteIds.contains(id)) {
            deferredCounted = false;
            _pendingDeferredOps--;
            return true;
          }
          final changed = _favoriteIds.remove(id);
          final seq = ++_mutationSeq;
          _hasUnpersistedChanges = true;
          if (changed) {
            _notifyIfNotDisposed();
          }
          final snapshot = _favoriteIds.toList()..sort();
          deferredCounted = false;
          _pendingDeferredOps--;
          return await _writeSnapshot(snapshot, seq);
        } finally {
          if (deferredCounted) {
            _pendingDeferredOps--;
          }
        }
      },
    );
  }

  /// Removes all saved favorite displays and clears persisted storage.
  ///
  /// Intentional deletion remains supported even if an earlier load failed.
  Future<bool> clearFavorites() {
    _clearEpoch++;
    if (!_isLoaded) {
      _clearedBeforeLoad = true;
    }
    _favoriteIds = <String>{};
    final seq = ++_mutationSeq;
    _hasUnpersistedChanges = true;
    _notifyIfNotDisposed();

    return _enqueueOperation<bool>(
      fallbackValue: false,
      operation: () async {
        if (_loadFuture != null && !_isLoaded) {
          await _loadFuture;
        }
        if (_isDisposed) return false;
        final prefs = await _prefsProvider();
        final ok = await prefs.remove(storageKey);
        if (!ok) {
          _hasUnpersistedChanges = true;
          debugPrint('SharedPreferences.remove returned false');
          return false;
        }
        _isLoaded = true;
        _clearedBeforeLoad = false;
        if (_mutationSeq == seq) {
          _hasUnpersistedChanges = false;
        }
        return true;
      },
    );
  }

  Future<bool> _writeSnapshot(List<String> sortedIds, int targetSeq) async {
    final prefs = await _prefsProvider();
    final ok = await prefs.setStringList(storageKey, sortedIds);
    if (!ok) {
      _hasUnpersistedChanges = true;
      debugPrint('SharedPreferences.setStringList returned false');
      return false;
    }
    if (_mutationSeq == targetSeq) {
      _hasUnpersistedChanges = false;
    }
    return true;
  }

  Future<T> _enqueueOperation<T>({
    required T fallbackValue,
    required Future<T> Function() operation,
  }) {
    _pendingWrites++;
    final completer = Completer<T>();
    _writeQueue = _writeQueue.then((_) async {
      try {
        final result = await operation();
        completer.complete(result);
      } catch (error) {
        _hasUnpersistedChanges = true;
        debugPrint('Error saving favorite displays: $error');
        completer.complete(fallbackValue);
      } finally {
        _pendingWrites--;
      }
    });
    return completer.future;
  }
}
