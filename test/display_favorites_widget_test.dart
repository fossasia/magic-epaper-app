import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:magicepaperapp/l10n/app_localizations.dart';
import 'package:magicepaperapp/provider/color_palette_provider.dart';
import 'package:magicepaperapp/provider/developer_options_provider.dart';
import 'package:magicepaperapp/provider/display_favorites_provider.dart';
import 'package:magicepaperapp/utils/epd/display_device.dart';
import 'package:magicepaperapp/utils/epd/gdey037z03.dart';
import 'package:magicepaperapp/utils/epd/gdey037z03bw.dart';
import 'package:magicepaperapp/utils/epd/waveshare_displays.dart';
import 'package:magicepaperapp/view/display_selection_screen.dart';
import 'package:magicepaperapp/view/widgets/display_card.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RecordingNavigatorObserver extends NavigatorObserver {
  final List<Route<dynamic>> pushedRoutes = [];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushedRoutes.add(route);
    super.didPush(route, previousRoute);
  }
}

class _FailingWritePrefs implements SharedPreferences {
  final SharedPreferences _delegate;
  _FailingWritePrefs(this._delegate);

  @override
  Object? get(String key) => _delegate.get(key);

  @override
  Future<bool> setStringList(String key, List<String> value) async => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _GatedWritePrefs implements SharedPreferences {
  final SharedPreferences _delegate;
  final Completer<void> _writeGate;
  _GatedWritePrefs(this._delegate, this._writeGate);

  @override
  Object? get(String key) => _delegate.get(key);

  @override
  Future<bool> setStringList(String key, List<String> value) async {
    await _writeGate.future;
    return _delegate.setStringList(key, value);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ColorPaletteProvider paletteProvider;
  late _RecordingNavigatorObserver navigatorObserver;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await GetIt.instance.reset();

    paletteProvider = ColorPaletteProvider();
    GetIt.instance.registerSingleton<ColorPaletteProvider>(paletteProvider);

    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    GetIt.instance.registerSingleton<AppLocalizations>(l10n);

    navigatorObserver = _RecordingNavigatorObserver();
  });

  tearDown(() async {
    await GetIt.instance.reset();
  });

