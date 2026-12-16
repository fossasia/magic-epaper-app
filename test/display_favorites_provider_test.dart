import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:magicepaperapp/provider/display_favorites_provider.dart';
import 'package:magicepaperapp/utils/epd/gdey037z03.dart';
import 'package:magicepaperapp/utils/epd/goodisplay_3color.dart';
import 'package:magicepaperapp/utils/epd/waveshare_displays.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ControllablePrefs implements SharedPreferences {
  final SharedPreferences _delegate;
  bool nextSetStringListResult = true;
  bool nextRemoveResult = true;
  Future<void> Function(List<String> value)? onSetStringList;
  Future<void> Function()? onRemove;

  _ControllablePrefs(this._delegate);

  @override
  Object? get(String key) => _delegate.get(key);

  @override
  List<String>? getStringList(String key) => _delegate.getStringList(key);

  @override
  Future<bool> setStringList(String key, List<String> value) async {
    if (onSetStringList != null) {
      await onSetStringList!(value);
    }
    if (!nextSetStringListResult) {
      return false;
    }
    return _delegate.setStringList(key, value);
  }

  @override
  Future<bool> remove(String key) async {
    if (onRemove != null) {
      await onRemove!();
    }
    if (!nextRemoveResult) {
      return false;
    }
    return _delegate.remove(key);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DisplayFavoritesProvider', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('starts empty when no saved favorites exist', () async {
      final provider = DisplayFavoritesProvider();
      await provider.loadFavorites();

      expect(provider.isLoaded, isTrue);
      expect(provider.favoriteIds, isEmpty);
      expect(provider.isFavorite(Gdey037z03()), isFalse);
    });

    test('adds and removes a display from favorites via toggleFavorite',
        () async {
      final provider = DisplayFavoritesProvider();
      await provider.loadFavorites();
      final display = Waveshare2in13();

      final addResult = await provider.toggleFavorite(display);
      expect(addResult.isFavorite, isTrue);
      expect(addResult.persisted, isTrue);
      expect(provider.isFavorite(display), isTrue);
      expect(
        provider.favoriteIds,
        contains(DisplayFavoritesProvider.idFor(display)),
      );

      final removeResult = await provider.toggleFavorite(display);
      expect(removeResult.isFavorite, isFalse);
      expect(removeResult.persisted, isTrue);
      expect(provider.isFavorite(display), isFalse);
      expect(provider.favoriteIds, isEmpty);
    });

    test('distinguishes displays from different brands sharing a modelId',
        () async {
      final provider = DisplayFavoritesProvider();
      await provider.loadFavorites();

      final fossasiaDisplay = Gdey037z03();
      final goodisplayDisplay = GDEY037Z03();

      expect(fossasiaDisplay.modelId, equals(goodisplayDisplay.modelId));
      expect(
        DisplayFavoritesProvider.idFor(fossasiaDisplay),
        isNot(equals(DisplayFavoritesProvider.idFor(goodisplayDisplay))),
      );

      final persisted = await provider.addFavorite(fossasiaDisplay);
      expect(persisted, isTrue);

      expect(provider.isFavorite(fossasiaDisplay), isTrue);
      expect(provider.isFavorite(goodisplayDisplay), isFalse);
    });

    test('persists favorites and restores them in a new provider instance',
        () async {
      final firstDisplay = Gdey037z03();
      final secondDisplay = Waveshare2in9();

      final firstProvider = DisplayFavoritesProvider();
      await firstProvider.loadFavorites();
      expect(await firstProvider.addFavorite(firstDisplay), isTrue);
      expect(await firstProvider.addFavorite(secondDisplay), isTrue);

      final restoredProvider = DisplayFavoritesProvider();
      await restoredProvider.loadFavorites();

      expect(restoredProvider.isFavorite(firstDisplay), isTrue);
      expect(restoredProvider.isFavorite(secondDisplay), isTrue);
      expect(restoredProvider.favoriteIds, hasLength(2));

      expect(await restoredProvider.removeFavorite(firstDisplay), isTrue);

      final afterRemovalProvider = DisplayFavoritesProvider();
      await afterRemovalProvider.loadFavorites();

      expect(afterRemovalProvider.isFavorite(firstDisplay), isFalse);
      expect(afterRemovalProvider.isFavorite(secondDisplay), isTrue);
    });

    test('restores pre-existing valid favorites from SharedPreferences',
        () async {
      final display = Waveshare1in54();
      SharedPreferences.setMockInitialValues({
        DisplayFavoritesProvider.storageKey: [
          DisplayFavoritesProvider.idFor(display),
        ],
      });

      final provider = DisplayFavoritesProvider();
      await provider.loadFavorites();

      expect(provider.isFavorite(display), isTrue);
      expect(provider.favoriteIds, hasLength(1));
    });

    test('handles empty, whitespace, and malformed stored data safely',
        () async {
      SharedPreferences.setMockInitialValues({
        DisplayFavoritesProvider.storageKey: 'corrupted-not-a-list',
      });

      final stringProvider = DisplayFavoritesProvider();
      await stringProvider.loadFavorites();
      expect(stringProvider.isLoaded, isTrue);
      expect(stringProvider.favoriteIds, isEmpty);

      SharedPreferences.setMockInitialValues({
        DisplayFavoritesProvider.storageKey: 42,
      });

      final intProvider = DisplayFavoritesProvider();
      await intProvider.loadFavorites();
      expect(intProvider.isLoaded, isTrue);
      expect(intProvider.favoriteIds, isEmpty);

      SharedPreferences.setMockInitialValues({
        DisplayFavoritesProvider.storageKey: ['', '   ', 'fossasia:GDEY037Z03'],
      });

      final mixedListProvider = DisplayFavoritesProvider();
      await mixedListProvider.loadFavorites();
      expect(mixedListProvider.favoriteIds, equals({'fossasia:GDEY037Z03'}));
    });

    test('reports persistence failure when SharedPreferences throws an error',
        () async {
      final provider = DisplayFavoritesProvider(
        prefsProvider: () => Future<SharedPreferences>.error(
          Exception('Storage unavailable'),
        ),
      );

      await provider.loadFavorites();
      expect(provider.isLoaded, isTrue);
      expect(provider.favoriteIds, isEmpty);

      final result = await provider.toggleFavorite(Gdey037z03());
      expect(result.isFavorite, isTrue);
      expect(result.persisted, isFalse);
      expect(provider.isFavorite(Gdey037z03()), isTrue);
    });

    test(
        'reports persistence failure when setStringList or remove returns false',
        () async {
      final realPrefs = await SharedPreferences.getInstance();
      final controllable = _ControllablePrefs(realPrefs);
      final provider = DisplayFavoritesProvider(
        prefsProvider: () async => controllable,
      );
      await provider.loadFavorites();

      controllable.nextSetStringListResult = false;
      final toggleResult = await provider.toggleFavorite(Gdey037z03());
      expect(toggleResult.isFavorite, isTrue);
      expect(toggleResult.persisted, isFalse);
      expect(provider.isFavorite(Gdey037z03()), isTrue);

      controllable.nextSetStringListResult = true;
      expect(await provider.addFavorite(Waveshare2in13()), isTrue);

      controllable.nextRemoveResult = false;
      final clearResult = await provider.clearFavorites();
      expect(clearResult, isFalse);
      expect(provider.favoriteIds, isEmpty);
    });

    test(
        'serializes concurrent writes so an earlier slow write cannot overwrite newer state',
        () async {
      final realPrefs = await SharedPreferences.getInstance();
      final controllable = _ControllablePrefs(realPrefs);
      final firstWriteGate = Completer<void>();
      var writeCalls = 0;

      controllable.onSetStringList = (_) async {
        writeCalls++;
        if (writeCalls == 1) {
          await firstWriteGate.future;
        }
      };

      final provider = DisplayFavoritesProvider(
        prefsProvider: () async => controllable,
      );
      await provider.loadFavorites();

      final firstDisplay = Gdey037z03();
      final secondDisplay = Waveshare2in13();

      // Start first write (blocked on firstWriteGate), then immediately toggle
      // another favorite and remove the first before the first write completes.
      final firstFuture = provider.toggleFavorite(firstDisplay);
      final secondFuture = provider.toggleFavorite(secondDisplay);
      final thirdFuture = provider.toggleFavorite(firstDisplay);

      // Allow the serialized queue to proceed once all operations are queued.
      firstWriteGate.complete();
      final results = await Future.wait([
        firstFuture,
        secondFuture,
        thirdFuture,
      ]);

      expect(results.every((r) => r.persisted), isTrue);
      expect(provider.isFavorite(firstDisplay), isFalse);
      expect(provider.isFavorite(secondDisplay), isTrue);

      final reloaded = DisplayFavoritesProvider();
      await reloaded.loadFavorites();
      expect(reloaded.isFavorite(firstDisplay), isFalse);
      expect(reloaded.isFavorite(secondDisplay), isTrue);
    });

    test('preserves a toggle performed while initial load is still in flight',
        () async {
      final saved = Gdey037z03();
      final toggledWhileLoading = Waveshare2in13();

      SharedPreferences.setMockInitialValues({
        DisplayFavoritesProvider.storageKey: [
          DisplayFavoritesProvider.idFor(saved),
        ],
      });

      final provider = DisplayFavoritesProvider();
      final loadFuture = provider.loadFavorites();
      final result = await provider.toggleFavorite(toggledWhileLoading);
      await loadFuture;

      expect(result.isFavorite, isTrue);
      expect(result.persisted, isTrue);
      expect(provider.isFavorite(saved), isTrue);
      expect(provider.isFavorite(toggledWhileLoading), isTrue);
    });

    test(
        'clearFavorites while loadFavorites is pending does not restore stale data',
        () async {
      final saved = Gdey037z03();
      SharedPreferences.setMockInitialValues({
        DisplayFavoritesProvider.storageKey: [
          DisplayFavoritesProvider.idFor(saved),
        ],
      });

      final loadGate = Completer<SharedPreferences>();
      final realPrefs = await SharedPreferences.getInstance();
      var callCount = 0;

      final provider = DisplayFavoritesProvider(
        prefsProvider: () {
          callCount++;
          if (callCount == 1) {
            return loadGate.future;
          }
          return Future<SharedPreferences>.value(realPrefs);
        },
      );

      final loadFuture = provider.loadFavorites();
      final clearFuture = provider.clearFavorites();

      loadGate.complete(realPrefs);
      await loadFuture;
      final cleared = await clearFuture;

      expect(cleared, isTrue);
      expect(provider.favoriteIds, isEmpty);

      final subsequentProvider = DisplayFavoritesProvider();
      await subsequentProvider.loadFavorites();
      expect(subsequentProvider.favoriteIds, isEmpty);
    });

    test(
        'clearFavorites followed by toggle while loadFavorites is pending keeps only the new toggle',
        () async {
      final staleSaved = Gdey037z03();
      final newlyToggled = Waveshare2in13();
      SharedPreferences.setMockInitialValues({
        DisplayFavoritesProvider.storageKey: [
          DisplayFavoritesProvider.idFor(staleSaved),
        ],
      });

      final loadGate = Completer<SharedPreferences>();
      final realPrefs = await SharedPreferences.getInstance();
      var callCount = 0;

      final provider = DisplayFavoritesProvider(
        prefsProvider: () {
          callCount++;
          if (callCount == 1) {
            return loadGate.future;
          }
          return Future<SharedPreferences>.value(realPrefs);
        },
      );

      final loadFuture = provider.loadFavorites();
      final clearFuture = provider.clearFavorites();
      final toggleFuture = provider.toggleFavorite(newlyToggled);

      loadGate.complete(realPrefs);
      await loadFuture;
      expect(await clearFuture, isTrue);
      final toggleResult = await toggleFuture;
      expect(toggleResult.isFavorite, isTrue);
      expect(toggleResult.persisted, isTrue);

      expect(provider.isFavorite(staleSaved), isFalse);
      expect(provider.isFavorite(newlyToggled), isTrue);

      final subsequentProvider = DisplayFavoritesProvider();
      await subsequentProvider.loadFavorites();
      expect(subsequentProvider.isFavorite(staleSaved), isFalse);
      expect(subsequentProvider.isFavorite(newlyToggled), isTrue);
      expect(subsequentProvider.favoriteIds, hasLength(1));
    });

    test(
        'toggle followed by clearFavorites while loadFavorites is pending leaves storage cleared',
        () async {
      final staleSaved = Gdey037z03();
      final toggledBeforeClear = Waveshare2in13();
      SharedPreferences.setMockInitialValues({
        DisplayFavoritesProvider.storageKey: [
          DisplayFavoritesProvider.idFor(staleSaved),
        ],
      });

      final loadGate = Completer<SharedPreferences>();
      final realPrefs = await SharedPreferences.getInstance();
      var callCount = 0;

      final provider = DisplayFavoritesProvider(
        prefsProvider: () {
          callCount++;
          if (callCount == 1) {
            return loadGate.future;
          }
          return Future<SharedPreferences>.value(realPrefs);
        },
      );

      final loadFuture = provider.loadFavorites();
      final toggleFuture = provider.toggleFavorite(toggledBeforeClear);
      final clearFuture = provider.clearFavorites();

      loadGate.complete(realPrefs);
      await loadFuture;
      await toggleFuture;
      expect(await clearFuture, isTrue);

      expect(provider.favoriteIds, isEmpty);

      final subsequentProvider = DisplayFavoritesProvider();
      await subsequentProvider.loadFavorites();
      expect(subsequentProvider.favoriteIds, isEmpty);
    });

    test('clearFavorites removes all favorites from memory and storage',
        () async {
      final provider = DisplayFavoritesProvider();
      await provider.loadFavorites();
      await provider.addFavorite(Gdey037z03());
      expect(provider.favoriteIds, isNotEmpty);

      expect(await provider.clearFavorites(), isTrue);
      expect(provider.favoriteIds, isEmpty);

      final reloaded = DisplayFavoritesProvider();
      await reloaded.loadFavorites();
      expect(reloaded.favoriteIds, isEmpty);
    });

    test(
        'removeFavorite before explicit loadFavorites removes seeded favorite and preserves others',
        () async {
      final toRemove = Gdey037z03();
      final toKeep = Waveshare2in13();
      SharedPreferences.setMockInitialValues({
        DisplayFavoritesProvider.storageKey: [
          DisplayFavoritesProvider.idFor(toRemove),
          DisplayFavoritesProvider.idFor(toKeep),
        ],
      });

      final provider = DisplayFavoritesProvider();
      expect(await provider.removeFavorite(toRemove), isTrue);
      await provider.loadFavorites();

      expect(provider.isFavorite(toRemove), isFalse);
      expect(provider.isFavorite(toKeep), isTrue);

      final reloaded = DisplayFavoritesProvider();
      await reloaded.loadFavorites();
      expect(reloaded.isFavorite(toRemove), isFalse);
      expect(reloaded.isFavorite(toKeep), isTrue);
    });

    test('retries addFavorite persistence after an initial failure', () async {
      final realPrefs = await SharedPreferences.getInstance();
      final controllable = _ControllablePrefs(realPrefs);
      final provider = DisplayFavoritesProvider(
        prefsProvider: () async => controllable,
      );
      await provider.loadFavorites();

      final display = Gdey037z03();
      controllable.nextSetStringListResult = false;
      expect(await provider.addFavorite(display), isFalse);
      expect(provider.isFavorite(display), isTrue);

      controllable.nextSetStringListResult = true;
      expect(await provider.addFavorite(display), isTrue);
      expect(provider.isFavorite(display), isTrue);

      final reloaded = DisplayFavoritesProvider();
      await reloaded.loadFavorites();
      expect(reloaded.isFavorite(display), isTrue);
    });

    test('retries removeFavorite persistence after an initial failure',
        () async {
      final display = Waveshare2in13();
      SharedPreferences.setMockInitialValues({
        DisplayFavoritesProvider.storageKey: [
          DisplayFavoritesProvider.idFor(display),
        ],
      });

      final realPrefs = await SharedPreferences.getInstance();
      final controllable = _ControllablePrefs(realPrefs);
      final provider = DisplayFavoritesProvider(
        prefsProvider: () async => controllable,
      );
      await provider.loadFavorites();
      expect(provider.isFavorite(display), isTrue);

      controllable.nextSetStringListResult = false;
      expect(await provider.removeFavorite(display), isFalse);
      expect(provider.isFavorite(display), isFalse);

      controllable.nextSetStringListResult = true;
      expect(await provider.removeFavorite(display), isTrue);
      expect(provider.isFavorite(display), isFalse);

      final reloaded = DisplayFavoritesProvider();
      await reloaded.loadFavorites();
      expect(reloaded.isFavorite(display), isFalse);
    });
  });
}
