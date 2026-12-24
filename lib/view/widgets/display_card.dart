import 'package:material_ui/material_ui.dart';
import 'package:magicepaperapp/constants/color_constants.dart';
import 'package:magicepaperapp/constants/dimens.dart';
import 'package:magicepaperapp/l10n/app_localizations.dart';
import 'package:magicepaperapp/provider/getitlocator.dart';
import 'package:magicepaperapp/utils/color_util.dart';
import 'package:magicepaperapp/utils/epd/display_device.dart';
import 'package:magicepaperapp/utils/epd/epd.dart';
import 'package:magicepaperapp/utils/epd/waveshare_nfc_display.dart';
import 'package:magicepaperapp/view/widgets/color_dot.dart';

AppLocalizations get appLocalizations => getIt.get<AppLocalizations>();

class DisplayCard extends StatelessWidget {
  final DisplayDevice display;
  final bool isSelected;
  final bool isFavorite;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  final double? width;
  final bool fill;

  static const double _referenceWidth = 300.0;

  const DisplayCard.fill({
    super.key,
    required this.display,
    required this.isSelected,
    required this.onTap,
    this.isFavorite = false,
    this.onLongPress,
  })  : width = null,
        fill = true;

  const DisplayCard.scaled({
    super.key,
    required this.display,
    required this.isSelected,
    required this.onTap,
    required this.width,
    this.isFavorite = false,
    this.onLongPress,
  }) : fill = false;