  Widget buildScreen({
    DisplayFavoritesProvider? favoritesProvider,
  }) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<DeveloperOptionsProvider>(
          create: (_) => DeveloperOptionsProvider(),
        ),
        if (favoritesProvider != null)
          ChangeNotifierProvider<DisplayFavoritesProvider>.value(
            value: favoritesProvider,
          ),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: <LocalizationsDelegate<dynamic>>[
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        navigatorObservers: [navigatorObserver],
        home: DisplaySelectionScreen(favoritesProvider: favoritesProvider),
      ),
    );
  }

  Finder cardFor(DisplayDevice display) =>
      find.byKey(Key(DisplayFavoritesProvider.idFor(display)));

  Future<void> scrollToCard(WidgetTester tester, DisplayDevice display) async {
    final target = cardFor(display);
    await tester.scrollUntilVisible(
      target,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }

  group('DisplayCard favorite indicator and gestures', () {
    testWidgets('shows star indicator only when isFavorite is true',
        (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        final display = Gdey037z03();

        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('en'),
            localizationsDelegates: <LocalizationsDelegate<dynamic>>[
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Center(
                child: DisplayCard.scaled(
                  display: display,
                  isSelected: false,
                  isFavorite: false,
                  width: 240,
                  onTap: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byIcon(Icons.star), findsNothing);

        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('en'),
            localizationsDelegates: <LocalizationsDelegate<dynamic>>[
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Center(
                child: DisplayCard.scaled(
                  display: display,
                  isSelected: false,
                  isFavorite: true,
                  width: 240,
                  onTap: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byIcon(Icons.star), findsOneWidget);
        expect(find.bySemanticsLabel('Favorite display'), findsOneWidget);
      } finally {
        semantics.dispose();
      }
    });

    testWidgets('tap and long-press callbacks remain independent',
        (tester) async {
      var tapCount = 0;
      var longPressCount = 0;

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: <LocalizationsDelegate<dynamic>>[
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Center(
              child: DisplayCard.scaled(
                display: Gdey037z03(),
                isSelected: false,
                width: 240,
                onTap: () => tapCount++,
                onLongPress: () => longPressCount++,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.longPress(find.byType(DisplayCard));
      await tester.pumpAndSettle();
      expect(longPressCount, 1);
      expect(tapCount, 0);

      await tester.tap(find.byType(DisplayCard));
      await tester.pumpAndSettle();
      expect(tapCount, 1);
      expect(longPressCount, 1);
    });
  });

  group('DisplaySelectionScreen favorites behavior', () {
    testWidgets(
        'long-pressing adds and removes favorites, persists, and does not navigate',
        (tester) async {
      final favorites = DisplayFavoritesProvider();
      await favorites.loadFavorites();

      await tester.pumpWidget(buildScreen(favoritesProvider: favorites));
      await tester.pumpAndSettle();

      final initialRoutes = navigatorObserver.pushedRoutes.length;
      final targetDisplay = Gdey037z03();

      await scrollToCard(tester, targetDisplay);
      expect(
        find.descendant(
          of: cardFor(targetDisplay),
          matching: find.byIcon(Icons.star),
        ),
        findsNothing,
      );

      await tester.longPress(cardFor(targetDisplay));
      await tester.pumpAndSettle();

      expect(favorites.isFavorite(targetDisplay), isTrue);
      expect(
        find.descendant(
          of: cardFor(targetDisplay),
          matching: find.byIcon(Icons.star),
        ),
        findsOneWidget,
      );
      expect(
        find.text('Added ${targetDisplay.name} to favorites'),
        findsOneWidget,
      );
      expect(navigatorObserver.pushedRoutes.length, equals(initialRoutes));

      // Reload SharedPreferences from the backing store before creating a new
      // provider so we do not only read the process-wide in-memory cache.
      await (await SharedPreferences.getInstance()).reload();
      final reloaded = DisplayFavoritesProvider();
      await reloaded.loadFavorites();
      expect(reloaded.isFavorite(targetDisplay), isTrue);

      // Long-press again to remove from favorites.
      await tester.longPress(cardFor(targetDisplay));
      await tester.pumpAndSettle();

      expect(favorites.isFavorite(targetDisplay), isFalse);
      expect(
        find.descendant(
          of: cardFor(targetDisplay),
          matching: find.byIcon(Icons.star),
        ),
        findsNothing,
      );
      expect(
        find.text('Removed ${targetDisplay.name} from favorites'),
        findsOneWidget,
      );
      expect(navigatorObserver.pushedRoutes.length, equals(initialRoutes));
    });

    testWidgets('normal tap still selects display and pushes editor route',
        (tester) async {
      final favorites = DisplayFavoritesProvider();
      await favorites.loadFavorites();

      await tester.pumpWidget(buildScreen(favoritesProvider: favorites));
      await tester.pumpAndSettle();

      final targetDisplay = Gdey037z03();
      await scrollToCard(tester, targetDisplay);
      final routesBeforeTap = navigatorObserver.pushedRoutes.length;

      await tester.tap(cardFor(targetDisplay));
      await tester.pump();

      expect(
        navigatorObserver.pushedRoutes.length,
        equals(routesBeforeTap + 1),
      );
      expect(paletteProvider.colors, equals(targetDisplay.colors));
      expect(favorites.isFavorite(targetDisplay), isFalse);

      // Pop the loading wrapper before its 50ms timer builds ImageEditor, then
      // advance past the timer so no pending timers remain on teardown.
      navigatorObserver.pushedRoutes.last.navigator?.pop();
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pumpAndSettle();
    });

    testWidgets('restores saved favorites on initial build', (tester) async {
      final savedDisplay = Gdey037z03();
      SharedPreferences.setMockInitialValues({
        DisplayFavoritesProvider.storageKey: [
          DisplayFavoritesProvider.idFor(savedDisplay),
        ],
      });

      final favorites = DisplayFavoritesProvider();
      await favorites.loadFavorites();

      await tester.pumpWidget(buildScreen(favoritesProvider: favorites));
      await tester.pumpAndSettle();

      await scrollToCard(tester, savedDisplay);
      expect(
        find.descendant(
          of: cardFor(savedDisplay),
          matching: find.byIcon(Icons.star),
        ),
        findsOneWidget,
      );
    });

    testWidgets(
        'Favorites filter shows only favorites, updates on removal, and restores full list when cleared',
        (tester) async {
      final favOne = Gdey037z03();
      final favTwo = Waveshare2in13();
      SharedPreferences.setMockInitialValues({
        DisplayFavoritesProvider.storageKey: [
          DisplayFavoritesProvider.idFor(favOne),
          DisplayFavoritesProvider.idFor(favTwo),
        ],
      });

      final favorites = DisplayFavoritesProvider();
      await favorites.loadFavorites();

      await tester.pumpWidget(buildScreen(favoritesProvider: favorites));
      await tester.pumpAndSettle();

      // Activate Favorites filter from the AppBar toggle.
      await tester.tap(find.byTooltip('Show favorites only'));
      await tester.pumpAndSettle();

      expect(find.byType(DisplayCard), findsNWidgets(2));
      expect(cardFor(favOne), findsOneWidget);
      expect(cardFor(favTwo), findsOneWidget);
      expect(find.text('Favorites'), findsOneWidget);

      // Removing a favorite immediately removes it from the filtered list.
      await tester.longPress(cardFor(favOne));
      await tester.pumpAndSettle();

      expect(find.byType(DisplayCard), findsOneWidget);
      expect(cardFor(favOne), findsNothing);
      expect(cardFor(favTwo), findsOneWidget);

      // Tapping the Favorites filter toggle again restores all displays.
      await tester.tap(find.byTooltip('Show favorites only'));
      await tester.pumpAndSettle();

      expect(find.text('Favorites'), findsNothing);
      expect(find.byType(DisplayCard).evaluate().length, greaterThan(1));
    });

    testWidgets(
        'Favorites filter in filter screen works together with Brand filter',
        (tester) async {
      final fossasiaFav = Gdey037z03();
      final waveshareFav = Waveshare2in13();
      SharedPreferences.setMockInitialValues({
        DisplayFavoritesProvider.storageKey: [
          DisplayFavoritesProvider.idFor(fossasiaFav),
          DisplayFavoritesProvider.idFor(waveshareFav),
        ],
      });

      final favorites = DisplayFavoritesProvider();
      await favorites.loadFavorites();

      await tester.pumpWidget(buildScreen(favoritesProvider: favorites));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Filters'));
      await tester.pumpAndSettle();

      // Enable Favorites inside the filter panel.
      await tester.tap(find.text('Favorites'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Show favorites only'));
      await tester.pumpAndSettle();

      // Combine with Brand: Waveshare.
      await tester.tap(find.text('Brand'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Waveshare'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();

      expect(find.byType(DisplayCard), findsOneWidget);
      expect(cardFor(waveshareFav), findsOneWidget);
      expect(cardFor(fossasiaFav), findsNothing);
    });

    testWidgets(
        'empty favorites state preserves other active filters when Favorites is turned off',
        (tester) async {
      final favorites = DisplayFavoritesProvider();
      await favorites.loadFavorites();

      await tester.pumpWidget(buildScreen(favoritesProvider: favorites));
      await tester.pumpAndSettle();

      // Apply Brand: Waveshare + Favorites.
      await tester.tap(find.byTooltip('Filters'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Brand'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Waveshare'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Favorites'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Show favorites only'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();

      expect(find.text('No favorite displays yet'), findsOneWidget);
      expect(
        find.text('Long-press any display card to add it to your favorites.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Turn off Favorites filter'));
      await tester.pumpAndSettle();

      expect(find.text('No favorite displays yet'), findsNothing);
      expect(find.byType(DisplayCard), findsWidgets);
      // Brand filter remains active when only Favorites filter is turned off.
      expect(cardFor(Waveshare2in13()), findsOneWidget);
      expect(cardFor(Gdey037z03()), findsNothing);
    });

    testWidgets('malformed stored favorites data does not crash the screen',
        (tester) async {
      SharedPreferences.setMockInitialValues({
        DisplayFavoritesProvider.storageKey: 'invalid-string-instead-of-list',
      });

      await tester.pumpWidget(buildScreen());
      await tester.pumpAndSettle();

      expect(find.byType(DisplaySelectionScreen), findsOneWidget);
      expect(find.byType(DisplayCard), findsWidgets);
    });

    testWidgets(
        'long-press shows save-failed feedback instead of success when persistence fails',
        (tester) async {
      final realPrefs = await SharedPreferences.getInstance();
      final failingWritePrefs = _FailingWritePrefs(realPrefs);
      final failingFavorites = DisplayFavoritesProvider(
        prefsProvider: () async => failingWritePrefs,
      );
      await failingFavorites.loadFavorites();

      await tester.pumpWidget(buildScreen(favoritesProvider: failingFavorites));
      await tester.pumpAndSettle();

      final targetDisplay = Gdey037z03();
      await scrollToCard(tester, targetDisplay);

      await tester.longPress(cardFor(targetDisplay));
      await tester.pumpAndSettle();

      expect(failingFavorites.isFavorite(targetDisplay), isTrue);
      expect(
        find.text('Could not save favorite change for ${targetDisplay.name}'),
        findsOneWidget,
      );
      expect(
        find.text('Added ${targetDisplay.name} to favorites'),
        findsNothing,
      );
    });

    testWidgets(
        'shows feedback even when removing the last visible favorite unmounts its card sliver before write completes',
        (tester) async {
      final onlyFav = Gdey037z03();
      SharedPreferences.setMockInitialValues({
        DisplayFavoritesProvider.storageKey: [
          DisplayFavoritesProvider.idFor(onlyFav),
        ],
      });

      final realPrefs = await SharedPreferences.getInstance();
      final writeGate = Completer<void>();
      final gatedPrefs = _GatedWritePrefs(realPrefs, writeGate);
      final favorites = DisplayFavoritesProvider(
        prefsProvider: () async => gatedPrefs,
      );
      await favorites.loadFavorites();

      await tester.pumpWidget(buildScreen(favoritesProvider: favorites));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Show favorites only'));
      await tester.pumpAndSettle();
      expect(find.byType(DisplayCard), findsOneWidget);

      await tester.longPress(cardFor(onlyFav));
      // Pump a frame while the write is still blocked so the sliver item unmounts
      // and transitions to the empty-favorites state before persistence completes.
      await tester.pump();
      expect(find.text('No favorite displays yet'), findsOneWidget);

      writeGate.complete();
      await tester.pumpAndSettle();

      expect(
        find.text('Removed ${onlyFav.name} from favorites'),
        findsOneWidget,
      );
    });

    testWidgets(
        'does not show feedback or crash if screen is disposed while toggle is in flight',
        (tester) async {
      final targetDisplay = Gdey037z03();
      final realPrefs = await SharedPreferences.getInstance();
      final writeGate = Completer<void>();
      final gatedPrefs = _GatedWritePrefs(realPrefs, writeGate);
      final favorites = DisplayFavoritesProvider(
        prefsProvider: () async => gatedPrefs,
      );
      await favorites.loadFavorites();

      await tester.pumpWidget(buildScreen(favoritesProvider: favorites));
      await tester.pumpAndSettle();

      await scrollToCard(tester, targetDisplay);
      await tester.longPress(cardFor(targetDisplay));
      await tester.pump();

      // Dispose the screen before persistence finishes.
      await tester.pumpWidget(const SizedBox.shrink());
      writeGate.complete();
      await tester.pumpAndSettle();
    });

    testWidgets(
        'unmounting fallback screen before async load completes does not throw disposed-notifier errors',
        (tester) async {
      await tester.pumpWidget(buildScreen());
      // Unmount immediately before any microtasks/async load settle.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });

    testWidgets(
        'handles provider lifecycle transitions safely without disposing external providers',
        (tester) async {
      final displayA = Gdey037z03();
      final displayB = Waveshare2in13();

      final providerA = DisplayFavoritesProvider();
      await providerA.loadFavorites();
      await providerA.addFavorite(displayA);

      SharedPreferences.setMockInitialValues({});
      final providerB = DisplayFavoritesProvider();
      await providerB.loadFavorites();
      await providerB.addFavorite(displayB);

      // Clear mock storage so the screen's owned fallback starts empty while
      // providerA and providerB retain their distinct in-memory selections.
      SharedPreferences.setMockInitialValues({});

      Widget wrapWithProvider(DisplayFavoritesProvider? injected) {
        return MultiProvider(
          providers: [
            ChangeNotifierProvider<DeveloperOptionsProvider>(
              create: (_) => DeveloperOptionsProvider(),
            ),
          ],
          child: MaterialApp(
            locale: const Locale('en'),
            localizationsDelegates: <LocalizationsDelegate<dynamic>>[
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: DisplaySelectionScreen(favoritesProvider: injected),
          ),
        );
      }

      // 1. Start with no injected provider (owned fallback).
      await tester.pumpWidget(wrapWithProvider(null));
      await tester.pumpAndSettle();

      await scrollToCard(tester, displayA);
      expect(
        find.descendant(
          of: cardFor(displayA),
          matching: find.byIcon(Icons.star),
        ),
        findsNothing,
      );

      // 2. Transition null -> providerA.
      await tester.pumpWidget(wrapWithProvider(providerA));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: cardFor(displayA),
          matching: find.byIcon(Icons.star),
        ),
        findsOneWidget,
      );

      // 3. Transition providerA -> providerB.
      await tester.pumpWidget(wrapWithProvider(providerB));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: cardFor(displayA),
          matching: find.byIcon(Icons.star),
        ),
        findsNothing,
      );
      await scrollToCard(tester, displayB);
      expect(
        find.descendant(
          of: cardFor(displayB),
          matching: find.byIcon(Icons.star),
        ),
        findsOneWidget,
      );

      // 4. Transition providerB -> null (recreates owned fallback cleanly).
      await tester.pumpWidget(wrapWithProvider(null));
      await tester.pumpAndSettle();

      await scrollToCard(tester, displayB);
      expect(
        find.descendant(
          of: cardFor(displayB),
          matching: find.byIcon(Icons.star),
        ),
        findsNothing,
      );

      // 5. Unmount screen and confirm external providers were NOT disposed.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();

      expect(() => providerA.addListener(() {}), returnsNormally);
      expect(() => providerB.addListener(() {}), returnsNormally);
      providerA.dispose();
      providerB.dispose();
    });

    testWidgets(
        'suppresses snackbar feedback if active favoritesProvider is replaced while save is in flight',
        (tester) async {
      final targetDisplay = Gdey037z03();
      final realPrefs = await SharedPreferences.getInstance();
      final writeGate = Completer<void>();
      final gatedPrefs = _GatedWritePrefs(realPrefs, writeGate);
      final providerA = DisplayFavoritesProvider(
        prefsProvider: () async => gatedPrefs,
      );
      await providerA.loadFavorites();

      final providerB = DisplayFavoritesProvider();
      await providerB.loadFavorites();

      await tester.pumpWidget(buildScreen(favoritesProvider: providerA));
      await tester.pumpAndSettle();

      await scrollToCard(tester, targetDisplay);
      await tester.longPress(cardFor(targetDisplay));
      await tester.pump();

      // Switch active provider from A to B while providerA's save is pending.
      await tester.pumpWidget(buildScreen(favoritesProvider: providerB));
      await tester.pump();

      writeGate.complete();
      await tester.pumpAndSettle();

      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets(
        'shows retry UI instead of empty-favorites message when initial load fails, preserves filters, and recovers on Retry',
        (tester) async {
      final fossasiaFav = Gdey037z03();
      final waveshareFav = Waveshare2in13();
      SharedPreferences.setMockInitialValues({
        DisplayFavoritesProvider.storageKey: [
          DisplayFavoritesProvider.idFor(fossasiaFav),
          DisplayFavoritesProvider.idFor(waveshareFav),
        ],
      });

      final realPrefs = await SharedPreferences.getInstance();
      var shouldFail = true;
      final favorites = DisplayFavoritesProvider(
        prefsProvider: () async {
          if (shouldFail) {
            throw Exception('Transient storage failure');
          }
          return realPrefs;
        },
      );
      await favorites.loadFavorites();
      expect(favorites.isLoaded, isFalse);

      await tester.pumpWidget(buildScreen(favoritesProvider: favorites));
      await tester.pumpAndSettle();

      // Enable Brand: Waveshare + Favorites filter.
      await tester.tap(find.byTooltip('Filters'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Brand'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Waveshare'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Favorites'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Show favorites only'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();

      expect(find.text('No favorite displays yet'), findsNothing);
      expect(find.text('Could not load favorite displays'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('Turn off Favorites filter'), findsOneWidget);

      // Recover storage and tap Retry; Waveshare filter stays intact.
      shouldFail = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.text('Could not load favorite displays'), findsNothing);
      expect(cardFor(waveshareFav), findsOneWidget);
      expect(cardFor(fossasiaFav), findsNothing);
    });

    testWidgets(
        'shows loading indicator while favorites filter is active before initial load finishes',
        (tester) async {
      final loadGate = Completer<SharedPreferences>();
      final realPrefs = await SharedPreferences.getInstance();
      final favorites = DisplayFavoritesProvider(
        prefsProvider: () => loadGate.future,
      );
      unawaited(favorites.loadFavorites());

      await tester.pumpWidget(buildScreen(favoritesProvider: favorites));
      await tester.pump();

      await tester.tap(find.byTooltip('Show favorites only'));
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('No favorite displays yet'), findsNothing);

      loadGate.complete(realPrefs);
      await tester.pumpAndSettle();

      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('No favorite displays yet'), findsOneWidget);
    });

    testWidgets('exposes toggled semantics on the AppBar Favorites button',
        (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        final favorites = DisplayFavoritesProvider();
        await favorites.loadFavorites();

        await tester.pumpWidget(buildScreen(favoritesProvider: favorites));
        await tester.pumpAndSettle();

        final buttonFinder = find.byTooltip('Show favorites only');
        final initialData =
            tester.getSemantics(buttonFinder).getSemanticsData();
        expect(initialData.flagsCollection.isToggled, Tristate.isFalse);

        await tester.tap(buttonFinder);
        await tester.pumpAndSettle();

        final activeData = tester.getSemantics(buttonFinder).getSemanticsData();
        expect(activeData.flagsCollection.isToggled, Tristate.isTrue);

        await tester.tap(buttonFinder);
        await tester.pumpAndSettle();

        final resetData = tester.getSemantics(buttonFinder).getSemanticsData();
        expect(resetData.flagsCollection.isToggled, Tristate.isFalse);
      } finally {
        semantics.dispose();
      }
    });

    testWidgets(
        'enabling Favorites on an idle injected provider starts loading instead of showing a load error',
        (tester) async {
      final saved = Gdey037z03();
      SharedPreferences.setMockInitialValues({
        DisplayFavoritesProvider.storageKey: [
          DisplayFavoritesProvider.idFor(saved),
        ],
      });
      final realPrefs = await SharedPreferences.getInstance();
      final loadGate = Completer<SharedPreferences>();

      final idleProvider = DisplayFavoritesProvider(
        prefsProvider: () => loadGate.future,
      );
      expect(idleProvider.isLoaded, isFalse);
      expect(idleProvider.isLoading, isFalse);
      expect(idleProvider.hasLoadError, isFalse);

      await tester.pumpWidget(buildScreen(favoritesProvider: idleProvider));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Show favorites only'));
      await tester.pump();

      expect(idleProvider.isLoading, isTrue);
      expect(find.text('Could not load favorite displays'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      loadGate.complete(realPrefs);
      await tester.pumpAndSettle();

      expect(find.text('Could not load favorite displays'), findsNothing);
      expect(cardFor(saved), findsOneWidget);
    });

    testWidgets(
        'shows distinct Save not confirmed snackbar when write times out while keeping failure message for rejected writes',
        (tester) async {
      final targetDisplay = Gdey037z03();
      final realPrefs = await SharedPreferences.getInstance();
      final writeGate = Completer<void>();
      final gatedPrefs = _GatedWritePrefs(realPrefs, writeGate);
      final favorites = DisplayFavoritesProvider(
        writeTimeout: const Duration(milliseconds: 30),
        prefsProvider: () async => gatedPrefs,
      );
      await favorites.loadFavorites();

      await tester.pumpWidget(buildScreen(favoritesProvider: favorites));
      await tester.pumpAndSettle();

      await scrollToCard(tester, targetDisplay);
      await tester.longPress(cardFor(targetDisplay));
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pump();

      expect(
        find.text('Save not confirmed for ${targetDisplay.name}'),
        findsOneWidget,
      );
      expect(
        find.text('Could not save favorite change for ${targetDisplay.name}'),
        findsNothing,
      );

      writeGate.complete();
      await tester.pumpAndSettle();
    });

    for (final textScale in [1.0, 2.0]) {
      testWidgets(
          'failed-load UI keeps Retry and Turn off Favorites filter reachable at 640x360 with ${textScale}x text scale',
          (tester) async {
        tester.view.physicalSize = const Size(640, 360);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final saved = Gdey037z03();
        SharedPreferences.setMockInitialValues({
          DisplayFavoritesProvider.storageKey: [
            DisplayFavoritesProvider.idFor(saved),
          ],
        });
        final realPrefs = await SharedPreferences.getInstance();
        var shouldFail = true;
        final favorites = DisplayFavoritesProvider(
          prefsProvider: () async {
            if (shouldFail) {
              throw Exception('Storage read failed');
            }
            return realPrefs;
          },
        );
        await favorites.loadFavorites();

        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(
              size: const Size(640, 360),
              textScaler: TextScaler.linear(textScale),
            ),
            child: MultiProvider(
              providers: [
                ChangeNotifierProvider<DeveloperOptionsProvider>(
                  create: (_) => DeveloperOptionsProvider(),
                ),
                ChangeNotifierProvider<DisplayFavoritesProvider>.value(
                  value: favorites,
                ),
              ],
              child: MaterialApp(
                locale: const Locale('en'),
                localizationsDelegates: <LocalizationsDelegate<dynamic>>[
                  AppLocalizations.delegate,
                  ...GlobalMaterialLocalizations.delegates,
                ],
                supportedLocales: AppLocalizations.supportedLocales,
                navigatorObservers: [navigatorObserver],
                home: DisplaySelectionScreen(favoritesProvider: favorites),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Show favorites only'));
        await tester.pumpAndSettle();

        final retryButton = find.text('Retry');
        final turnOffButton = find.text('Turn off Favorites filter');
        expect(retryButton, findsOneWidget);
        expect(turnOffButton, findsOneWidget);

        await tester.ensureVisible(turnOffButton);
        await tester.pumpAndSettle();
        await tester.ensureVisible(retryButton);
        await tester.pumpAndSettle();

        shouldFail = false;
        await tester.tap(retryButton);
        await tester.pumpAndSettle();

        expect(find.text('Could not load favorite displays'), findsNothing);
        expect(cardFor(saved), findsOneWidget);
      });
    }

    testWidgets(
        'starts loading when an inherited provider dependency updates to an idle provider while Favorites filter is active',
        (tester) async {
      final saved = Waveshare2in13();
      final providerA = DisplayFavoritesProvider();
      await providerA.loadFavorites();

      SharedPreferences.setMockInitialValues({
        DisplayFavoritesProvider.storageKey: [
          DisplayFavoritesProvider.idFor(saved),
        ],
      });
      final realPrefs = await SharedPreferences.getInstance();
      final loadGate = Completer<SharedPreferences>();
      final idleProviderB = DisplayFavoritesProvider(
        prefsProvider: () => loadGate.future,
      );

      Widget buildInheritedScreen(DisplayFavoritesProvider active) {
        return MultiProvider(
          providers: [
            ChangeNotifierProvider<DeveloperOptionsProvider>(
              create: (_) => DeveloperOptionsProvider(),
            ),
            ChangeNotifierProvider<DisplayFavoritesProvider>.value(
              value: active,
            ),
          ],
          child: MaterialApp(
            locale: const Locale('en'),
            localizationsDelegates: <LocalizationsDelegate<dynamic>>[
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            navigatorObservers: [navigatorObserver],
            home: const DisplaySelectionScreen(),
          ),
        );
      }

      await tester.pumpWidget(buildInheritedScreen(providerA));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Show favorites only'));
      await tester.pumpAndSettle();
      expect(find.text('No favorite displays yet'), findsOneWidget);

      await tester.pumpWidget(buildInheritedScreen(idleProviderB));
      await tester.pump();

      expect(idleProviderB.isLoading, isTrue);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Could not load favorite displays'), findsNothing);

      loadGate.complete(realPrefs);
      await tester.pumpAndSettle();

      expect(cardFor(saved), findsOneWidget);
    });

    testWidgets(
        'screenshot integration finder locates non-beta Gdey037z03BW card by brand-qualified key',
        (tester) async {
      final favorites = DisplayFavoritesProvider();
      await favorites.loadFavorites();

      await tester.pumpWidget(buildScreen(favoritesProvider: favorites));
      await tester.pumpAndSettle();

      final targetFinder =
          find.byKey(Key(DisplayFavoritesProvider.idFor(Gdey037z03BW())));
      await tester.scrollUntilVisible(
        targetFinder,
        100.0,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(targetFinder, findsOneWidget);
    });
  });
}
