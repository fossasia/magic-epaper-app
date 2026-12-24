import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:magicepaperapp/constants/dimens.dart';
import 'package:magicepaperapp/l10n/app_localizations.dart';
import 'package:magicepaperapp/provider/color_palette_provider.dart';
import 'package:magicepaperapp/provider/display_favorites_provider.dart';
import 'package:magicepaperapp/provider/getitlocator.dart';
import 'package:magicepaperapp/utils/epd/brand.dart';
import 'package:magicepaperapp/utils/epd/display_device.dart';
import 'package:magicepaperapp/utils/epd/gdeq031t10.dart';
import 'package:magicepaperapp/utils/epd/gdey037z03.dart';
import 'package:magicepaperapp/utils/epd/gdey037z03bw.dart';
import 'package:magicepaperapp/utils/epd/goodisplay_2color.dart';
import 'package:magicepaperapp/utils/epd/goodisplay_3color.dart';
import 'package:magicepaperapp/utils/epd/goodisplay_4color.dart';
import 'package:magicepaperapp/utils/epd/santek_displays.dart';
import 'package:magicepaperapp/utils/epd/waveshare_displays.dart';
import 'package:magicepaperapp/vidabay/vidabay_display.dart';
import 'package:magicepaperapp/view/image_editor.dart';
import 'package:magicepaperapp/view/widgets/common_scaffold_widget.dart';
import 'package:magicepaperapp/view/widgets/display_card.dart';
import 'package:provider/provider.dart';
import 'package:magicepaperapp/theme/colors.dart';

import '../utils/epd/oepl_ble_displays.dart';

enum ColorFilter { bw, bwr, bwry }

extension ColorFilterLabel on ColorFilter {
  String label(AppLocalizations l) {
    switch (this) {
      case ColorFilter.bw:
        return l.colorBw;
      case ColorFilter.bwr:
        return l.colorBwr;
      case ColorFilter.bwry:
        return l.colorBwry;
    }
  }

  bool matches(DisplayDevice d) {
    switch (this) {
      case ColorFilter.bw:
        return d.colors.length <= 2;
      case ColorFilter.bwr:
        return d.colors.length == 3;
      case ColorFilter.bwry:
        return d.colors.length >= 4;
    }
  }
}

enum SortOption {
  defaultOrder,
  nameAsc,
  nameDesc,
  sizeAsc,
  sizeDesc,
  colorCountAsc,
  colorCountDesc,
}

extension SortOptionLabel on SortOption {
  String label(AppLocalizations l) {
    switch (this) {
      case SortOption.defaultOrder:
        return l.sortDefault;
      case SortOption.nameAsc:
        return l.sortNameAsc;
      case SortOption.nameDesc:
        return l.sortNameDesc;
      case SortOption.sizeAsc:
        return l.sortSizeAsc;
      case SortOption.sizeDesc:
        return l.sortSizeDesc;
      case SortOption.colorCountAsc:
        return l.sortColorCountAsc;
      case SortOption.colorCountDesc:
        return l.sortColorCountDesc;
    }
  }
}

enum _FilterCategory { sort, brand, favorites, color, size, beta }

class _FilterResult {
  final SortOption sortOption;
  final Set<Brand> selectedBrands;
  final Set<ColorFilter> selectedColorFilters;
  final Set<String> selectedSizes;
  final bool showFavoritesOnly;
  final bool showBeta;

  const _FilterResult({
    required this.sortOption,
    required this.selectedBrands,
    required this.selectedColorFilters,
    required this.selectedSizes,
    required this.showFavoritesOnly,
    required this.showBeta,
  });
}

class DisplaySelectionScreen extends StatefulWidget {
  final DisplayFavoritesProvider? favoritesProvider;

  const DisplaySelectionScreen({super.key, this.favoritesProvider});

  @override
  State<DisplaySelectionScreen> createState() => _DisplaySelectionScreenState();
}

