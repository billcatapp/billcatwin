import 'product_variant.dart';
import 'transaction_record.dart';

class Product {
  final String id;
  final String name;
  final String description;
  final double price;
  final double buyingPrice;

  /// The product's own tax rate. Zero means "no rate of its own, use the
  /// store-wide one" — which is every ordinary product. A NEGATIVE value
  /// marks the product tax-free: it is sold without tax whatever the store
  /// rate is, for goods that genuinely attract none.
  ///
  /// Zero could not carry that meaning, since it already means "not set",
  /// and a sentinel keeps this out of the database schema and the sync
  /// layer — the column is already a number and a negative one round-trips
  /// untouched.
  final double taxPercent;

  /// Sold without tax, whatever the store charges.
  bool get isTaxFree => taxPercent < 0;

  /// The rate to charge on this product, given the shop's [storeRate].
  /// Everything that prices a product resolves it through here, so the
  /// tax-free case cannot be missed at one of the call sites and quietly
  /// fall back to the store rate.
  double rateWith(double storeRate) =>
      taxPercent < 0 ? 0.0 : (taxPercent > 0 ? taxPercent : storeRate);

  /// HSN/SAC classification code for tax invoices and the GSTR-1 HSN summary.
  /// Empty when not yet classified; the invoice prints an em-dash for those.
  final String hsnCode;
  final String category;
  final String emoji;
  final String sku;
  final int stock;
  final String barcodeNo;

  /// Supplier this stock was last purchased from.
  final String dealerName;

  /// Date this stock was last purchased, as an ISO `yyyy-MM-dd` string
  /// (empty when unknown).
  final String purchaseDate;

  /// Whether this stock's last purchase belongs in the GST purchase report.
  /// True unless switched off when the stock was entered, and on every
  /// product saved before the switch existed. Local-only, like
  /// [purchaseDate]: it describes that same last purchase, and the register
  /// is built from this till's own records.
  final bool gstPurchase;

  /// How [stock] is counted: pcs, kg, box and so on. Only a label; the
  /// stock math is the same whatever it says.
  final String unit;

  const Product({
    required this.id,
    required this.name,
    this.description = '',
    required this.price,
    this.buyingPrice = 0.0,
    this.taxPercent = 0.0,
    this.hsnCode = '',
    required this.category,
    required this.emoji,
    required this.sku,
    required this.stock,
    this.barcodeNo = '',
    this.dealerName = '',
    this.purchaseDate = '',
    this.gstPurchase = true,
    this.unit = 'pcs',
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'description': description,
    'price': price,
    'buying_price': buyingPrice,
    'tax_percent': taxPercent,
    'hsn_code': hsnCode,
    'category': category,
    'emoji': emoji,
    'sku': sku,
    'stock': stock,
    'barcode_no': barcodeNo,
    'dealer_name': dealerName,
    'purchase_date': purchaseDate,
    'gst_purchase': gstPurchase ? 1 : 0,
    'unit': unit,
    'synced': 0,
  };

  static Product fromMap(Map<String, dynamic> m) => Product(
    id: m['id'] as String,
    name: m['name'] as String,
    description: (m['description'] as String?) ?? '',
    price: (m['price'] as num).toDouble(),
    buyingPrice: (m['buying_price'] as num?)?.toDouble() ?? 0.0,
    taxPercent: (m['tax_percent'] as num?)?.toDouble() ?? 0.0,
    hsnCode: (m['hsn_code'] as String?) ?? '',
    category: m['category'] as String,
    emoji: m['emoji'] as String,
    sku: m['sku'] as String,
    stock: m['stock'] as int,
    barcodeNo: (m['barcode_no'] as String?) ?? '',
    dealerName: (m['dealer_name'] as String?) ?? '',
    purchaseDate: (m['purchase_date'] as String?) ?? '',
    gstPurchase: ((m['gst_purchase'] as num?)?.toInt() ?? 1) != 0,
    unit: (m['unit'] as String?) ?? 'pcs',
  );

  Product copyWith({
    int? stock,
    String? description,
    String? barcodeNo,
    String? dealerName,
    String? purchaseDate,
    String? category,
    String? hsnCode,
    bool? gstPurchase,
    String? unit,
  }) => Product(
    id: id,
    name: name,
    description: description ?? this.description,
    price: price,
    buyingPrice: buyingPrice,
    taxPercent: taxPercent,
    hsnCode: hsnCode ?? this.hsnCode,
    category: category ?? this.category,
    emoji: emoji,
    sku: sku,
    stock: stock ?? this.stock,
    barcodeNo: barcodeNo ?? this.barcodeNo,
    dealerName: dealerName ?? this.dealerName,
    purchaseDate: purchaseDate ?? this.purchaseDate,
    gstPurchase: gstPurchase ?? this.gstPurchase,
    unit: unit ?? this.unit,
  );
}

class CartItem {
  final Product product;
  final ProductVariant? variant;
  int quantity;

