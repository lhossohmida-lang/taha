/// أسعار تصاميم الموقع حسب معرّف البند في الطلبية:
/// معرّف التصميم نفسه، و`<معرّف>~p<ترتيب>` لقطعة من قطع الإطلالة.
Map<String, double> webPrices(Map<String, Map<String, dynamic>> looks) {
  final prices = <String, double>{};
  for (final entry in looks.entries) {
    final price = entry.value['price'];
    if (price is num && price > 0) prices[entry.key] = price.toDouble();

    // نفس ترتيب الموقع: القطع بلا اسم تُتجاهل قبل الترقيم.
    final pieces = (entry.value['pieces'] as List? ?? const [])
        .whereType<Map>()
        .where((p) => '${p['name'] ?? ''}'.isNotEmpty)
        .toList();
    for (var i = 0; i < pieces.length; i++) {
      final piece = pieces[i]['price'];
      if (piece is num && piece > 0) {
        prices['${entry.key}~p$i'] = piece.toDouble();
      }
    }
  }
  return prices;
}
