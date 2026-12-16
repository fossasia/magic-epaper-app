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
  final Set<String> _dirtyIds = <String>{};
  bool _isLoaded = false;
  bool _clearedBeforeLoad = false;
  bool _hasUnpersistedChanges = false;
  int _clearEpoch = 0;
  int _mutationSeq = 0;
  int _pendingWrites = 0;
  Future<void>? _loadFuture;
  Future<void> _writeQueue = Future<void>.value();

  DisplayFavoritesProvider({
    Future<SharedPreferences> Function()? prefsProvider,
  }) : _prefsProvider = prefsProvider ?? SharedPreferences.getInstance;

  /// Returns an unmodifiable view of the stored favorite display IDs.
  Set<String> get favoriteIds => Set.unmodifiable(_favoriteIds);

  /// Whether initial loading from local storage has completed.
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

  /// Loads favorite display IDs from [SharedPreferences].
  ///
  /// Safely ignores missing, empty, or malformed stored data.
  Future<void> loadFavorites() {
    return _loadFuture ??= _performLoad();
  }

  Future<void> _performLoad() async {
    final startEpoch = _clearEpoch;
    try {
      final prefs = await _prefsProvider();
      final raw = prefs.get(storageKey);
      final loadedIds = _parseStoredIds(raw);

      final wasCleared = _clearedBeforeLoad || _clearEpoch != startEpoch;
      if (!wasCleared) {
        // Preserve any toggles made while async initialization was in flight.
        for (final id in loadedIds) {
          if (!_dirtyIds.contains(id)) {
            _favoriteIds.add(id);
          }
        }
        _favoriteIds.removeWhere(
          (id) => !loadedIds.contains(id) && !_dirtyIds.contains(id),
        );
      }
      _isLoaded = true;
      notifyListeners();
    } catch (error) {
      _isLoaded = true;
      debugPrint('Error loading favorite displays: $error');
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

  /// Toggles the favorite state of [display] and persists the updated set.
  ///
  /// Updates in-memory state optimistically, serializes storage writes, and
  /// returns both the new favorite state and whether persistence succeeded.
  Future<FavoriteToggleResult> toggleFavorite(DisplayDevice display) async {
    final id = idFor(display);
    final added = !_favoriteIds.contains(id);
    if (added) {
      _favoriteIds.add(id);
    } else {
      _favoriteIds.remove(id);
    }
    _dirtyIds.add(id);
    _mutationSeq++;
    _hasUnpersistedChanges = true;
    notifyListeners();

    final persisted = await _persistCurrentFavorites();
    return FavoriteToggleResult(isFavorite: added, persisted: persisted);
  }

  /// Adds [display] to favorites and persists the change.
  ///
  /// Retries persistence if an earlier write failed or is still pending, and
  /// coordinates with initial loading before treating the call as a no-op.
  Future<bool> addFavorite(DisplayDevice display) async {
    final id = idFor(display);
    if (_isLoaded &&
        !_hasUnpersistedChanges &&
        _pendingWrites == 0 &&
        _favoriteIds.contains(id)) {
      return true;
    }
    final changed = _favoriteIds.add(id);
    _dirtyIds.add(id);
    _mutationSeq++;
    _hasUnpersistedChanges = true;
    if (changed) {
      notifyListeners();
    }
    return _persistCurrentFavorites();
  }

  /// Removes [display] from favorites and persists the change.
  ///
  /// Coordinates with initial loading so a pre-load removal is not lost, and
  /// retries persistence if an earlier write failed or is still pending.
  Future<bool> removeFavorite(DisplayDevice display) async {
    final id = idFor(display);
    if (_isLoaded &&
        !_hasUnpersistedChanges &&
        _pendingWrites == 0 &&
        !_favoriteIds.contains(id)) {
      return true;
    }
    final changed = _favoriteIds.remove(id);
    _dirtyIds.add(id);
    _mutationSeq++;
    _hasUnpersistedChanges = true;
    if (changed) {
      notifyListeners();
    }
    return _persistCurrentFavorites();
  }

  /// Removes all saved favorite displays and clears persisted storage.
  ///
  /// Returns whether local storage was updated successfully.
  Future<bool> clearFavorites() {
    _clearEpoch++;
    if (!_isLoaded) {
      _clearedBeforeLoad = true;
    }
    _dirtyIds.clear();
    _favoriteIds = <String>{};
    _mutationSeq++;
    _hasUnpersistedChanges = true;
    notifyListeners();

    return _enqueueWrite(() async {
      final prefs = await _prefsProvider();
      if (_favoriteIds.isEmpty) {
        final ok = await prefs.remove(storageKey);
        if (!ok) {
          debugPrint('SharedPreferences.remove returned false');
        }
        return ok;
      }
      final sortedIds = _favoriteIds.toList()..sort();
      final ok = await prefs.setStringList(storageKey, sortedIds);
      if (!ok) {
        debugPrint('SharedPreferences.setStringList returned false');
      }
      return ok;
    });
  }

  Future<bool> _persistCurrentFavorites() {
    return _enqueueWrite(() async {
      final prefs = await _prefsProvider();
      final sortedIds = _favoriteIds.toList()..sort();
      final ok = await prefs.setStringList(storageKey, sortedIds);
      if (!ok) {
        debugPrint('SharedPreferences.setStringList returned false');
      }
      return ok;
    });
  }

  Future<bool> _enqueueWrite(Future<bool> Function() writeTask) {
    final targetSeq = _mutationSeq;
    _pendingWrites++;
    final completer = Completer<bool>();
    _writeQueue = _writeQueue.then((_) async {
      try {
        if (!_isLoaded) {
          await loadFavorites();
        }
        final ok = await writeTask();
        if (ok && _mutationSeq == targetSeq) {
          _hasUnpersistedChanges = false;
        } else if (!ok) {
          _hasUnpersistedChanges = true;
        }
        completer.complete(ok);
      } catch (error) {
        _hasUnpersistedChanges = true;
        debugPrint('Error saving favorite displays: $error');
        completer.complete(false);
      } finally {
        _pendingWrites--;
      }
    });
    return completer.future;
  }
}