  CartItem({required this.product, this.variant, this.quantity = 1});

  /// How many of [quantity] are given free (the gift icon by the name):
  /// charged at ₹0, so they add nothing to the bill or its tax, while still
  /// selling and lowering stock.
  int freeQty = 0;

  /// Free units, never more than the line holds (its quantity may have gone
  /// down since).
  /// None on a returned (negative) line.
  int get freeUnits => quantity <= 0 ? 0 : freeQty.clamp(0, quantity);

  /// Piece codes scanned onto this line (Inventory → Print piece labels),
  /// one per piece; fewer than [quantity] when some were added without a
  /// scan. Only the first [quantity] go on the bill.
  final List<String> unitCodes = [];

  /// The piece codes the bill records: never more than the line holds.
  List<String> get billedUnitCodes => quantity <= 0
      ? const []
      : unitCodes.take(quantity).toList();

  /// Every unit on the line is free.
  bool get free => quantity > 0 && freeUnits >= quantity;

  /// The price it sells at, whether or not any is given free.
  double get listPrice => variant?.price ?? product.price;

  double get unitPrice => free ? 0 : listPrice;

  /// The line as it goes on the bill: the charged units at the price, and
  /// the free units as their own ₹0 line beside them.
  List<TransactionItem> billLines(double taxRate) {
    // The charged units take the first piece codes, the free ones the rest.
    final codes = billedUnitCodes;
    final chargedQty = quantity - freeUnits;
    final chargedCodes = chargedQty <= 0
        ? const <String>[]
        : codes.take(chargedQty).toList();
    final freeCodes = codes.skip(chargedCodes.length).toList();
    TransactionItem line(double price, int qty, List<String> unitCodes) => TransactionItem(
      productId: product.id,
      productName: product.name,
      description: product.description,
      price: price,
      quantity: qty,
      variantId: variant?.id,
      variantLabel: variant?.label,
      // Freeze the rate actually charged, so reprinted receipts stay
      // accurate even if the product's or store's rate changes later.
      taxPercent: product.rateWith(taxRate),
      unitCodes: unitCodes,
    );
    final charged = quantity - freeUnits;
    return [
      if (charged != 0 || freeUnits == 0) line(listPrice, charged, chargedCodes),
      if (freeUnits > 0) line(0, freeUnits, freeCodes),
    ];
  }
  /// What the line charges: only the units not given free.
  double get total => listPrice * (quantity - freeUnits);
  String get sku =>
      variant?.sku.isNotEmpty == true ? variant!.sku : product.sku;
  int get stock => variant?.stock ?? product.stock;
  String get displayName =>
      variant != null ? '${product.name} (${variant!.label})' : product.name;

  // Cart line identity: same product with different variants are distinct lines.
  String get lineKey =>
      variant != null ? '${product.id}::${variant!.id}' : product.id;
}