class _DisplaySelectionScreenState extends State<DisplaySelectionScreen> {
  final List<DisplayDevice> displays = [
    OeplBle29Bwry(),
    OeplBle29Bwr(),
    OeplBle29Bw(),
    OeplBle35Bwry(),
    OeplBle213Bwry(),
    OeplBle213Bwr(),
    OeplBle213Bw(),
    GDEY0154D67(),
    GDEY0213B74(),
    GDEY029T94(),
    GDEY042T81(),
    GDEW0154T8D(),
    GDEW0213T5D(),
    GDEW029T5D(),
    GDEW042T2(),
    GDEY037T03(),
    GDEY0154Z90(),
    GDEY0213Z98(),
    GDEY029Z95(),
    GDEY042Z98(),
    GDEW0213Z16(),
    GDEW029Z13(),
    GDEQ042Z21(),
    GDEY037Z03(),
    GDEY029F51(),
    GDEY029F51H(),
    GDEY0213F52(),
    GDEY0266F51(),
    GDEY0266F51H(),
    GDEM0097F51(),
    GDEM0154F51H(),
    GDEM037F52(),
    GDEM042F52(),
    VidabaySnap(),
    GDEQ031T10(),
    Gdey037z03BW(),
    Gdey037z03(),
    Waveshare1in54(),
    Waveshare1in54g(),
    Waveshare2in13(),
    Waveshare2in13g(),
    Waveshare2in9(),
    Waveshare2in9b(),
    Waveshare2in7(),
    Waveshare4in2(),
    Waveshare7in5(),
    Waveshare7in5HD(),
    SantekEzSign2in13(),
  ];

  final ScrollController _scrollController = ScrollController();
  DisplayFavoritesProvider? _ownedFavoritesProvider;
  final Set<DisplayFavoritesProvider> _retiredOwnedProviders = {};
  DisplayFavoritesProvider? _favoritesProvider;

  Set<Brand> _selectedBrands = {};
  Set<ColorFilter> _selectedColorFilters = {};
  Set<String> _selectedSizes = {};
  SortOption _sortOption = SortOption.sizeAsc;
  bool _showFavoritesOnly = false;
  bool _showBeta = false;

  void _resolveFavoritesProvider({required bool canDepend}) {
    final injected = widget.favoritesProvider;
    DisplayFavoritesProvider resolved;

    if (injected != null) {
      resolved = injected;
      _retireOwnedProviderIfNeeded();
    } else {
      try {
        resolved = Provider.of<DisplayFavoritesProvider>(
          context,
          listen: canDepend,
        );
        _retireOwnedProviderIfNeeded();
      } on ProviderNotFoundException {
        _ownedFavoritesProvider ??= DisplayFavoritesProvider()..loadFavorites();
        resolved = _ownedFavoritesProvider!;
      }
    }

    _favoritesProvider = resolved;
  }

  void _retireOwnedProviderIfNeeded() {
    final owned = _ownedFavoritesProvider;
    if (owned == null) return;
    _ownedFavoritesProvider = null;
    _retiredOwnedProviders.add(owned);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_retiredOwnedProviders.remove(owned)) {
        owned.dispose();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolveFavoritesProvider(canDepend: true);
    if (_showFavoritesOnly) {
      _ensureFavoritesLoadedIfIdle();
    }
  }

