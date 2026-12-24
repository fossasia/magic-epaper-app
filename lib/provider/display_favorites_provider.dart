import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:magicepaperapp/utils/epd/display_device.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persistence outcome for a favorite toggle operation.
enum FavoriteSaveStatus {
  /// The updated favorite state was written to local storage.
  saved,

  /// The persistence wait timed out before confirmation completed.
  timedOut,

  /// Loading or saving failed, or storage rejected the write.
  failed,
}

/// Result of toggling a display's favorite status.
class FavoriteToggleResult {
  /// Whether the display is marked as a favorite after the operation.
  final bool isFavorite;

  /// Whether the change was confirmed as persisted to local storage.
  final bool persisted;

  /// Detailed outcome distinguishing confirmed, timed-out, and rejected saves.
  final FavoriteSaveStatus status;

  const FavoriteToggleResult({
    required this.isFavorite,
    required this.persisted,
    FavoriteSaveStatus? status,
  }) : status = status ??
            (persisted ? FavoriteSaveStatus.saved : FavoriteSaveStatus.failed);

  /// Whether persistence exceeded the wait timeout and remains unconfirmed.
  bool get isTimedOut => status == FavoriteSaveStatus.timedOut;
}

/// Persists and manages the user's favorite ePaper display identifiers.
class DisplayFavoritesProvider with ChangeNotifier {
  static const String storageKey = 'favorite_displays';
  static const Duration defaultStorageTimeout = Duration(seconds: 10);

  final Future<SharedPreferences> Function() _prefsProvider;
  final Duration _loadTimeout;
  final Duration _writeTimeout;

  Set<String> _favoriteIds = <String>{};
  bool _isLoaded = false;
  bool _isLoading = false;
  bool _hasLoadError = false;
  bool _isDisposed = false;
  bool _clearedBeforeLoad = false;
  bool _hasUnpersistedChanges = false;
  int _clearEpoch = 0;
  int _mutationSeq = 0;
  int _pendingWrites = 0;
  int _pendingDeferredOps = 0;
  Object? _activeLoadToken;
  Completer<bool>? _activeLoadCompleter;
  Future<bool>? _loadFuture;
  Future<void> _writeQueue = Future<void>.value();

  DisplayFavoritesProvider({
    Future<SharedPreferences> Function()? prefsProvider,
    Duration loadTimeout = defaultStorageTimeout,
    Duration writeTimeout = defaultStorageTimeout,
  })  : _prefsProvider = prefsProvider ?? SharedPreferences.getInstance,
        _loadTimeout = loadTimeout,
        _writeTimeout = writeTimeout;

  /// Returns an unmodifiable view of the stored favorite display IDs.
  Set<String> get favoriteIds => Set.unmodifiable(_favoriteIds);

  /// Whether initial loading from local storage has completed successfully.
  bool get isLoaded => _isLoaded;

  /// Whether an initial or retry load from local storage is currently in flight.
  bool get isLoading => _isLoading;

  /// Whether the most recent load attempt failed or timed out without succeeding.
  bool get hasLoadError => _hasLoadError;

  /// Number of deferred pre-load operations currently queued ahead of load completion.
  @visibleForTesting
  int get pendingDeferredOpsCount => _pendingDeferredOps;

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
  /// retryable if reading from storage fails or times out.
  Future<bool> loadFavorites() => _ensureLoaded();

  Future<bool> _ensureLoaded() {
    if (_isLoaded) return Future<bool>.value(true);
    final existing = _loadFuture;
    if (existing != null) return existing;
    final attempt = _performLoad();
    if (_isLoading) {
      _loadFuture = attempt;
    }
    return attempt;
  }

  Future<Set<String>> _readStoredIds() async {
    final prefs = await _prefsProvider();
    final raw = prefs.get(storageKey);
    return _parseStoredIds(raw);
  }