  @override
  Widget build(BuildContext context) {
    final String driverText;
    final currentDisplay = display;

    if (currentDisplay is Epd) {
      driverText = currentDisplay.driverName;
    } else if (currentDisplay is WaveshareNfcDisplay) {
      driverText = 'Waveshare SDK';
    } else if (currentDisplay.modelId.toUpperCase().startsWith('GD') ||
        currentDisplay.name.toLowerCase().contains('goodisplay')) {
      driverText = 'Goodisplay SDK';
    } else {
      driverText = 'Custom SDK';
    }

    final chips = display.displayChips;

    final double scale =
        fill ? 1.0 : (width! / _referenceWidth).clamp(0.5, 1.0);

    final l10n = AppLocalizations.of(context) ?? appLocalizations;

    final Widget imageArea = ClipRRect(
      borderRadius: BorderRadius.only(
        topLeft: Radius.circular(11 * scale),
        topRight: Radius.circular(11 * scale),
      ),
      child: Container(
        width: double.infinity,
        color: colorWhite,
        child: Stack(
          children: [
            Positioned.fill(
              child: Padding(
                padding: EdgeInsets.all(Dimens.spacingXs * scale),
                child: Image.asset(
                  display.imgPath,
                  fit: BoxFit.contain,
                  height: fill ? 160 : null,
                  errorBuilder: (context, error, stackTrace) {
                    return Center(
                      child: Icon(
                        Icons.display_settings,
                        size: 60 * scale,
                        color: grey400,
                      ),
                    );
                  },
                ),
              ),
            ),
            if (isFavorite)
              Positioned(
                top: Dimens.spacingXs * scale,
                right: Dimens.spacingXs * scale,
                child: Semantics(
                  container: true,
                  label: l10n.favoriteDisplay,
                  child: Container(
                    padding: EdgeInsets.all(Dimens.spacingXs * scale),
                    decoration: BoxDecoration(
                      color: colorWhite.withValues(alpha: 0.92),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.amber.shade400,
                        width: Dimens.borderWidthThin,
                      ),
                    ),
                    child: Icon(
                      Icons.star,
                      size: Dimens.iconSizeS * scale,
                      color: Colors.amber.shade700,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      highlightColor: Colors.black.withAlpha(15),
      borderRadius: BorderRadius.circular(Dimens.radiusXl * scale),
      splashColor: Colors.black.withAlpha(20),
      child: Card(
        color: colorWhite,
        elevation: isSelected ? 4 : 1,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Dimens.radiusXl * scale),
          side: BorderSide(
            color: isSelected ? colorPrimary : grey300,
            width:
                isSelected ? Dimens.borderWidthThick : Dimens.borderWidthThin,
          ),
        ),
        child: Column(
          mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            fill
                ? Expanded(child: imageArea)
                : SizedBox(
                    height: 120 * scale,
                    width: double.infinity,
                    child: imageArea,
                  ),
            Padding(
              padding: EdgeInsets.all(Dimens.spacingM * scale),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    display.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: Dimens.fontSizeL * scale,
                    ),
                  ),
                  SizedBox(height: Dimens.spacingS * scale),
                  if ((chips != null && chips.isNotEmpty) ||
                      display.isBeta) ...[
                    Wrap(
                      spacing: Dimens.spacingXs * scale,
                      runSpacing: Dimens.spacingXs * scale,
                      children: [
                        if (chips != null)
                          ...chips.map((chip) => _buildChip(chip, scale)),
                        if (display.isBeta) _buildBetaChip(scale),
                      ],
                    ),
                    SizedBox(height: Dimens.spacingS * scale),
                  ],
                  Row(
                    children: display.colors
                        .map(
                            (color) => ColorDot(color: color, size: 12 * scale))
                        .toList(),
                  ),
                  SizedBox(height: Dimens.spacingXs * scale),
                  Text(
                    display.colors
                        .map(ColorUtils.getColorDisplayName)
                        .join(', '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: Dimens.fontSizeXs * scale,
                      color: grey500,
                    ),
                  ),
                  SizedBox(height: Dimens.spacingS * scale),
                  if (display is WaveshareNfcDisplay) ...[
                    _buildSpecRow(l10n.skuSpecLabel, display.modelId, scale),
                    _buildSpecRow(l10n.resolutionSpecLabel,
                        '${display.width} × ${display.height}', scale),
                    _buildSpecRow(l10n.sdkSpecLabel, driverText, scale),
                  ] else ...[
                    _buildSpecRow(
                        l10n.displaySpecLabel, display.modelId, scale),
                    _buildSpecRow(l10n.resolutionSpecLabel,
                        '${display.width} × ${display.height}', scale),
                    _buildSpecRow(
                        l10n.displayDriverSpecLabel, driverText, scale),
                  ],
                ],
              ),
            )
          ],
        ),
      ),
    );
  }

  Widget _buildBetaChip(double scale) {
    return Container(
      padding: EdgeInsets.symmetric(
          horizontal: Dimens.spacingS * scale, vertical: 3 * scale),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF3CD),
        borderRadius: BorderRadius.circular(Dimens.radiusXl * scale),
        border: Border.all(
          color: const Color(0xFFE6A817),
          width: 0.8,
        ),
      ),
      child: Text(
        'Beta / Untested',
        style: TextStyle(
          fontSize: 7 * scale,
          fontWeight: FontWeight.w600,
          color: const Color(0xFF8A6200),
        ),
      ),
    );
  }

  Widget _buildChip(String label, double scale) {
    return Container(
      padding: EdgeInsets.symmetric(
          horizontal: Dimens.spacingS * scale, vertical: 3 * scale),
      decoration: BoxDecoration(
        color: colorPrimary.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(Dimens.radiusXl * scale),
        border: Border.all(
          color: colorPrimary.withValues(alpha: 0.3),
          width: 0.8,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 7 * scale,
          fontWeight: FontWeight.w600,
          color: colorPrimary,
        ),
      ),
    );
  }

  Widget _buildSpecRow(String label, String value, double scale) {
    return Padding(
      padding: EdgeInsets.only(bottom: Dimens.spacingXs * scale),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: Dimens.fontSizeXs * scale, color: grey500),
            ),
          ),
          SizedBox(width: Dimens.spacingS * scale),
          Flexible(
            child: Text(
              value,
              style: TextStyle(
                  fontSize: Dimens.fontSizeXs * scale,
                  fontWeight: FontWeight.w500),
              softWrap: true,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }
}
