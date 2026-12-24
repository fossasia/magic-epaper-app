import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:magicepaperapp/provider/display_favorites_provider.dart';
import 'package:magicepaperapp/utils/epd/gdey037z03.dart';
import 'package:magicepaperapp/utils/epd/gdey037z03bw.dart';
import 'package:magicepaperapp/utils/epd/goodisplay_3color.dart';
import 'package:magicepaperapp/utils/epd/waveshare_displays.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ControllablePrefs implements SharedPreferences {
  final SharedPreferences _delegate;
  bool nextSetStringListResult = true;
  bool nextRemoveResult = true;
  Future<void> Function(List<String> value)? onSetStringList;
  Future<bool?> Function(int callIndex, List<String> value)?
      onSetStringListIndexed;
  void Function(int callIndex)? onAfterSetStringListIndexed;
  Future<void> Function()? onRemove;
  int _setStringListCallCount = 0;

  _ControllablePrefs(this._delegate);

  @override
  Object? get(String key) => _delegate.get(key);

  @override
  List<String>? getStringList(String key) => _delegate.getStringList(key);

  @override
  Future<bool> setStringList(String key, List<String> value) async {
    final callIndex = ++_setStringListCallCount;
    if (onSetStringListIndexed != null) {
      final overrideResult = await onSetStringListIndexed!(callIndex, value);
      if (overrideResult == false) {
        onAfterSetStringListIndexed?.call(callIndex);
        return false;
      }
      if (overrideResult == true) {
        final result = await _delegate.setStringList(key, value);
        onAfterSetStringListIndexed?.call(callIndex);
        return result;
      }
    }
    if (onSetStringList != null) {
      await onSetStringList!(value);
    }
    if (!nextSetStringListResult) {
      return false;
    }
    final result = await _delegate.setStringList(key, value);
    onAfterSetStringListIndexed?.call(callIndex);
    return result;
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

    test(
        'does not decide toggle from empty set or mark loaded when initial read fails',
        () async {
      final provider = DisplayFavoritesProvider(
        prefsProvider: () => Future<SharedPreferences>.error(
          Exception('Storage unavailable'),
        ),
      );

      await provider.loadFavorites();
      expect(provider.isLoaded, isFalse);
      expect(provider.favoriteIds, isEmpty);

      final result = await provider.toggleFavorite(Gdey037z03());
      expect(result.isFavorite, isFalse);
      expect(result.persisted, isFalse);
      expect(provider.isFavorite(Gdey037z03()), isFalse);
      expect(await provider.addFavorite(Gdey037z03()), isFalse);
      expect(await provider.removeFavorite(Gdey037z03()), isFalse);
    });

    test(
        'retries failed initial load on later operation and preserves original stored favorites',
        () async {
      final existing = Gdey037z03();
      final addedLater = Waveshare2in13();
      SharedPreferences.setMockInitialValues({
        DisplayFavoritesProvider.storageKey: [
          DisplayFavoritesProvider.idFor(existing),
        ],
      });

      final realPrefs = await SharedPreferences.getInstance();
      var shouldFailRead = true;

      final provider = DisplayFavoritesProvider(
        prefsProvider: () async {
          if (shouldFailRead) {
            throw Exception('Transient read error');
          }
          return realPrefs;
        },
      );

      await provider.loadFavorites();
      expect(provider.isLoaded, isFalse);

      // While reads still fail, addFavorite refuses to overwrite stored favorites.
      expect(await provider.addFavorite(addedLater), isFalse);
      expect(provider.isLoaded, isFalse);
      expect(
        realPrefs.getStringList(DisplayFavoritesProvider.storageKey),
        equals([DisplayFavoritesProvider.idFor(existing)]),
      );

      // Once storage recovers, retrying retries loading and preserves existing.
      shouldFailRead = false;
      expect(await provider.addFavorite(addedLater), isTrue);
      expect(provider.isLoaded, isTrue);
      expect(provider.isFavorite(existing), isTrue);
      expect(provider.isFavorite(addedLater), isTrue);

      final reloaded = DisplayFavoritesProvider();
      await reloaded.loadFavorites();
      expect(reloaded.isFavorite(existing), isTrue);
      expect(reloaded.isFavorite(addedLater), isTrue);
      expect(reloaded.favoriteIds, hasLength(2));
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
        'serializes concurrent writes and never allows overlapping writes while first is blocked',
        () async {
      final realPrefs = await SharedPreferences.getInstance();
      final controllable = _ControllablePrefs(realPrefs);
      final firstWriteStarted = Completer<void>();
      final firstWriteGate = Completer<void>();
      final recordedPayloads = <List<String>>[];
      var writeCalls = 0;

      controllable.onSetStringList = (value) async {
        writeCalls++;
        recordedPayloads.add(List<String>.from(value));
        if (writeCalls == 1) {
          firstWriteStarted.complete();
          await firstWriteGate.future;
        }
      };

      final provider = DisplayFavoritesProvider(
        prefsProvider: () async => controllable,
      );
      await provider.loadFavorites();

      final firstDisplay = Gdey037z03();
      final secondDisplay = Waveshare2in13();

      // Start the first write and confirm it is actively blocked inside storage.
      final firstFuture = provider.toggleFavorite(firstDisplay);
      await firstWriteStarted.future;
      expect(writeCalls, equals(1));

      // Issue subsequent mutations while write #1 is still blocked.
      final secondFuture = provider.toggleFavorite(secondDisplay);
      final thirdFuture = provider.toggleFavorite(firstDisplay);
      await Future<void>.delayed(Duration.zero);

      // Serialization prevents later writes from entering until write #1 exits.
      expect(writeCalls, equals(1));

      // Release write #1 and wait for all queued writes to complete.
      firstWriteGate.complete();
      final results = await Future.wait([
        firstFuture,
        secondFuture,
        thirdFuture,
      ]);

      expect(writeCalls, equals(3));
      expect(results[0].isFavorite, isTrue);
      expect(results[0].persisted, isTrue);
      expect(results[1].isFavorite, isTrue);
      expect(results[1].persisted, isTrue);
      expect(results[2].isFavorite, isFalse);
      expect(results[2].persisted, isTrue);
      expect(
        recordedPayloads,
        equals([
          [DisplayFavoritesProvider.idFor(firstDisplay)],
          [
            DisplayFavoritesProvider.idFor(firstDisplay),
            DisplayFavoritesProvider.idFor(secondDisplay),
          ],
          [DisplayFavoritesProvider.idFor(secondDisplay)],
        ]),
      );

      final reloaded = DisplayFavoritesProvider();
      await reloaded.loadFavorites();
      expect(reloaded.isFavorite(firstDisplay), isFalse);
      expect(reloaded.isFavorite(secondDisplay), isTrue);
    });

    test(
        'reports accurate per-operation results for rapid add/remove on the same display',
        () async {
      final realPrefs = await SharedPreferences.getInstance();
      final controllable = _ControllablePrefs(realPrefs);
      final firstWriteStarted = Completer<void>();
      final firstWriteGate = Completer<void>();
      final secondWriteStarted = Completer<void>();
      final secondWriteGate = Completer<void>();
      final recordedPayloads = <List<String>>[];

      controllable.onSetStringListIndexed = (callIndex, value) async {
        recordedPayloads.add(List<String>.from(value));
        if (callIndex == 1) {
          firstWriteStarted.complete();
          await firstWriteGate.future;
          return false;
        }
        if (callIndex == 2) {
          secondWriteStarted.complete();
          await secondWriteGate.future;
          return true;
        }
        return null;
      };

      final provider = DisplayFavoritesProvider(
        prefsProvider: () async => controllable,
      );
      await provider.loadFavorites();

      final target = Gdey037z03();

      // Rapid add then remove on the same display while write #1 is blocked.
      final addFuture = provider.toggleFavorite(target);
      await firstWriteStarted.future;
      final removeFuture = provider.toggleFavorite(target);

      // Release write #1 (fails) and wait for write #2 independently.
      firstWriteGate.complete();
      final addResult = await addFuture;
      await secondWriteStarted.future;
      secondWriteGate.complete();
      final removeResult = await removeFuture;

      expect(addResult.isFavorite, isTrue);
      expect(addResult.persisted, isFalse);
      expect(removeResult.isFavorite, isFalse);
      expect(removeResult.persisted, isTrue);
      expect(provider.isFavorite(target), isFalse);
      expect(
        recordedPayloads,
        equals([
          [DisplayFavoritesProvider.idFor(target)],
          <String>[],
        ]),
      );

      final reloaded = DisplayFavoritesProvider();
      await reloaded.loadFavorites();
      expect(reloaded.isFavorite(target), isFalse);
    });

    test(
        'preserves FIFO order when toggleFavorite(B) runs right as loadFavorites finishes before queued toggleFavorite(A) drains',
        () async {
      final displayA = Gdey037z03();
      final displayB = Waveshare2in13();

      final loadGate = Completer<SharedPreferences>();
      final realPrefs = await SharedPreferences.getInstance();
      final controllable = _ControllablePrefs(realPrefs);
      final recordedPayloads = <List<String>>[];
      controllable.onSetStringList = (value) async {
        recordedPayloads.add(List<String>.from(value));
      };

      var callCount = 0;
      final provider = DisplayFavoritesProvider(
        prefsProvider: () {
          callCount++;
          if (callCount == 1) {
            return loadGate.future;
          }
          return Future<SharedPreferences>.value(controllable);
        },
      );

      final loadFuture = provider.loadFavorites();
      final firstToggle = provider.toggleFavorite(displayA);

      // Issue toggleFavorite(B) inside the one-shot notification where isLoaded
      // first flips to true, before deferred toggleFavorite(A) can drain.
      late final Future<FavoriteToggleResult> secondToggle;
      var triggeredSecond = false;
      void onLoadedNotify() {
        if (!triggeredSecond && provider.isLoaded) {
          triggeredSecond = true;
          provider.removeListener(onLoadedNotify);
          secondToggle = provider.toggleFavorite(displayB);
        }
      }

      provider.addListener(onLoadedNotify);
      loadGate.complete(controllable);
      await loadFuture;
      expect(triggeredSecond, isTrue);

      final results = await Future.wait([firstToggle, secondToggle]);

      expect(results[0].isFavorite, isTrue);
      expect(results[0].persisted, isTrue);
      expect(results[1].isFavorite, isTrue);
      expect(results[1].persisted, isTrue);

      final expectedIds = [
        DisplayFavoritesProvider.idFor(displayA),
        DisplayFavoritesProvider.idFor(displayB),
      ]..sort();

      expect(
        recordedPayloads,
        equals([
          [DisplayFavoritesProvider.idFor(displayA)],
          expectedIds,
        ]),
      );
      expect(provider.isFavorite(displayA), isTrue);
      expect(provider.isFavorite(displayB), isTrue);

      final reloaded = DisplayFavoritesProvider();
      await reloaded.loadFavorites();
      expect(reloaded.isFavorite(displayA), isTrue);
      expect(reloaded.isFavorite(displayB), isTrue);
      expect(reloaded.favoriteIds, hasLength(2));
    });

    test(
        'toggles an already-saved favorite before initial loading completes and preserves order',
        () async {
      final saved = Gdey037z03();
      final second = Waveshare2in13();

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
      // Issue ordered toggles before loadFavorites() resolves.
      final firstToggle = provider.toggleFavorite(saved);
      final secondToggle = provider.toggleFavorite(second);
      final thirdToggle = provider.toggleFavorite(saved);

      loadGate.complete(realPrefs);
      await loadFuture;
      final results = await Future.wait([
        firstToggle,
        secondToggle,
        thirdToggle,
      ]);

      expect(results[0].isFavorite, isFalse);
      expect(results[0].persisted, isTrue);
      expect(results[1].isFavorite, isTrue);
      expect(results[1].persisted, isTrue);
      expect(results[2].isFavorite, isTrue);
      expect(results[2].persisted, isTrue);
      expect(provider.isFavorite(saved), isTrue);
      expect(provider.isFavorite(second), isTrue);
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

    test('disposing provider while loadFavorites is pending does not throw',
        () async {
      final loadGate = Completer<SharedPreferences>();
      final realPrefs = await SharedPreferences.getInstance();

      final provider = DisplayFavoritesProvider(
        prefsProvider: () => loadGate.future,
      );

      final loadFuture = provider.loadFavorites();
      provider.dispose();

      loadGate.complete(realPrefs);
      await expectLater(loadFuture, completes);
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
        'clearFavorites succeeds after a failed initial load and prevents old favorites from returning',
        () async {
      final existing = Gdey037z03();
      SharedPreferences.setMockInitialValues({
        DisplayFavoritesProvider.storageKey: [
          DisplayFavoritesProvider.idFor(existing),
        ],
      });

      final realPrefs = await SharedPreferences.getInstance();
      var shouldFailRead = true;

      final provider = DisplayFavoritesProvider(
        prefsProvider: () async {
          if (shouldFailRead) {
            throw Exception('Initial read failed');
          }
          return realPrefs;
        },
      );

      await provider.loadFavorites();
      expect(provider.isLoaded, isFalse);

      shouldFailRead = false;
      expect(await provider.clearFavorites(), isTrue);
      expect(provider.isLoaded, isTrue);
      expect(provider.favoriteIds, isEmpty);
      expect(realPrefs.get(DisplayFavoritesProvider.storageKey), isNull);

      final reloaded = DisplayFavoritesProvider();
      await reloaded.loadFavorites();
      expect(reloaded.isLoaded, isTrue);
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

    test(
        'remains retryable when prefsProvider throws synchronously on initial load',
        () async {
      final saved = Gdey037z03();
      SharedPreferences.setMockInitialValues({
        DisplayFavoritesProvider.storageKey: [
          DisplayFavoritesProvider.idFor(saved),
        ],
      });

      final realPrefs = await SharedPreferences.getInstance();
      var callCount = 0;
      final provider = DisplayFavoritesProvider(
        prefsProvider: () {
          callCount++;
          if (callCount == 1) {
            throw StateError('Synchronous storage error');
          }
          return Future<SharedPreferences>.value(realPrefs);
        },
      );

      final firstAttempt = await provider.loadFavorites();
      expect(firstAttempt, isFalse);
      expect(provider.isLoaded, isFalse);
      expect(provider.hasLoadError, isTrue);
      expect(callCount, 1);

      final secondAttempt = await provider.loadFavorites();
      expect(secondAttempt, isTrue);
      expect(provider.isLoaded, isTrue);
      expect(provider.hasLoadError, isFalse);
      expect(callCount, 2);
      expect(provider.isFavorite(saved), isTrue);
    });

    test(
        'reserves clearFavorites write order before notifying listener that calls addFavorite(B)',
        () async {
      final saved = Gdey037z03();
      final addedInListener = Waveshare2in13();
      SharedPreferences.setMockInitialValues({
        DisplayFavoritesProvider.storageKey: [
          DisplayFavoritesProvider.idFor(saved),
        ],
      });

      final realPrefs = await SharedPreferences.getInstance();
      final provider = DisplayFavoritesProvider();
      await provider.loadFavorites();

      Future<bool>? listenerAddFuture;
      void listener() {
        if (listenerAddFuture == null && provider.favoriteIds.isEmpty) {
          provider.removeListener(listener);
          listenerAddFuture = provider.addFavorite(addedInListener);
        }
      }

      provider.addListener(listener);
      final cleared = await provider.clearFavorites();
      expect(cleared, isTrue);
      expect(await listenerAddFuture!, isTrue);

      expect(provider.isFavorite(saved), isFalse);
      expect(provider.isFavorite(addedInListener), isTrue);
      expect(await provider.addFavorite(addedInListener), isTrue);

      await realPrefs.reload();
      final reloaded = DisplayFavoritesProvider();
      await reloaded.loadFavorites();
      expect(reloaded.isFavorite(saved), isFalse);
      expect(reloaded.isFavorite(addedInListener), isTrue);
    });

    test(
        'reserves toggleFavorite write order before notifying listener that calls another mutation',
        () async {
      final displayA = Gdey037z03();
      final displayB = Waveshare2in13();
      final realPrefs = await SharedPreferences.getInstance();
      final controllable = _ControllablePrefs(realPrefs);
      final recordedPayloads = <List<String>>[];
      controllable.onSetStringList = (value) async {
        recordedPayloads.add(List<String>.from(value));
      };

      final provider = DisplayFavoritesProvider(
        prefsProvider: () async => controllable,
      );
      await provider.loadFavorites();

      Future<FavoriteToggleResult>? listenerToggleFuture;
      void listener() {
        if (listenerToggleFuture == null && provider.isFavorite(displayA)) {
          provider.removeListener(listener);
          listenerToggleFuture = provider.toggleFavorite(displayB);
        }
      }

      provider.addListener(listener);
      final firstResult = await provider.toggleFavorite(displayA);
      final secondResult = await listenerToggleFuture!;

      expect(firstResult.isFavorite, isTrue);
      expect(firstResult.persisted, isTrue);
      expect(secondResult.isFavorite, isTrue);
      expect(secondResult.persisted, isTrue);

      final expectedBoth = [
        DisplayFavoritesProvider.idFor(displayA),
        DisplayFavoritesProvider.idFor(displayB),
      ]..sort();
      expect(
        recordedPayloads,
        equals([
          [DisplayFavoritesProvider.idFor(displayA)],
          expectedBoth,
        ]),
      );

      await realPrefs.reload();
      final reloaded = DisplayFavoritesProvider();
      await reloaded.loadFavorites();
      expect(reloaded.favoriteIds, equals(expectedBoth.toSet()));
    });

    test(
        'notifies listeners when clearFavorites transitions isLoaded from false to true after failed load',
        () async {
      final realPrefs = await SharedPreferences.getInstance();
      var shouldFailRead = true;
      final provider = DisplayFavoritesProvider(
        prefsProvider: () async {
          if (shouldFailRead) {
            throw Exception('Initial read failed');
          }
          return realPrefs;
        },
      );

      expect(await provider.loadFavorites(), isFalse);
      expect(provider.isLoaded, isFalse);

      final notifiedStates = <List<bool>>[];
      provider.addListener(() {
        notifiedStates.add([provider.isLoaded, provider.hasLoadError]);
      });

      shouldFailRead = false;
      expect(await provider.clearFavorites(), isTrue);
      expect(
        notifiedStates,
        equals([
          [false, true],
          [true, false],
        ]),
      );

      // Subsequent clear when already loaded emits only the immediate clear notify.
      notifiedStates.clear();
      expect(await provider.clearFavorites(), isTrue);
      expect(
        notifiedStates,
        equals([
          [true, false],
        ]),
      );
    });

    test(
        'times out hung initial load without hanging caller, recovers on retry, and ignores stale completion',
        () async {
      final stale = Gdey037z03();
      final fresh = Waveshare2in13();

      final hungCompleter = Completer<SharedPreferences>();
      SharedPreferences.setMockInitialValues({
        DisplayFavoritesProvider.storageKey: [
          DisplayFavoritesProvider.idFor(fresh),
        ],
      });
      final freshPrefs = await SharedPreferences.getInstance();

      var callCount = 0;
      final provider = DisplayFavoritesProvider(
        loadTimeout: const Duration(milliseconds: 30),
        prefsProvider: () {
          callCount++;
          if (callCount == 1) {
            return hungCompleter.future;
          }
          return Future<SharedPreferences>.value(freshPrefs);
        },
      );

      expect(await provider.loadFavorites(), isFalse);
      expect(provider.isLoaded, isFalse);
      expect(provider.isLoading, isFalse);
      expect(provider.hasLoadError, isTrue);

      // Retry succeeds once storage recovers.
      expect(await provider.loadFavorites(), isTrue);
      expect(provider.isLoaded, isTrue);
      expect(provider.hasLoadError, isFalse);
      expect(provider.isFavorite(fresh), isTrue);

      // Late completion of the timed-out load attempt does not overwrite state.
      SharedPreferences.setMockInitialValues({
        DisplayFavoritesProvider.storageKey: [
          DisplayFavoritesProvider.idFor(stale),
        ],
      });
      final stalePrefs = await SharedPreferences.getInstance();
      hungCompleter.complete(stalePrefs);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(provider.isFavorite(stale), isFalse);
      expect(provider.isFavorite(fresh), isTrue);
    });

    test(
        'times out hung write without overlapping writes, then preserves newer snapshot once unblocked',
        () async {
      final displayA = Gdey037z03();
      final displayB = Waveshare2in13();
      final realPrefs = await SharedPreferences.getInstance();
      final controllable = _ControllablePrefs(realPrefs);
      final firstWriteStarted = Completer<void>();
      final firstWriteGate = Completer<void>();
      final secondWriteDone = Completer<void>();
      final recordedPayloads = <List<String>>[];

      controllable.onSetStringListIndexed = (callIndex, value) async {
        if (callIndex == 1) {
          firstWriteStarted.complete();
          await firstWriteGate.future;
        }
        recordedPayloads.add(List<String>.from(value));
        return true;
      };
      controllable.onAfterSetStringListIndexed = (callIndex) {
        if (callIndex == 2 && !secondWriteDone.isCompleted) {
          secondWriteDone.complete();
        }
      };

      final provider = DisplayFavoritesProvider(
        writeTimeout: const Duration(milliseconds: 30),
        prefsProvider: () async => controllable,
      );
      await provider.loadFavorites();

      final op1Future = provider.toggleFavorite(displayA);
      await firstWriteStarted.future;
      final op2Future = provider.toggleFavorite(displayB);

      // Both callers fail within the timeout instead of hanging, while write #2
      // waits behind wedged write #1 rather than overlapping.
      final op1Result = await op1Future;
      final op2Result = await op2Future;
      expect(op1Result.isFavorite, isTrue);
      expect(op1Result.persisted, isFalse);
      expect(op2Result.isFavorite, isTrue);
      expect(op2Result.persisted, isFalse);
      expect(recordedPayloads, isEmpty);

      // Unblocking the stalled native write drains the queue in FIFO order so
      // the newer [displayA, displayB] snapshot overwrites [displayA].
      firstWriteGate.complete();
      await secondWriteDone.future;
      await Future<void>.delayed(Duration.zero);

      final expectedBoth = [
        DisplayFavoritesProvider.idFor(displayA),
        DisplayFavoritesProvider.idFor(displayB),
      ]..sort();
      expect(
        recordedPayloads,
        equals([
          [DisplayFavoritesProvider.idFor(displayA)],
          expectedBoth,
        ]),
      );

      // Subsequent addFavorite(displayB) now recognizes the clean persisted state.
      expect(await provider.addFavorite(displayB), isTrue);
      expect(recordedPayloads, hasLength(2));

      await realPrefs.reload();
      final reloaded = DisplayFavoritesProvider();
      await reloaded.loadFavorites();
      expect(reloaded.favoriteIds, equals(expectedBoth.toSet()));
    });

    test(
        'aborts deferred toggleFavorite/addFavorite/removeFavorite after write timeout without mutating state when load later completes',
        () async {
      final initiallySaved = Gdey037z03();
      final target = Waveshare2in13();

      // 1. Timed-out deferred toggleFavorite: not added on late load completion.
      SharedPreferences.setMockInitialValues({
        DisplayFavoritesProvider.storageKey: [
          DisplayFavoritesProvider.idFor(initiallySaved),
        ],
      });
      var loadGate = Completer<SharedPreferences>();
      var prefs = await SharedPreferences.getInstance();
      var writeCalls = 0;

      var provider = DisplayFavoritesProvider(
        loadTimeout: const Duration(milliseconds: 200),
        writeTimeout: const Duration(milliseconds: 30),
        prefsProvider: () async {
          final p = await loadGate.future;
          final controllable = _ControllablePrefs(p);
          controllable.onSetStringList = (_) async {
            writeCalls++;
          };
          return controllable;
        },
      );
      final toggleLoadFuture = provider.loadFavorites();
      final timedOutToggle = await provider.toggleFavorite(target);
      expect(timedOutToggle.isFavorite, isFalse);
      expect(timedOutToggle.persisted, isFalse);

      loadGate.complete(prefs);
      await toggleLoadFuture;
      await Future<void>.delayed(Duration.zero);

      expect(provider.isLoaded, isTrue);
      expect(provider.pendingDeferredOpsCount, 0);
      expect(provider.isFavorite(initiallySaved), isTrue);
      expect(provider.isFavorite(target), isFalse);
      expect(writeCalls, 0);

      // Normal deferred operation completing before timeout still works.
      final freshProvider = DisplayFavoritesProvider(
        loadTimeout: const Duration(milliseconds: 200),
        writeTimeout: const Duration(milliseconds: 200),
        prefsProvider: () async => prefs,
      );
      freshProvider.loadFavorites();
      final okToggle = await freshProvider.toggleFavorite(target);
      expect(okToggle.isFavorite, isTrue);
      expect(okToggle.persisted, isTrue);
      expect(freshProvider.pendingDeferredOpsCount, 0);

      // 2. Timed-out deferred addFavorite: does not add on late load completion.
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      loadGate = Completer<SharedPreferences>();
      writeCalls = 0;
      provider = DisplayFavoritesProvider(
        loadTimeout: const Duration(milliseconds: 200),
        writeTimeout: const Duration(milliseconds: 30),
        prefsProvider: () async {
          final p = await loadGate.future;
          final controllable = _ControllablePrefs(p);
          controllable.onSetStringList = (_) async {
            writeCalls++;
          };
          return controllable;
        },
      );
      final addLoadFuture = provider.loadFavorites();
      expect(await provider.addFavorite(target), isFalse);
      loadGate.complete(prefs);
      await addLoadFuture;
      await Future<void>.delayed(Duration.zero);

      expect(provider.pendingDeferredOpsCount, 0);
      expect(provider.isFavorite(target), isFalse);
      expect(writeCalls, 0);

      // 3. Timed-out deferred removeFavorite: does not remove saved favorite on late completion.
      SharedPreferences.setMockInitialValues({
        DisplayFavoritesProvider.storageKey: [
          DisplayFavoritesProvider.idFor(initiallySaved),
        ],
      });
      prefs = await SharedPreferences.getInstance();
      loadGate = Completer<SharedPreferences>();
      writeCalls = 0;
      provider = DisplayFavoritesProvider(
        loadTimeout: const Duration(milliseconds: 200),
        writeTimeout: const Duration(milliseconds: 30),
        prefsProvider: () async {
          final p = await loadGate.future;
          final controllable = _ControllablePrefs(p);
          controllable.onSetStringList = (_) async {
            writeCalls++;
          };
          return controllable;
        },
      );
      final removeLoadFuture = provider.loadFavorites();
      expect(await provider.removeFavorite(initiallySaved), isFalse);
      loadGate.complete(prefs);
      await removeLoadFuture;
      await Future<void>.delayed(Duration.zero);

      expect(provider.pendingDeferredOpsCount, 0);
      expect(provider.isFavorite(initiallySaved), isTrue);
      expect(writeCalls, 0);

      await prefs.reload();
      final reloaded = DisplayFavoritesProvider();
      await reloaded.loadFavorites();
      expect(reloaded.isFavorite(initiallySaved), isTrue);
    });

    test(
        'notifies listeners when first load starts without synchronous reentrancy',
        () async {
      final loadGate = Completer<SharedPreferences>();
      final realPrefs = await SharedPreferences.getInstance();
      var callCount = 0;
      final provider = DisplayFavoritesProvider(
        prefsProvider: () {
          callCount++;
          return loadGate.future;
        },
      );

      final loadingStates = <bool>[];
      provider.addListener(() {
        loadingStates.add(provider.isLoading);
        // Reentrant loadFavorites() during load-start notification reuses the
        // already-assigned in-flight _loadFuture instead of calling prefsProvider again.
        provider.loadFavorites();
      });

      final loadFuture = provider.loadFavorites();
      expect(provider.isLoading, isTrue);
      // Async microtask notification ensures _loadFuture is assigned before notifying.
      expect(loadingStates, isEmpty);

      await Future<void>.delayed(Duration.zero);
      expect(loadingStates, equals([true]));
      expect(callCount, 1);

      loadGate.complete(realPrefs);
      expect(await loadFuture, isTrue);
      expect(provider.isLoading, isFalse);
      expect(loadingStates, equals([true, false]));
    });

    test(
        'resolves overlapping load as ready when clearFavorites succeeds, while preserving read errors when clear fails',
        () async {
      final realPrefs = await SharedPreferences.getInstance();

      // Part 1: clearFavorites succeeds while an overlapping load is pending.
      final removeGate = Completer<void>();
      final readGate = Completer<SharedPreferences>();
      final controllable = _ControllablePrefs(realPrefs)
        ..onRemove = () => removeGate.future;

      var readCalls = 0;
      final provider = DisplayFavoritesProvider(
        loadTimeout: const Duration(milliseconds: 500),
        prefsProvider: () {
          readCalls++;
          if (readCalls == 1) {
            return Future<SharedPreferences>.value(controllable);
          }
          return readGate.future;
        },
      );

      final clearFuture = provider.clearFavorites();
      await Future<void>.delayed(Duration.zero);
      final loadFuture = provider.loadFavorites();

      removeGate.complete();
      expect(await clearFuture, isTrue);
      expect(await loadFuture, isTrue);
      expect(provider.isLoaded, isTrue);
      expect(provider.hasLoadError, isFalse);

      // Part 2: clearFavorites fails and overlapping read also fails -> preserves read error.
      final removeGate2 = Completer<void>();
      final readGate2 = Completer<SharedPreferences>();
      final failingRemovePrefs = _ControllablePrefs(realPrefs)
        ..nextRemoveResult = false
        ..onRemove = () => removeGate2.future;

      var calls2 = 0;
      final provider2 = DisplayFavoritesProvider(
        loadTimeout: const Duration(milliseconds: 500),
        prefsProvider: () {
          calls2++;
          if (calls2 == 1) {
            return Future<SharedPreferences>.value(failingRemovePrefs);
          }
          return readGate2.future;
        },
      );

      final clearFuture2 = provider2.clearFavorites();
      await Future<void>.delayed(Duration.zero);
      final loadFuture2 = provider2.loadFavorites();

      removeGate2.complete();
      expect(await clearFuture2, isFalse);
      readGate2.completeError(Exception('Read failed after failed clear'));
      expect(await loadFuture2, isFalse);
      expect(provider2.isLoaded, isFalse);
      expect(provider2.hasLoadError, isTrue);
    });

    test(
        'releases _pendingDeferredOps exactly once when unapplied deferred op times out behind stalled write',
        () async {
      final displayA = Gdey037z03();
      final displayB = Waveshare2in13();
      final displayC = Gdey037z03BW();

      final loadGate = Completer<SharedPreferences>();
      final firstWriteStarted = Completer<void>();
      final firstWriteGate = Completer<void>();
      final recordedPayloads = <List<String>>[];

      final realPrefs = await SharedPreferences.getInstance();
      final controllable = _ControllablePrefs(realPrefs)
        ..onSetStringListIndexed = (callIndex, value) async {
          if (callIndex == 1) {
            firstWriteStarted.complete();
            await firstWriteGate.future;
          }
          recordedPayloads.add(List<String>.from(value));
          return true;
        };

      var callCount = 0;
      final provider = DisplayFavoritesProvider(
        loadTimeout: const Duration(milliseconds: 500),
        writeTimeout: const Duration(milliseconds: 40),
        prefsProvider: () {
          callCount++;
          if (callCount == 1) {
            return loadGate.future;
          }
          return Future<SharedPreferences>.value(controllable);
        },
      );

      final op1Future = provider.toggleFavorite(displayA);
      final op2Future = provider.toggleFavorite(displayB);
      expect(provider.pendingDeferredOpsCount, 2);

      // Loading settles; op1 updates memory, releases its deferred count, and
      // blocks on firstWriteGate while op2 waits behind it in _writeQueue.
      loadGate.complete(controllable);
      await firstWriteStarted.future;
      expect(provider.pendingDeferredOpsCount, 1);

      // Wait for op2 to time out while still unapplied in _writeQueue.
      final op2Result = await op2Future;
      expect(op2Result.isFavorite, isFalse);
      expect(op2Result.persisted, isFalse);
      expect(op2Result.status, FavoriteSaveStatus.timedOut);
      expect(provider.pendingDeferredOpsCount, 0);

      // Because op2 released its deferred count, op3 takes the optimistic loaded
      // fast path immediately even while write #1 is still stalled.
      final op3Future = provider.toggleFavorite(displayC);
      expect(provider.isFavorite(displayC), isTrue);

      firstWriteGate.complete();
      final op1Result = await op1Future;
      final op3Result = await op3Future;
      expect(op1Result.status, FavoriteSaveStatus.timedOut);
      expect(op3Result.status, FavoriteSaveStatus.saved);

      // Idempotent release ensures _pendingDeferredOps stays at 0 (never negative).
      expect(provider.pendingDeferredOpsCount, 0);
      expect(provider.isFavorite(displayA), isTrue);
      expect(provider.isFavorite(displayB), isFalse);
      expect(provider.isFavorite(displayC), isTrue);

      final expectedFinal = [
        DisplayFavoritesProvider.idFor(displayA),
        DisplayFavoritesProvider.idFor(displayC),
      ]..sort();
      expect(
        recordedPayloads,
        equals([
          [DisplayFavoritesProvider.idFor(displayA)],
          expectedFinal,
        ]),
      );
    });

    test(
        'distinguishes timedOut (unconfirmed) save status from rejected/failed writes',
        () async {
      final displayA = Gdey037z03();
      final displayB = Waveshare2in13();
      final realPrefs = await SharedPreferences.getInstance();
      final writeGate = Completer<void>();
      final controllable = _ControllablePrefs(realPrefs);

      final provider = DisplayFavoritesProvider(
        writeTimeout: const Duration(milliseconds: 30),
        prefsProvider: () async => controllable,
      );
      await provider.loadFavorites();

      // 1. Rejected write (setStringList returns false) -> FavoriteSaveStatus.failed.
      controllable.nextSetStringListResult = false;
      final rejectedResult = await provider.toggleFavorite(displayA);
      expect(rejectedResult.isFavorite, isTrue);
      expect(rejectedResult.persisted, isFalse);
      expect(rejectedResult.status, FavoriteSaveStatus.failed);
      expect(rejectedResult.isTimedOut, isFalse);

      // 2. Stalled write exceeding writeTimeout -> FavoriteSaveStatus.timedOut.
      controllable.nextSetStringListResult = true;
      controllable.onSetStringList = (_) => writeGate.future;
      final timedOutResult = await provider.toggleFavorite(displayB);
      expect(timedOutResult.isFavorite, isTrue);
      expect(timedOutResult.persisted, isFalse);
      expect(timedOutResult.status, FavoriteSaveStatus.timedOut);
      expect(timedOutResult.isTimedOut, isTrue);

      // Completing stalled write later leaves final state persisted cleanly.
      writeGate.complete();
      await Future<void>.delayed(Duration.zero);
      await realPrefs.reload();
      final reloaded = DisplayFavoritesProvider();
      await reloaded.loadFavorites();
      expect(reloaded.isFavorite(displayA), isTrue);
      expect(reloaded.isFavorite(displayB), isTrue);
    });

    test(
        'deferred toggle reports applied isFavorite state when load succeeds but write times out',
        () async {
      final target = Waveshare2in13();
      final loadGate = Completer<SharedPreferences>();
      final writeStarted = Completer<void>();
      final writeGate = Completer<void>();
      final realPrefs = await SharedPreferences.getInstance();
      final controllable = _ControllablePrefs(realPrefs)
        ..onSetStringList = (_) async {
          writeStarted.complete();
          await writeGate.future;
        };

      var callCount = 0;
      final provider = DisplayFavoritesProvider(
        loadTimeout: const Duration(milliseconds: 500),
        writeTimeout: const Duration(milliseconds: 40),
        prefsProvider: () {
          callCount++;
          if (callCount == 1) {
            return loadGate.future;
          }
          return Future<SharedPreferences>.value(controllable);
        },
      );

      final toggleFuture = provider.toggleFavorite(target);
      loadGate.complete(controllable);
      await writeStarted.future;

      final result = await toggleFuture;
      expect(provider.isFavorite(target), isTrue);
      expect(result.isFavorite, isTrue);
      expect(result.persisted, isFalse);
      expect(result.status, FavoriteSaveStatus.timedOut);

      writeGate.complete();
      await Future<void>.delayed(Duration.zero);
      await realPrefs.reload();
      final reloaded = DisplayFavoritesProvider();
      await reloaded.loadFavorites();
      expect(reloaded.isFavorite(target), isTrue);
    });
  });
}
