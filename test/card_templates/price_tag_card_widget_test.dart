import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:magicepaperapp/card_templates/price_tag_card_widget.dart';
import 'package:magicepaperapp/card_templates/price_tag_model.dart';
import 'package:magicepaperapp/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUp(() async {
    GetIt.instance.registerSingleton<AppLocalizations>(
        await AppLocalizations.delegate.load(const Locale('en')));
  });

  tearDown(() => GetIt.instance.reset());

  Future<void> pumpPreview(WidgetTester tester,
      {required String price, required String quantity}) {
    return tester.pumpWidget(MaterialApp(
      home: PriceTagCardWidget(
        data: PriceTagModel(
          productName: 'Tea',
          productDescription: 'Green',
          price: price,
          currency: '₹',
          quantity: quantity,
          barcodeData: '8901234567890',
        ),
      ),
    ));
  }

  testWidgets('a long price stays inside the preview', (tester) async {
    await pumpPreview(tester, price: '1,25,000.00', quantity: '1');

    expect(tester.takeException(), isNull);
    final price = find.text('₹ 1,25,000.00');
    final paragraph = tester.renderObject<RenderParagraph>(price);
    final rect = tester.getRect(price);
    // The whole price is on one line, and only its scale changes.
    expect(
        paragraph.size.width, paragraph.getMaxIntrinsicWidth(double.infinity));
    expect(rect.height, lessThan(paragraph.size.height));
    expect(rect.left, moreOrLessEquals(tester.getRect(find.text('1')).left));
  });

  testWidgets('a long quantity stays inside the preview', (tester) async {
    await pumpPreview(tester,
        price: '9', quantity: 'Pack of 6 bottles, 500 ml');

    expect(tester.takeException(), isNull);
    final quantity = tester
        .renderObject<RenderParagraph>(find.text('Pack of 6 bottles, 500 ml'));
    expect(quantity.maxLines, 1);
    expect(quantity.overflow, TextOverflow.ellipsis);
    expect(quantity.didExceedMaxLines, isTrue);
  });

  testWidgets('a short price keeps its size', (tester) async {
    await pumpPreview(tester, price: '9', quantity: '1');

    final price = find.text('₹ 9');
    expect(tester.getRect(price).size, tester.getSize(price));
    expect(tester.widget<Text>(price).style?.fontSize, 22);
  });
}
