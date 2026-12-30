import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/generated/overstock_api.dart' as api;
import '../format.dart';
import '../session/session.dart';

final stockSettingsProvider = FutureProvider.autoDispose(
  (ref) => ref.watch(apiProvider).counts.getStockSettings(),
);

/// The open count and the latest ones. The web has the older ones and the results.
final countsProvider = FutureProvider.autoDispose(
  (ref) async => (await ref.watch(apiProvider).counts.listCounts(limit: 10)).items,
);

typedef CountDetail = ({api.Count count, List<api.CountLocation> locations});

final countProvider = FutureProvider.autoDispose.family<CountDetail, String>((ref, id) async {
  final counts = ref.watch(apiProvider).counts;
  final (count, locations) = await (
    counts.getCount(countId: id),
    counts.listCountLocations(countId: id),
  ).wait;
  return (count: count, locations: locations.items);
});

/// Products with stock in the ERP that nobody found in this count, up to the 200 that one page holds.
final notFoundProvider = FutureProvider.autoDispose.family<api.SkuPage, String>(
  (ref, id) => ref.watch(apiProvider).counts.listSkusNotFoundInCount(countId: id, limit: 200),
);

final contentsProvider = FutureProvider.autoDispose.family<api.LocationContents, String>(
  (ref, id) => ref.watch(apiProvider).layout.getLocation(locationId: id),
);

bool isOpen(api.Count count) => count.status == api.CountStatus.open;

/// The next place to visit in walking order, starting again from the first.
api.LocationRef? nextPlace(List<api.CountLocation> places, {String? after}) {
  final index = places.indexWhere((place) => place.location.id == after);
  return [
    ...places.skip(index + 1),
    ...places.take(index < 0 ? 0 : index),
  ].where((place) => !place.visited).firstOrNull?.location;
}

/// A product that can be marked. What is already recorded at a place comes without its barcode.
typedef CountedProduct = ({String id, String code, String name, String? barcode});

CountedProduct productOf(api.Sku sku) =>
    (id: sku.id, code: sku.code, name: sku.name, barcode: sku.barcode);

final _digits = RegExp(r'^\d+$');

/// The same product code can be read with 12 digits and be registered with 13, starting with a zero.
String withoutZeros(String code) =>
    _digits.hasMatch(code) ? code.replaceFirst(RegExp('^0+(?=.)'), '') : code;

/// The products with exactly this SKU or barcode. Two products may share a barcode.
List<CountedProduct> exactly(Iterable<CountedProduct> products, String text) => [
  for (final product in products)
    if (product.code.toLowerCase() == text.toLowerCase() ||
        (product.barcode != null && withoutZeros(product.barcode!) == withoutZeros(text)))
      product,
];

/// "5 × 12, 3 avulsas", or empty without closed boxes.
String formatBoxes(List<api.BoxCount> boxes, int looseUnits) => boxes.isEmpty
    ? ''
    : [
        for (final box in boxes) '${formatNumber(box.count)} × ${formatNumber(box.unitsPerBox)}',
        if (looseUnits > 0) '${formatNumber(looseUnits)} avulsas',
      ].join(', ');

String formatQuantity(List<api.BoxCount> boxes, int looseUnits) {
  final total = boxes.fold(looseUnits, (sum, box) => sum + box.count * box.unitsPerBox);
  final detail = formatBoxes(boxes, looseUnits);
  return '${formatUnits(total)}${detail.isEmpty ? '' : ' ($detail)'}';
}