  @override
  void didUpdateWidget(covariant DisplaySelectionScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.favoritesProvider != oldWidget.favoritesProvider) {
      _resolveFavoritesProvider(canDepend: false);
      if (_showFavoritesOnly) {
        _ensureFavoritesLoadedIfIdle();
      }
    }
  }

  void _ensureFavoritesLoadedIfIdle() {
    final favorites = _favoritesProvider;
    if (favorites != null &&
        !favorites.isLoaded &&
        !favorites.isLoading &&
        !favorites.hasLoadError) {
      unawaited(favorites.loadFavorites());
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _ownedFavoritesProvider?.dispose();
    _ownedFavoritesProvider = null;
    for (final retired in _retiredOwnedProviders) {
      retired.dispose();
    }
    _retiredOwnedProviders.clear();
    super.dispose();
  }

  bool get _hasActiveFilters =>
      _selectedBrands.isNotEmpty ||
      _selectedColorFilters.isNotEmpty ||
      _selectedSizes.isNotEmpty ||
      _sortOption != SortOption.sizeAsc ||
      _showFavoritesOnly ||
      _showBeta;

  double _sizeValue(DisplayDevice d) {
    final match = RegExp(r'(\d+(\.\d+)?)"').firstMatch(d.name);
    if (match == null) {
      return 0;
    }
    return double.tryParse(match.group(1)!) ?? 0;
  }

  int Function(DisplayDevice, DisplayDevice) _comparatorFor(SortOption option) {
    switch (option) {
      case SortOption.defaultOrder:
      case SortOption.nameAsc:
      case SortOption.nameDesc:
      case SortOption.sizeAsc:
        return (a, b) {
          final sizeCompare = _sizeValue(a).compareTo(_sizeValue(b));
          if (sizeCompare != 0) return sizeCompare;
          return a.colors.length.compareTo(b.colors.length);
        };
      case SortOption.sizeDesc:
        return (a, b) {
          final sizeCompare = _sizeValue(b).compareTo(_sizeValue(a));
          if (sizeCompare != 0) return sizeCompare;
          return a.colors.length.compareTo(b.colors.length);
        };
      case SortOption.colorCountAsc:
        return (a, b) {
          final colorCompare = a.colors.length.compareTo(b.colors.length);
          if (colorCompare != 0) return colorCompare;
          return _sizeValue(a).compareTo(_sizeValue(b));
        };
      case SortOption.colorCountDesc:
        return (a, b) {
          final colorCompare = b.colors.length.compareTo(a.colors.length);
          if (colorCompare != 0) return colorCompare;
          return _sizeValue(a).compareTo(_sizeValue(b));
        };
    }
  }

  String? _sizeOf(DisplayDevice d) {
    final match = RegExp(r'(\d+(\.\d+)?)"').firstMatch(d.name);
    return match?.group(0);
  }

  List<String> get _availableSizes {
    final sizes = displays.map(_sizeOf).whereType<String>().toSet().toList();
    sizes.sort((a, b) {
      final da = double.tryParse(a.replaceAll('"', '')) ?? 0;
      final db = double.tryParse(b.replaceAll('"', '')) ?? 0;
      return da.compareTo(db);
    });
    return sizes;
  }

  List<DisplayDevice> get _sortedFilteredDisplays {
    final favorites = _favoritesProvider!;
    final filtered = displays.where((d) {
      final favoriteOk = !_showFavoritesOnly || favorites.isFavorite(d);
      final brandOk =
          _selectedBrands.isEmpty || _selectedBrands.contains(d.brand);
      final colorOk = _selectedColorFilters.isEmpty ||
          _selectedColorFilters.any((c) => c.matches(d));
      final sizeOk =
          _selectedSizes.isEmpty || _selectedSizes.contains(_sizeOf(d));
      final betaOk = _showBeta || !d.isBeta;
      return favoriteOk && brandOk && colorOk && sizeOk && betaOk;
    }).toList();
    filtered.sort(_comparatorFor(_sortOption));
    return filtered;
  }

  Future<void> _onLongPress(
    DisplayDevice display,
    AppLocalizations appLocalizations,
  ) async {
    final provider = _favoritesProvider;
    if (provider == null) return;
    final result = await provider.toggleFavorite(display);
    if (!mounted || !identical(_favoritesProvider, provider)) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    final message = switch (result.status) {
      FavoriteSaveStatus.saved => result.isFavorite
          ? appLocalizations.addedToFavorites(display.name)
          : appLocalizations.removedFromFavorites(display.name),
      FavoriteSaveStatus.timedOut =>
        appLocalizations.favoriteSaveUnconfirmed(display.name),
      FavoriteSaveStatus.failed =>
        appLocalizations.favoriteSaveFailed(display.name),
    };
    messenger?.showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _onTap(BuildContext context, DisplayDevice display) {
    context.read<ColorPaletteProvider>().updateColors(display.colors);
    Navigator.push(
      context,
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) =>
            _LoadingWrapper(
          child: ImageEditor(isExportOnly: false, device: display),
        ),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(opacity: animation, child: child);
        },
        transitionDuration: const Duration(milliseconds: 300),
      ),
    );
  }

  Future<void> _showFilterPanel() async {
    final result = await Navigator.push<_FilterResult>(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _FilterScreen(
          sortOption: _sortOption,
          selectedBrands: _selectedBrands,
          selectedColorFilters: _selectedColorFilters,
          selectedSizes: _selectedSizes,
          showFavoritesOnly: _showFavoritesOnly,
          showBeta: _showBeta,
          availableSizes: _availableSizes,
        ),
      ),
    );
    if (result != null) {
      setState(() {
        _sortOption = result.sortOption;
        _selectedBrands = result.selectedBrands;
        _selectedColorFilters = result.selectedColorFilters;
        _selectedSizes = result.selectedSizes;
        _showFavoritesOnly = result.showFavoritesOnly;
        _showBeta = result.showBeta;
      });
      if (_showFavoritesOnly) {
        _ensureFavoritesLoadedIfIdle();
      }
    }
  }

  Widget _buildEmptyState(AppLocalizations appLocalizations) {
    final favorites = _favoritesProvider!;
    if (_showFavoritesOnly && !favorites.isLoaded) {
      if (!favorites.hasLoadError) {
        return const Center(child: CircularProgressIndicator());
      }
      return Center(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Dimens.spacingXl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.star_border,
                  size: 48,
                  color: mdGrey400,
                ),
                const SizedBox(height: Dimens.spacingM),
                Text(
                  appLocalizations.favoritesLoadFailed,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: colorBlack87,
                    fontSize: Dimens.fontSizeL,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: Dimens.spacingS),
                Text(
                  appLocalizations.favoritesLoadFailedHint,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: grey600,
                    fontSize: Dimens.fontSizeM,
                  ),
                ),
                const SizedBox(height: Dimens.spacingM),
                ElevatedButton(
                  onPressed: favorites.loadFavorites,
                  child: Text(appLocalizations.retry),
                ),
                const SizedBox(height: Dimens.spacingS),
                TextButton(
                  onPressed: () => setState(() => _showFavoritesOnly = false),
                  style: TextButton.styleFrom(foregroundColor: colorAccent),
                  child: Text(appLocalizations.turnOffFavoritesFilter),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final hasAnyFavoriteDisplay = displays.any(favorites.isFavorite);
    if (_showFavoritesOnly && !hasAnyFavoriteDisplay) {
      return Center(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Dimens.spacingXl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.star_border,
                  size: 48,
                  color: mdGrey400,
                ),
                const SizedBox(height: Dimens.spacingM),
                Text(
                  appLocalizations.noFavoritesYet,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: colorBlack87,
                    fontSize: Dimens.fontSizeL,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: Dimens.spacingS),
                Text(
                  appLocalizations.noFavoritesHint,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: grey600,
                    fontSize: Dimens.fontSizeM,
                  ),
                ),
                const SizedBox(height: Dimens.spacingM),
                TextButton(
                  onPressed: () => setState(() => _showFavoritesOnly = false),
                  style: TextButton.styleFrom(foregroundColor: colorAccent),
                  child: Text(appLocalizations.turnOffFavoritesFilter),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Center(
      child: Text(
        appLocalizations.noResultsFound,
        style: const TextStyle(color: mdGrey400, fontSize: Dimens.fontSizeL),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = AppLocalizations.of(context)!;
    if (widget.favoritesProvider == null) {
      _resolveFavoritesProvider(canDepend: true);
    }

    final favorites = _favoritesProvider!;

    return ChangeNotifierProvider<ColorPaletteProvider>.value(
      value: getIt<ColorPaletteProvider>(),
      builder: (context, child) {
        return ListenableBuilder(
          listenable: favorites,
          builder: (context, _) {
            final sortedDisplays = _sortedFilteredDisplays;

            final grouped = <Brand, List<DisplayDevice>>{};
            for (final d in sortedDisplays) {
              grouped.putIfAbsent(d.brand, () => []).add(d);
            }
            final sortedBrands = grouped.keys.toList()
              ..sort((a, b) => a
                  .label(appLocalizations)
                  .compareTo(b.label(appLocalizations)));

            return CommonScaffold(
              index: 0,
              centerTitle: true,
              toolbarHeight: 70,
              actions: [
                IconButton(
                  icon: Semantics(
                    toggled: _showFavoritesOnly,
                    child: Icon(
                      _showFavoritesOnly ? Icons.star : Icons.star_border,
                      color: _showFavoritesOnly ? Colors.amber : colorWhite,
                    ),
                  ),
                  tooltip: appLocalizations.showFavoritesOnly,
                  onPressed: () {
                    setState(() {
                      _showFavoritesOnly = !_showFavoritesOnly;
                    });
                    if (_showFavoritesOnly) {
                      _ensureFavoritesLoadedIfIdle();
                    }
                  },
                ),
                Stack(
                  alignment: Alignment.center,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.tune, color: colorWhite),
                      tooltip: appLocalizations.filters,
                      onPressed: _showFilterPanel,
                    ),
                    if (_hasActiveFilters)
                      Positioned(
                        top: 10,
                        right: 10,
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: Colors.amber,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
              titleWidget: Builder(
                builder: (context) {
                  final double windowWidth = MediaQuery.of(context).size.width;
                  final bool showTitle = windowWidth >= 200;
                  final bool showSubtitle = windowWidth >= 340;
                  if (!showTitle) {
                    return const SizedBox.shrink();
                  }
                  return FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Text(
                          appLocalizations.appName,
                          style: const TextStyle(
                            fontSize: Dimens.fontSizeDisplay,
                            fontWeight: FontWeight.bold,
                            color: colorWhite,
                          ),
                        ),
                        if (showSubtitle) ...[
                          const SizedBox(height: Dimens.spacingS),
                          Text(
                            _selectedBrands.length == 1
                                ? _selectedBrands.first.label(appLocalizations)
                                : appLocalizations.selectDisplayType,
                            style: const TextStyle(
                              fontSize: Dimens.fontSizeL,
                              color: colorWhite,
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
              body: SafeArea(
                top: false,
                bottom: true,
                child: Column(
                  children: [
                    if (_hasActiveFilters)
                      _ActiveFilterChips(
                        selectedBrands: _selectedBrands,
                        selectedColorFilters: _selectedColorFilters,
                        selectedSizes: _selectedSizes,
                        sortOption: _sortOption,
                        showFavoritesOnly: _showFavoritesOnly,
                        showBeta: _showBeta,
                        localizations: appLocalizations,
                        onRemoveBrand: (b) =>
                            setState(() => _selectedBrands.remove(b)),
                        onRemoveColor: (c) =>
                            setState(() => _selectedColorFilters.remove(c)),
                        onRemoveSize: (s) =>
                            setState(() => _selectedSizes.remove(s)),
                        onResetSort: () =>
                            setState(() => _sortOption = SortOption.sizeAsc),
                        onClearFavorites: () =>
                            setState(() => _showFavoritesOnly = false),
                        onClearBeta: () => setState(() => _showBeta = false),
                        onClearAll: () => setState(() {
                          _selectedBrands = {};
                          _selectedColorFilters = {};
                          _selectedSizes = {};
                          _sortOption = SortOption.sizeAsc;
                          _showFavoritesOnly = false;
                          _showBeta = false;
                        }),
                      ),
                    Expanded(
                      child: sortedDisplays.isEmpty
                          ? _buildEmptyState(appLocalizations)
                          : Scrollbar(
                              controller: _scrollController,
                              thumbVisibility: true,
                              child: CustomScrollView(
                                controller: _scrollController,
                                slivers: [
                                  for (final brand in sortedBrands) ...[
                                    SliverToBoxAdapter(
                                      child: Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                            Dimens.spacingMd,
                                            Dimens.spacingMd,
                                            Dimens.spacingMd,
                                            Dimens.spacingS),
                                        child: Text(
                                          brand.label(appLocalizations),
                                          style: const TextStyle(
                                            fontSize: Dimens.fontSizeL,
                                            fontWeight: FontWeight.bold,
                                            color: colorAccent,
                                          ),
                                        ),
                                      ),
                                    ),
                                    SliverPadding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: Dimens.spacingMd),
                                      sliver: SliverGrid(
                                        gridDelegate:
                                            const SliverGridDelegateWithMaxCrossAxisExtent(
                                          maxCrossAxisExtent: 340,
                                          mainAxisSpacing: Dimens.spacingS,
                                          crossAxisSpacing: Dimens.spacingS,
                                          childAspectRatio: 0.75,
                                        ),
                                        delegate: SliverChildBuilderDelegate(
                                          (context, index) {
                                            final display =
                                                grouped[brand]![index];
                                            return DisplayCard.fill(
                                              key: Key(DisplayFavoritesProvider
                                                  .idFor(display)),
                                              display: display,
                                              isSelected: false,
                                              isFavorite:
                                                  favorites.isFavorite(display),
                                              onTap: () =>
                                                  _onTap(context, display),
                                              onLongPress: () => _onLongPress(
                                                  display, appLocalizations),
                                            );
                                          },
                                          childCount: grouped[brand]!.length,
                                        ),
                                      ),
                                    ),
                                  ],
                                  const SliverToBoxAdapter(
                                      child:
                                          SizedBox(height: Dimens.spacingMd)),
                                ],
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _ActiveFilterChips extends StatelessWidget {
  final Set<Brand> selectedBrands;
  final Set<ColorFilter> selectedColorFilters;
  final Set<String> selectedSizes;
  final SortOption sortOption;
  final bool showFavoritesOnly;
  final bool showBeta;
  final AppLocalizations localizations;
  final void Function(Brand) onRemoveBrand;
  final void Function(ColorFilter) onRemoveColor;
  final void Function(String) onRemoveSize;
  final VoidCallback onResetSort;
  final VoidCallback onClearFavorites;
  final VoidCallback onClearBeta;
  final VoidCallback onClearAll;

  const _ActiveFilterChips({
    required this.selectedBrands,
    required this.selectedColorFilters,
    required this.selectedSizes,
    required this.sortOption,
    required this.showFavoritesOnly,
    required this.showBeta,
    required this.localizations,
    required this.onRemoveBrand,
    required this.onRemoveColor,
    required this.onRemoveSize,
    required this.onResetSort,
    required this.onClearFavorites,
    required this.onClearBeta,
    required this.onClearAll,
  });

  @override
  Widget build(BuildContext context) {
    final chips = <Widget>[];

    if (sortOption != SortOption.sizeAsc) {
      chips.add(_chip(sortOption.label(localizations), onResetSort));
    }
    if (showFavoritesOnly) {
      chips.add(_chip(localizations.favorites, onClearFavorites));
    }
    for (final b in selectedBrands) {
      chips.add(_chip(b.label(localizations), () => onRemoveBrand(b)));
    }
    for (final c in selectedColorFilters) {
      chips.add(_chip(c.label(localizations), () => onRemoveColor(c)));
    }
    for (final s in selectedSizes) {
      chips.add(_chip(s, () => onRemoveSize(s)));
    }
    if (showBeta) {
      chips.add(_chip(localizations.betaDisplays, onClearBeta));
    }
    chips.add(
      TextButton(
        onPressed: onClearAll,
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          foregroundColor: colorAccent,
        ),
        child: Text(localizations.clear,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
      ),
    );

    return Container(
      color: const Color(0xFFF5F5F5),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: chips),
      ),
    );
  }

  Widget _chip(String label, VoidCallback onDelete) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ActionChip(
        label: Text(label, style: const TextStyle(fontSize: 12)),
        avatar: const Icon(Icons.close, size: 14, color: colorAccent),
        onPressed: onDelete,
        backgroundColor: colorAccent.withValues(alpha: 0.1),
        labelStyle: const TextStyle(color: colorAccent),
        side: BorderSide(color: colorAccent.withValues(alpha: 0.3)),
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: const EdgeInsets.symmetric(horizontal: 4),
      ),
    );
  }
}

class _FilterScreen extends StatefulWidget {
  final SortOption sortOption;
  final Set<Brand> selectedBrands;
  final Set<ColorFilter> selectedColorFilters;
  final Set<String> selectedSizes;
  final bool showFavoritesOnly;
  final bool showBeta;
  final List<String> availableSizes;

  const _FilterScreen({
    required this.sortOption,
    required this.selectedBrands,
    required this.selectedColorFilters,
    required this.selectedSizes,
    required this.showFavoritesOnly,
    required this.showBeta,
    required this.availableSizes,
  });

  @override
  State<_FilterScreen> createState() => _FilterScreenState();
}

class _FilterScreenState extends State<_FilterScreen> {
  late SortOption _sortOption;
  late Set<Brand> _selectedBrands;
  late Set<ColorFilter> _selectedColorFilters;
  late Set<String> _selectedSizes;
  late bool _showFavoritesOnly;
  late bool _showBeta;
  _FilterCategory _activeCategory = _FilterCategory.sort;

  @override
  void initState() {
    super.initState();
    _sortOption = widget.sortOption;
    _selectedBrands = Set.from(widget.selectedBrands);
    _selectedColorFilters = Set.from(widget.selectedColorFilters);
    _selectedSizes = Set.from(widget.selectedSizes);
    _showFavoritesOnly = widget.showFavoritesOnly;
    _showBeta = widget.showBeta;
  }

  void _clearAll() {
    setState(() {
      _sortOption = SortOption.sizeAsc;
      _selectedBrands = {};
      _selectedColorFilters = {};
      _selectedSizes = {};
      _showFavoritesOnly = false;
      _showBeta = false;
    });
  }

  String _categoryLabel(_FilterCategory cat, AppLocalizations l) {
    switch (cat) {
      case _FilterCategory.sort:
        return l.sortBy;
      case _FilterCategory.brand:
        return l.brand;
      case _FilterCategory.favorites:
        return l.favorites;
      case _FilterCategory.color:
        return l.colors;
      case _FilterCategory.size:
        return l.size;
      case _FilterCategory.beta:
        return l.betaDisplays;
    }
  }

  int _categoryActiveCount(_FilterCategory cat) {
    switch (cat) {
      case _FilterCategory.sort:
        return _sortOption != SortOption.sizeAsc ? 1 : 0;
      case _FilterCategory.brand:
        return _selectedBrands.length;
      case _FilterCategory.favorites:
        return _showFavoritesOnly ? 1 : 0;
      case _FilterCategory.color:
        return _selectedColorFilters.length;
      case _FilterCategory.size:
        return _selectedSizes.length;
      case _FilterCategory.beta:
        return _showBeta ? 1 : 0;
    }
  }

  Widget _buildLeftPanel(AppLocalizations l) {
    return Container(
      color: const Color(0xFFF2F2F2),
      child: ListView(
        children: _FilterCategory.values.map((cat) {
          final isSelected = cat == _activeCategory;
          final count = _categoryActiveCount(cat);
          return InkWell(
            onTap: () => setState(() => _activeCategory = cat),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(
                  horizontal: Dimens.spacingS, vertical: 18),
              decoration: BoxDecoration(
                color: isSelected ? colorWhite : const Color(0xFFF2F2F2),
                border: isSelected
                    ? const Border(
                        left: BorderSide(color: colorAccent, width: 3))
                    : const Border(
                        left: BorderSide(color: Colors.transparent, width: 3)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _categoryLabel(cat, l),
                      style: TextStyle(
                        fontWeight:
                            isSelected ? FontWeight.bold : FontWeight.w500,
                        fontSize: Dimens.fontSizeM,
                        color: isSelected ? colorAccent : colorBlack,
                      ),
                    ),
                  ),
                  if (count > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(
                        color: colorAccent,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '$count',
                        style: const TextStyle(
                          color: colorWhite,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildRightPanelContent(AppLocalizations l) {
    switch (_activeCategory) {
      case _FilterCategory.sort:
        return RadioGroup<SortOption>(
          groupValue: _sortOption,
          onChanged: (val) {
            if (val != null) setState(() => _sortOption = val);
          },
          child: ListView(
            padding: EdgeInsets.zero,
            children: SortOption.values
                .where((o) =>
                    o != SortOption.nameAsc &&
                    o != SortOption.nameDesc &&
                    o != SortOption.defaultOrder)
                .map((option) {
              return RadioListTile<SortOption>(
                value: option,
                title: Text(option.label(l),
                    style: const TextStyle(fontSize: Dimens.fontSizeM)),
              );
            }).toList(),
          ),
        );
      case _FilterCategory.brand:
        return ListView(
          padding: EdgeInsets.zero,
          children: Brand.values.map((brand) {
            final selected = _selectedBrands.contains(brand);
            return CheckboxListTile(
              fillColor: WidgetStateProperty.resolveWith((states) =>
                  states.contains(WidgetState.selected)
                      ? colorAccent
                      : Colors.transparent),
              checkColor: colorWhite,
              side: const BorderSide(color: mdGrey400),
              value: selected,
              title: Text(brand.label(l),
                  style: TextStyle(
                      fontSize: Dimens.fontSizeM,
                      fontWeight:
                          selected ? FontWeight.w600 : FontWeight.normal)),
              controlAffinity: ListTileControlAffinity.leading,
              onChanged: (val) {
                setState(() {
                  if (val == true) {
                    _selectedBrands.add(brand);
                  } else {
                    _selectedBrands.remove(brand);
                  }
                });
              },
            );
          }).toList(),
        );
      case _FilterCategory.favorites:
        return ListView(
          padding: const EdgeInsets.all(Dimens.spacingM),
          children: [
            Material(
              color: const Color(0xFFF8F8F8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(Dimens.radiusM),
                side: const BorderSide(color: Color(0xFFE0E0E0)),
              ),
              clipBehavior: Clip.antiAlias,
              child: SwitchListTile(
                activeTrackColor: colorAccent,
                activeThumbColor: colorWhite,
                value: _showFavoritesOnly,
                title: Text(l.showFavoritesOnly,
                    style: const TextStyle(
                        fontSize: Dimens.fontSizeM,
                        fontWeight: FontWeight.w600)),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(l.showFavoritesOnlySubtitle,
                      style: const TextStyle(
                          fontSize: Dimens.fontSizeS, color: mdGrey400)),
                ),
                onChanged: (val) => setState(() => _showFavoritesOnly = val),
              ),
            ),
          ],
        );
      case _FilterCategory.color:
        return ListView(
          padding: EdgeInsets.zero,
          children: ColorFilter.values.map((c) {
            final selected = _selectedColorFilters.contains(c);
            return CheckboxListTile(
              fillColor: WidgetStateProperty.resolveWith((states) =>
                  states.contains(WidgetState.selected)
                      ? colorAccent
                      : Colors.transparent),
              checkColor: colorWhite,
              side: const BorderSide(color: mdGrey400),
              value: selected,
              title: Text(c.label(l),
                  style: TextStyle(
                      fontSize: Dimens.fontSizeM,
                      fontWeight:
                          selected ? FontWeight.w600 : FontWeight.normal)),
              controlAffinity: ListTileControlAffinity.leading,
              onChanged: (val) {
                setState(() {
                  if (val == true) {
                    _selectedColorFilters.add(c);
                  } else {
                    _selectedColorFilters.remove(c);
                  }
                });
              },
            );
          }).toList(),
        );
      case _FilterCategory.size:
        return ListView(
          padding: EdgeInsets.zero,
          children: widget.availableSizes.map((size) {
            final selected = _selectedSizes.contains(size);
            return CheckboxListTile(
              fillColor: WidgetStateProperty.resolveWith((states) =>
                  states.contains(WidgetState.selected)
                      ? colorAccent
                      : Colors.transparent),
              checkColor: colorWhite,
              side: const BorderSide(color: mdGrey400),
              value: selected,
              title: Text(size,
                  style: TextStyle(
                      fontSize: Dimens.fontSizeM,
                      fontWeight:
                          selected ? FontWeight.w600 : FontWeight.normal)),
              controlAffinity: ListTileControlAffinity.leading,
              onChanged: (val) {
                setState(() {
                  if (val == true) {
                    _selectedSizes.add(size);
                  } else {
                    _selectedSizes.remove(size);
                  }
                });
              },
            );
          }).toList(),
        );
      case _FilterCategory.beta:
        return ListView(
          padding: const EdgeInsets.all(Dimens.spacingM),
          children: [
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFFF8F8F8),
                borderRadius: BorderRadius.circular(Dimens.radiusM),
                border: Border.all(color: const Color(0xFFE0E0E0)),
              ),
              child: SwitchListTile(
                activeTrackColor: colorAccent,
                activeThumbColor: colorWhite,
                value: _showBeta,
                title: Text(l.showBetaDisplays,
                    style: const TextStyle(
                        fontSize: Dimens.fontSizeM,
                        fontWeight: FontWeight.w600)),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(l.showBetaDisplaysTooltip,
                      style: const TextStyle(
                          fontSize: Dimens.fontSizeS, color: mdGrey400)),
                ),
                onChanged: (val) => setState(() => _showBeta = val),
              ),
            ),
          ],
        );
    }
  }

  Widget _buildRightPanel(AppLocalizations l) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
              horizontal: Dimens.spacingM, vertical: Dimens.spacingS),
          decoration: const BoxDecoration(
            border:
                Border(bottom: BorderSide(color: Color(0xFFEEEEEE), width: 1)),
          ),
          child: Text(
            _categoryLabel(_activeCategory, l),
            style: const TextStyle(
              fontSize: Dimens.fontSizeM,
              fontWeight: FontWeight.bold,
              color: colorBlack,
            ),
          ),
        ),
        Expanded(child: _buildRightPanelContent(l)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: colorWhite,
      appBar: AppBar(
        backgroundColor: colorWhite,
        elevation: 1,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: colorBlack),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          l.filters,
          style: const TextStyle(
              color: colorBlack,
              fontWeight: FontWeight.bold,
              fontSize: Dimens.fontSizeL),
        ),
        actions: [
          TextButton(
            onPressed: _clearAll,
            child: Text(
              l.clearAll,
              style: const TextStyle(color: colorAccent),
            ),
          ),
        ],
      ),
      body: Row(
        children: [
          Flexible(flex: 2, child: _buildLeftPanel(l)),
          const VerticalDivider(width: 1, thickness: 1),
          Flexible(flex: 3, child: _buildRightPanel(l)),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(
              horizontal: Dimens.spacingMd, vertical: Dimens.spacingS),
          child: FilledButton(
            style: FilledButton.styleFrom(backgroundColor: colorAccent),
            onPressed: () {
              Navigator.pop(
                context,
                _FilterResult(
                  sortOption: _sortOption,
                  selectedBrands: _selectedBrands,
                  selectedColorFilters: _selectedColorFilters,
                  selectedSizes: _selectedSizes,
                  showFavoritesOnly: _showFavoritesOnly,
                  showBeta: _showBeta,
                ),
              );
            },
            child: Text(l.apply),
          ),
        ),
      ),
    );
  }
}

class _LoadingWrapper extends StatefulWidget {
  final Widget child;
  const _LoadingWrapper({required this.child});

  @override
  State<_LoadingWrapper> createState() => _LoadingWrapperState();
}

class _LoadingWrapperState extends State<_LoadingWrapper> {
  bool _showLoading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(const Duration(milliseconds: 50), () {
        if (mounted) setState(() => _showLoading = false);
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_showLoading) {
      return Scaffold(
        backgroundColor: colorWhite,
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF2196F3)),
              ),
              const SizedBox(height: Dimens.spacingL),
              Text(
                AppLocalizations.of(context)!.loading,
                style: const TextStyle(
                    color: colorBlack, fontSize: Dimens.fontSizeM),
              ),
            ],
          ),
        ),
      );
    }
    return widget.child;
  }
}