  Future<bool> _performLoad() async {
    final startEpoch = _clearEpoch;
    final token = Object();
    final loadCompleter = Completer<bool>();
    _activeLoadToken = token;
    _activeLoadCompleter = loadCompleter;
    _isLoading = true;
    _hasLoadError = false;
    Future<void>.microtask(() {
      if (!_isDisposed && identical(_activeLoadToken, token) && _isLoading) {
        _notifyIfNotDisposed();
      }
    });

    try {
      final readFuture = _readStoredIds();
      // Detach unhandled late errors if a hung storage future fails after timeout.
      readFuture.ignore();
      final timedReadFuture = readFuture.timeout(_loadTimeout);
      timedReadFuture.ignore();
      final loadedIds = await Future.any<Set<String>?>([
        timedReadFuture,
        loadCompleter.future.then((_) => null),
      ]);

      if (loadCompleter.isCompleted) {
        return await loadCompleter.future;
      }

      if (_isDisposed || !identical(_activeLoadToken, token)) {
        if (!loadCompleter.isCompleted) {
          loadCompleter.complete(false);
        }
        return false;
      }

      final wasCleared = _clearedBeforeLoad || _clearEpoch != startEpoch;
      if (!wasCleared && !_isLoaded && loadedIds != null) {
        _favoriteIds = loadedIds;
      }
      _isLoaded = true;
      _isLoading = false;
      _hasLoadError = false;
      _notifyIfNotDisposed();
      if (!loadCompleter.isCompleted) {
        loadCompleter.complete(true);
      }
      return true;
    } catch (error) {
      if (loadCompleter.isCompleted) {
        return await loadCompleter.future;
      }
      final alreadyReady = !_isDisposed && _isLoaded;
      // Allow a later operation or loadFavorites() call to retry loading,
      // unless a newer load attempt or clear has already superseded this token.
      if (identical(_activeLoadToken, token)) {
        _loadFuture = null;
        _isLoading = false;
        if (!alreadyReady) {
          _hasLoadError = true;
          _notifyIfNotDisposed();
        }
      }
      debugPrint('Error loading favorite displays: $error');
      if (!loadCompleter.isCompleted) {
        loadCompleter.complete(alreadyReady);
      }
      return alreadyReady;
    } finally {
      if (identical(_activeLoadCompleter, loadCompleter)) {
        _activeLoadCompleter = null;
      }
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
  /// When already loaded, updates in-memory state optimistically, reserves the
  /// write slot before notifying listeners, and queues the snapshot for
  /// serialized persistence. Before initial loading completes (or after a failed
  /// load), defers state calculation until storage loads so pre-existing
  /// favorites are respected.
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
      final snapshot = _favoriteIds.toList()..sort();
      final resultFuture = _enqueueOperation<FavoriteToggleResult>(
        onFailure: () => FavoriteToggleResult(
          isFavorite: added,
          persisted: false,
          status: FavoriteSaveStatus.failed,
        ),
        onTimeout: () => FavoriteToggleResult(
          isFavorite: added,
          persisted: false,
          status: FavoriteSaveStatus.timedOut,
        ),
        operation: (_) async {
          final ok = await _writeSnapshot(snapshot, seq);
          return FavoriteToggleResult(
            isFavorite: added,
            persisted: ok,
            status: ok ? FavoriteSaveStatus.saved : FavoriteSaveStatus.failed,
          );
        },
      );
      _notifyIfNotDisposed();
      return resultFuture;
    }

    final opEpoch = _clearEpoch;
    _pendingDeferredOps++;
    bool? appliedFavoriteState;
    var deferredCounted = true;
    void releaseDeferredCount() {
      if (deferredCounted) {
        deferredCounted = false;
        _pendingDeferredOps--;
      }
    }

    return _enqueueOperation<FavoriteToggleResult>(
      onFailure: () {
        releaseDeferredCount();
        return FavoriteToggleResult(
          isFavorite: appliedFavoriteState ?? _favoriteIds.contains(id),
          persisted: false,
          status: FavoriteSaveStatus.failed,
        );
      },
      onTimeout: () {
        releaseDeferredCount();
        return FavoriteToggleResult(
          isFavorite: appliedFavoriteState ?? _favoriteIds.contains(id),
          persisted: false,
          status: FavoriteSaveStatus.timedOut,
        );
      },
      operation: (isTimedOut) async {
        try {
          if (isTimedOut() || _isDisposed || opEpoch != _clearEpoch) {
            releaseDeferredCount();
            return FavoriteToggleResult(
              isFavorite: _favoriteIds.contains(id),
              persisted: false,
              status: isTimedOut()
                  ? FavoriteSaveStatus.timedOut
                  : FavoriteSaveStatus.failed,
            );
          }

          final loaded = await _ensureLoaded();
          if (!loaded ||
              isTimedOut() ||
              _isDisposed ||
              opEpoch != _clearEpoch) {
            releaseDeferredCount();
            return FavoriteToggleResult(
              isFavorite: _favoriteIds.contains(id),
              persisted: false,
              status: isTimedOut()
                  ? FavoriteSaveStatus.timedOut
                  : FavoriteSaveStatus.failed,
            );
          }

          final added = !_favoriteIds.contains(id);
          if (added) {
            _favoriteIds.add(id);
          } else {
            _favoriteIds.remove(id);
          }
          appliedFavoriteState = added;
          final seq = ++_mutationSeq;
          _hasUnpersistedChanges = true;
          final snapshot = _favoriteIds.toList()..sort();
          releaseDeferredCount();
          _notifyIfNotDisposed();

          final ok = await _writeSnapshot(snapshot, seq);
          return FavoriteToggleResult(
            isFavorite: added,
            persisted: ok,
            status: ok ? FavoriteSaveStatus.saved : FavoriteSaveStatus.failed,
          );
        } finally {
          releaseDeferredCount();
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
      final snapshot = _favoriteIds.toList()..sort();
      final resultFuture = _enqueueOperation<bool>(
        onFailure: () => false,
        operation: (_) => _writeSnapshot(snapshot, seq),
      );
      if (changed) {
        _notifyIfNotDisposed();
      }
      return resultFuture;
    }

    final opEpoch = _clearEpoch;
    _pendingDeferredOps++;
    var deferredCounted = true;
    void releaseDeferredCount() {
      if (deferredCounted) {
        deferredCounted = false;
        _pendingDeferredOps--;
      }
    }

    return _enqueueOperation<bool>(
      onFailure: () {
        releaseDeferredCount();
        return false;
      },
      onTimeout: () {
        releaseDeferredCount();
        return false;
      },
      operation: (isTimedOut) async {
        try {
          if (isTimedOut() || _isDisposed || opEpoch != _clearEpoch) {
            releaseDeferredCount();
            return false;
          }

          final loaded = await _ensureLoaded();
          if (!loaded ||
              isTimedOut() ||
              _isDisposed ||
              opEpoch != _clearEpoch) {
            releaseDeferredCount();
            return false;
          }
          if (!_hasUnpersistedChanges && _favoriteIds.contains(id)) {
            releaseDeferredCount();
            return true;
          }
          final changed = _favoriteIds.add(id);
          final seq = ++_mutationSeq;
          _hasUnpersistedChanges = true;
          final snapshot = _favoriteIds.toList()..sort();
          releaseDeferredCount();
          if (changed) {
            _notifyIfNotDisposed();
          }
          return await _writeSnapshot(snapshot, seq);
        } finally {
          releaseDeferredCount();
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
      final snapshot = _favoriteIds.toList()..sort();
      final resultFuture = _enqueueOperation<bool>(
        onFailure: () => false,
        operation: (_) => _writeSnapshot(snapshot, seq),
      );
      if (changed) {
        _notifyIfNotDisposed();
      }
      return resultFuture;
    }

    final opEpoch = _clearEpoch;
    _pendingDeferredOps++;
    var deferredCounted = true;
    void releaseDeferredCount() {
      if (deferredCounted) {
        deferredCounted = false;
        _pendingDeferredOps--;
      }
    }

    return _enqueueOperation<bool>(
      onFailure: () {
        releaseDeferredCount();
        return false;
      },
      onTimeout: () {
        releaseDeferredCount();
        return false;
      },
      operation: (isTimedOut) async {
        try {
          if (isTimedOut() || _isDisposed || opEpoch != _clearEpoch) {
            releaseDeferredCount();
            return false;
          }

          final loaded = await _ensureLoaded();
          if (!loaded ||
              isTimedOut() ||
              _isDisposed ||
              opEpoch != _clearEpoch) {
            releaseDeferredCount();
            return false;
          }
          if (!_hasUnpersistedChanges && !_favoriteIds.contains(id)) {
            releaseDeferredCount();
            return true;
          }
          final changed = _favoriteIds.remove(id);
          final seq = ++_mutationSeq;
          _hasUnpersistedChanges = true;
          final snapshot = _favoriteIds.toList()..sort();
          releaseDeferredCount();
          if (changed) {
            _notifyIfNotDisposed();
          }
          return await _writeSnapshot(snapshot, seq);
        } finally {
          releaseDeferredCount();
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

    final resultFuture = _enqueueOperation<bool>(
      onFailure: () => false,
      operation: (_) async {
        final pendingLoad = _loadFuture;
        if (pendingLoad != null && !_isLoaded) {
          await pendingLoad;
        }
        if (_isDisposed) return false;
        final prefs = await _prefsProvider();
        final ok = await prefs.remove(storageKey);
        if (!ok) {
          _hasUnpersistedChanges = true;
          debugPrint('SharedPreferences.remove returned false');
          return false;
        }
        final wasLoaded = _isLoaded;
        _isLoaded = true;
        _isLoading = false;
        _hasLoadError = false;
        _clearedBeforeLoad = false;
        _loadFuture = null;
        final activeCompleter = _activeLoadCompleter;
        if (activeCompleter != null && !activeCompleter.isCompleted) {
          activeCompleter.complete(true);
        }
        if (_mutationSeq == seq) {
          _hasUnpersistedChanges = false;
        }
        if (!wasLoaded) {
          _notifyIfNotDisposed();
        }
        return true;
      },
    );
    _notifyIfNotDisposed();
    return resultFuture;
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
    required T Function() onFailure,
    T Function()? onTimeout,
    required Future<T> Function(bool Function() isTimedOut) operation,
  }) {
    _pendingWrites++;
    final completer = Completer<T>();
    var timedOut = false;
    final timeoutTimer = Timer(_writeTimeout, () {
      if (!completer.isCompleted) {
        timedOut = true;
        _hasUnpersistedChanges = true;
        debugPrint('Timed out saving favorite displays');
        completer.complete((onTimeout ?? onFailure)());
      }
    });

    _writeQueue = _writeQueue.then((_) async {
      try {
        final opFuture = operation(() => timedOut);
        // Detach unhandled errors in case a wedged native write fails after timeout.
        opFuture.ignore();
        final result = await opFuture;
        if (!timedOut && !completer.isCompleted) {
          completer.complete(result);
        }
      } catch (error) {
        _hasUnpersistedChanges = true;
        debugPrint('Error saving favorite displays: $error');
        if (!timedOut && !completer.isCompleted) {
          completer.complete(onFailure());
        }
      } finally {
        timeoutTimer.cancel();
        _pendingWrites--;
      }
    });
    return completer.future;
  }
}
