import 'dart:convert';

double _toDouble(Object? v, double fallback) => switch (v) {
  final num n => n.toDouble(),
  final String s => double.tryParse(s) ?? fallback,
  _ => fallback,
};

/// One line of a quotation.
///
/// [rate] is the price per unit with GST already inside it, the way BillCat
/// prices every product, and [taxPercent] is the GST rate the line carries:
/// the product's own rate when it came from Inventory, otherwise the shop's.
class QuotationItem {
  /// The product the line came from (From products), or empty when it was
  /// typed in (Add item).
  final String productId;
  final String name;
  final String sku;
  final double quantity;
  final double rate;
  final double taxPercent;

  const QuotationItem({
    this.productId = '',
    this.name = '',
    this.sku = '',
    this.quantity = 1,
    this.rate = 0,
    this.taxPercent = 0,
  });

  /// What the customer pays for the line, GST included.
  double get amount => quantity * rate;

  /// The GST inside [amount], worked out as bills do (CartProvider's
  /// taxBreakdown): the plain rate percent of the line, so a ₹1,000 line at
  /// 5% holds ₹50 of GST.
  double get gst => amount * taxPercent / 100;

  Map<String, dynamic> toMap() => {
    'productId': productId,
    'name': name,
    'sku': sku,
    'quantity': quantity,
    'rate': rate,
    'taxPercent': taxPercent,
  };

  static QuotationItem fromMap(Map<String, dynamic> m) => QuotationItem(
    productId: (m['productId'] as String?) ?? '',
    name: (m['name'] as String?) ?? '',
    sku: (m['sku'] as String?) ?? '',
    quantity: _toDouble(m['quantity'], 1),
    rate: _toDouble(m['rate'], 0),
    taxPercent: _toDouble(m['taxPercent'], 0),
  );

  QuotationItem copyWith({
    String? productId,
    String? name,
    String? sku,
    double? quantity,
    double? rate,
    double? taxPercent,
  }) => QuotationItem(
    productId: productId ?? this.productId,
    name: name ?? this.name,
    sku: sku ?? this.sku,
    quantity: quantity ?? this.quantity,
    rate: rate ?? this.rate,
    taxPercent: taxPercent ?? this.taxPercent,
  );
}

/// A price quotation for a customer (Utilities → Quotation): kept as a
/// draft while it is written and in the history once printed or saved as
/// a PDF, and synced like bills so every till sees the same quotations.
///
/// Stored one row per quotation with the parties and lines as JSON, the
/// shape purchases use. [from] and [to] are SNAPSHOTS (name, phone, gstin,
/// address): a quotation keeps reading the way it was sent, whatever the
/// shop's or the customer's details say later.
class Quotation {
  final String id;

  /// 'QT-2026-0001'.
  final String number;

  /// [draft] or [issued].
  final String status;

  /// The last day the prices hold, yyyy-MM-dd.
  final String validTill;
  final Map<String, String> from;
  final Map<String, String> to;

  /// The heading over the lines ('List' unless renamed).
  final String listTitle;
  final List<QuotationItem> items;

  /// Whether the quotation shows GST. Off, the prices are the same; the GST
  /// inside them just isn't shown or printed.
  final bool gstOn;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool synced;

  static const String draft = 'draft';
  static const String issued = 'final';

  const Quotation({
    required this.id,
    this.number = '',
    this.status = draft,
    this.validTill = '',
    this.from = const {},
    this.to = const {},
    this.listTitle = 'List',
    this.items = const [],
    this.gstOn = true,
    required this.createdAt,
    required this.updatedAt,
    this.synced = false,
  });

  bool get isDraft => status != issued;

  /// What the customer pays, GST included, as on a bill.
  double get total => items.fold<double>(0, (s, i) => s + i.amount);

  /// The GST inside [total] (0 with GST off).
  double get gstAmount =>
      gstOn ? items.fold<double>(0, (s, i) => s + i.gst) : 0;

  /// [total] less the GST in it: the taxable value.
  double get subtotal => total - gstAmount;

  /// GST per rate, e.g. {5.0: 50.0, 18.0: 360.0}, for lines that carry any.
  Map<double, double> get gstByRate {
    final out = <double, double>{};
    if (!gstOn) return out;
    for (final i in items) {
      if (i.taxPercent <= 0) continue;
      out[i.taxPercent] = (out[i.taxPercent] ?? 0) + i.gst;
    }
    return out;
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'number': number,
    'status': status,
    'valid_till': validTill,
    'from_details': jsonEncode(from),
    'to_details': jsonEncode(to),
    'list_title': listTitle,
    'items': jsonEncode(items.map((i) => i.toMap()).toList()),
    'gst_on': gstOn ? 1 : 0,
    'total': total,
    'created_at': createdAt.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
    'synced': synced ? 1 : 0,
  };

  /// Reads a local row (JSON as text, flags as 1/0) or a cloud row (JSON
  /// already decoded, flags as true/false) alike.
  factory Quotation.fromMap(Map<String, dynamic> m) {
    Object? decoded(Object? raw) {
      if (raw is! String) return raw;
      try {
        return jsonDecode(raw);
      } catch (_) {
        return null;
      }
    }

    Map<String, String> details(Object? raw) {
      final v = decoded(raw);
      if (v is! Map) return const {};
      return {for (final e in v.entries) '${e.key}': '${e.value ?? ''}'};
    }

    // A quotation with an unreadable line still opens, rather than failing
    // the whole list.
    List<QuotationItem> items;
    try {
      items = ((decoded(m['items']) as List?) ?? const [])
          .map(
            (i) => QuotationItem.fromMap(Map<String, dynamic>.from(i as Map)),
          )
          .toList();
    } catch (_) {
      items = const [];
    }
    final created =
        DateTime.tryParse((m['created_at'] as String?) ?? '') ?? DateTime.now();
    return Quotation(
      id: m['id'] as String,
      number: (m['number'] as String?) ?? '',
      status: (m['status'] as String?) ?? draft,
      validTill: (m['valid_till'] as String?) ?? '',
      from: details(m['from_details']),
      to: details(m['to_details']),
      listTitle: (m['list_title'] as String?) ?? 'List',
      items: items,
      gstOn: switch (m['gst_on']) {
        final bool b => b,
        final num n => n != 0,
        _ => true,
      },
      createdAt: created,
      updatedAt: DateTime.tryParse((m['updated_at'] as String?) ?? '') ?? created,
      synced: switch (m['synced']) {
        final bool b => b,
        final num n => n != 0,
        _ => false,
      },
    );
  }

  /// The row as the cloud table takes it: JSON as objects, the flag as a
  /// boolean, plus the owner. Local-only columns (synced, deleted, rev) are
  /// left out, as for every synced table.
  Map<String, dynamic> toCloudRow(String userId) => {
    'id': id,
    'user_id': userId,
    'number': number,
    'status': status,
    'valid_till': validTill,
    'from_details': from,
    'to_details': to,
    'list_title': listTitle,
    'items': items.map((i) => i.toMap()).toList(),
    'gst_on': gstOn,
    'total': total,
    'created_at': createdAt.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
  };

  Quotation copyWith({
    String? number,
    String? status,
    String? validTill,
    Map<String, String>? from,
    Map<String, String>? to,
    String? listTitle,
    List<QuotationItem>? items,
    bool? gstOn,
    DateTime? updatedAt,
  }) => Quotation(
    id: id,
    number: number ?? this.number,
    status: status ?? this.status,
    validTill: validTill ?? this.validTill,
    from: from ?? this.from,
    to: to ?? this.to,
    listTitle: listTitle ?? this.listTitle,
    items: items ?? this.items,
    gstOn: gstOn ?? this.gstOn,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    synced: synced,
  );
}
