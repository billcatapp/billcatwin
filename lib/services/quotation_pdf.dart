import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/quotation.dart';
import '../models/transaction_record.dart';
import 'receipt_printer.dart';

/// A quotation as an A4 PDF, in one of [templates]: its own Standard design
/// (the shop's letterhead, who it is for, the lines and totals with GST
/// shown as part of the prices, the valid-till date, a signature block; long
/// lists flow onto more pages), or one of the A4 bill layouts.
class QuotationPdf {
  static pw.Font? _regular;
  static pw.Font? _bold;

  /// Standard, then the bill layouts as Settings → Printer lists them.
  static const templates = [
    'Standard',
    'Classic',
    'Simple',
    'Modern',
    'GST',
    'Landscape',
  ];

  static final Map<String, String> _previewLogos = {};

  /// [logoPath] made small for the template picker's previews: a large logo
  /// (a phone photo, say) takes seconds to go into each PDF, and a preview
  /// is a small picture. Made once per logo, in the temp folder; the
  /// original when it is already small or can't be read. Printed, saved and
  /// shared quotations always use the original.
  static Future<String> previewLogo(String logoPath) async {
    if (logoPath.isEmpty) return logoPath;
    final made = _previewLogos[logoPath];
    if (made != null && (made == logoPath || File(made).existsSync())) {
      return made;
    }
    var small = logoPath;
    try {
      const side = 240;
      var fits = false;
      final codec = await ui.instantiateImageCodecWithSize(
        await ui.ImmutableBuffer.fromUint8List(
          await File(logoPath).readAsBytes(),
        ),
        getTargetSize: (w, h) {
          fits = w <= side && h <= side;
          if (fits) return ui.TargetImageSize(width: w, height: h);
          return w >= h
              ? const ui.TargetImageSize(width: side)
              : const ui.TargetImageSize(height: side);
        },
      );
      if (!fits) {
        final frame = await codec.getNextFrame();
        final png = await frame.image.toByteData(
          format: ui.ImageByteFormat.png,
        );
        frame.image.dispose();
        if (png != null) {
          final file = File(
            '${Directory.systemTemp.path}${Platform.pathSeparator}'
            'billcat_quotation_logo_${logoPath.hashCode}.png',
          );
          await file.writeAsBytes(
            png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
          );
          small = file.path;
        }
      }
      codec.dispose();
    } catch (_) {}
    _previewLogos[logoPath] = small;
    return small;
  }

  static Future<Uint8List> build(
    Quotation q, {
    String template = 'Standard',
    String logoPath = '',
    String email = '',
    String terms = '',
    String taxLabel = 'GST',
    String currencyCode = 'INR',
    String currencySymbol = '₹',
    String state = '',
    String footer = '',
    double shopRate = 0,
  }) async {
    if (template != 'Standard' && templates.contains(template)) {
      return ReceiptPrinter.buildQuotationPdf(
        _asBill(q),
        quotation: QuotationDetails(
          validTill: DateTime.tryParse(q.validTill) ?? q.createdAt,
          customerGstin: q.to['gstin'] ?? '',
          customerAddress: q.to['address'] ?? '',
        ),
        layout: template,
        storeName: q.from['name'] ?? '',
        storeAddress: q.from['address'] ?? '',
        storePhone: q.from['phone'] ?? '',
        storeEmail: email,
        storeGstin: q.from['gstin'] ?? '',
        storeState: state,
        receiptFooter: footer,
        taxLabel: taxLabel,
        taxRate: _rateText(q, shopRate),
        currencySymbol: currencySymbol,
        storeTerms: terms,
        logoPath: logoPath,
      );
    }
    _regular ??= pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoSans-Regular.ttf'),
    );
    _bold ??= pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoSans-Bold.ttf'),
    );
    final regular = _regular!;
    final bold = _bold!;

    pw.ImageProvider? logo;
    if (logoPath.isNotEmpty) {
      try {
        logo = pw.MemoryImage(await File(logoPath).readAsBytes());
      } catch (_) {}
    }

    const ink = PdfColor.fromInt(0xFF0F172A);
    const muted = PdfColor.fromInt(0xFF64748B);
    const line = PdfColor.fromInt(0xFFE2E8F0);
    const tint = PdfColor.fromInt(0xFFF1F5F9);

    String money(double v) => _money(currencySymbol, v);
    pw.Widget t(
      String text, {
      bool b = false,
      double size = 9,
      PdfColor color = ink,
      pw.TextAlign align = pw.TextAlign.left,
      int? maxLines,
    }) => pw.Text(
      text,
      textAlign: align,
      maxLines: maxLines,
      style: pw.TextStyle(font: b ? bold : regular, fontSize: size, color: color),
    );

    final from = q.from;
    final to = q.to;
    final created = q.createdAt;
    final validTill = DateTime.tryParse(q.validTill);
    final rates = q.gstByRate.keys.toList()..sort();

    pw.Widget detail(String label, String value) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 2),
      child: pw.Row(
        mainAxisSize: pw.MainAxisSize.min,
        children: [
          t('$label  ', color: muted),
          t(value, b: true),
        ],
      ),
    );

    // Letterhead: the shop on the left, the quotation's own details right.
    final header = pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        if (logo != null) ...[
          pw.Container(
            width: 52,
            height: 52,
            child: pw.Image(logo, fit: pw.BoxFit.contain),
          ),
          pw.SizedBox(width: 12),
        ],
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              t(from['name'] ?? '', b: true, size: 15),
              if ((from['address'] ?? '').isNotEmpty) ...[
                pw.SizedBox(height: 3),
                t(from['address']!, color: muted),
              ],
              if ((from['phone'] ?? '').isNotEmpty)
                t('Phone: ${from['phone']}', color: muted),
              if (email.isNotEmpty) t('Email: $email', color: muted),
              if ((from['gstin'] ?? '').isNotEmpty)
                t('GSTIN: ${from['gstin']}', b: true),
            ],
          ),
        ),
        pw.SizedBox(width: 16),
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            t('QUOTATION', b: true, size: 20),
            pw.SizedBox(height: 6),
            detail('Quotation No.', q.number),
            detail('Date', _date(created)),
            if (validTill != null) detail('Valid till', _date(validTill)),
          ],
        ),
      ],
    );

    final party = pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        color: tint,
        borderRadius: pw.BorderRadius.circular(6),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          t('QUOTATION TO', b: true, size: 7.5, color: muted),
          pw.SizedBox(height: 4),
          t(
            (to['name'] ?? '').isEmpty ? 'Customer' : to['name']!,
            b: true,
            size: 11,
          ),
          if ((to['phone'] ?? '').isNotEmpty) t('Phone: ${to['phone']}'),
          if ((to['gstin'] ?? '').isNotEmpty) t('GSTIN: ${to['gstin']}'),
          if ((to['address'] ?? '').isNotEmpty) t(to['address']!),
        ],
      ),
    );

    // The lines, with a GST % column only when the quotation shows GST. A
    // list renamed on the page ('Spare parts') prints as a heading over it.
    final showGst = q.gstOn;
    final listHeading = q.listTitle.trim();
    final heads = [
      '#',
      'Item',
      'Qty',
      'Rate',
      if (showGst) '$taxLabel %',
      'Amount',
    ];
    final widths = <int, pw.TableColumnWidth>{
      0: const pw.FixedColumnWidth(24),
      1: const pw.FlexColumnWidth(5),
      2: const pw.FixedColumnWidth(44),
      3: const pw.FixedColumnWidth(78),
      if (showGst) 4: const pw.FixedColumnWidth(48),
      (showGst ? 5 : 4): const pw.FixedColumnWidth(86),
    };
    pw.Widget cell(String s, {bool b = false, bool right = false}) =>
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
          child: t(
            s,
            b: b,
            align: right ? pw.TextAlign.right : pw.TextAlign.left,
          ),
        );
    final table = pw.Table(
      columnWidths: widths,
      border: const pw.TableBorder(
        horizontalInside: pw.BorderSide(color: line, width: 0.6),
        bottom: pw.BorderSide(color: line, width: 0.6),
      ),
      children: [
        // Repeated at the top of each page a long list flows onto.
        pw.TableRow(
          repeat: true,
          decoration: const pw.BoxDecoration(color: tint),
          children: [
            for (var i = 0; i < heads.length; i++)
              cell(heads[i], b: true, right: i >= 2),
          ],
        ),
        for (var i = 0; i < q.items.length; i++)
          pw.TableRow(
            children: [
              cell('${i + 1}'),
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 5,
                ),
                // Capped, so no single line can grow taller than a page:
                // the table could then never be laid out, and the PDF would
                // never finish.
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    t(q.items[i].name, maxLines: 30),
                    if (q.items[i].sku.isNotEmpty)
                      t(q.items[i].sku, size: 7.5, color: muted, maxLines: 2),
                  ],
                ),
              ),
              cell(_qty(q.items[i].quantity), right: true),
              cell(money(q.items[i].rate), right: true),
              if (showGst) cell('${_rate(q.items[i].taxPercent)}%', right: true),
              cell(money(q.items[i].amount), b: true, right: true),
            ],
          ),
      ],
    );

    pw.Widget totalRow(String label, String value, {bool strong = false}) =>
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 2.5),
          child: pw.Row(
            children: [
              pw.Expanded(
                child: t(label, b: strong, size: strong ? 11 : 9, color: strong ? ink : muted),
              ),
              t(value, b: true, size: strong ? 12 : 9),
            ],
          ),
        );
    final words = currencyCode == 'INR' ? _rupeesInWords(q.total) : '';
    final totals = pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              if (words.isNotEmpty) ...[
                t('Amount in words', size: 7.5, color: muted),
                pw.SizedBox(height: 2),
                t(words, b: true),
                pw.SizedBox(height: 8),
              ],
              if (showGst && rates.isNotEmpty)
                t(
                  'Prices include $taxLabel.',
                  size: 7.5,
                  color: muted,
                ),
            ],
          ),
        ),
        pw.SizedBox(width: 24),
        pw.SizedBox(
          width: 220,
          child: pw.Column(
            children: [
              totalRow(showGst ? 'Subtotal (taxable value)' : 'Subtotal', money(q.subtotal)),
              if (showGst)
                for (final r in rates)
                  totalRow(
                    '$taxLabel ${_rate(r)}% (incl.)',
                    money(q.gstByRate[r]!),
                  ),
              pw.Divider(color: line, thickness: 0.8),
              totalRow('Total', money(q.total), strong: true),
            ],
          ),
        ),
      ],
    );

    final shopName = (from['name'] ?? '').trim();
    final closing = pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.end,
      children: [
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              if (terms.trim().isNotEmpty) ...[
                t('Terms', b: true, size: 8),
                pw.SizedBox(height: 2),
                t(terms.trim(), size: 7.5, color: muted),
                pw.SizedBox(height: 6),
              ],
              t(
                'This is a quotation, not a tax invoice.',
                size: 7.5,
                color: muted,
              ),
            ],
          ),
        ),
        pw.SizedBox(width: 24),
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            if (shopName.isNotEmpty) t('For $shopName', b: true),
            pw.SizedBox(height: 28),
            t('Authorised signatory', size: 8, color: muted),
          ],
        ),
      ],
    );

    final doc = pw.Document(title: 'Quotation ${q.number}');
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(32, 32, 32, 28),
        footer: (ctx) => pw.Align(
          alignment: pw.Alignment.centerRight,
          child: t(
            '${q.number}  ·  Page ${ctx.pageNumber} of ${ctx.pagesCount}',
            size: 7,
            color: muted,
          ),
        ),
        build: (ctx) => [
          header,
          pw.SizedBox(height: 14),
          pw.Divider(color: line, thickness: 0.8),
          pw.SizedBox(height: 10),
          party,
          pw.SizedBox(height: 14),
          if (listHeading.isNotEmpty && listHeading != 'List') ...[
            t(listHeading, b: true, size: 11),
            pw.SizedBox(height: 6),
          ],
          table,
          pw.SizedBox(height: 12),
          totals,
          pw.SizedBox(height: 26),
          closing,
        ],
      ),
    );
    return doc.save();
  }

  /// The quotation the way a bill layout reads a bill: its lines (whole
  /// quantities, as bills have), its total, and the GST inside it, none of
  /// which shows when GST is off.
  static TransactionRecord _asBill(Quotation q) => TransactionRecord(
    id: q.id,
    invoiceNumber: q.number,
    customerName: q.to['name'],
    customerPhone: q.to['phone'],
    items: [
      for (final i in q.items)
        TransactionItem(
          productId: i.productId,
          productName: i.name,
          price: i.rate,
          quantity: i.quantity.round(),
          taxPercent: q.gstOn ? i.taxPercent : 0,
        ),
    ],
    subtotal: q.total,
    discountAmount: 0,
    taxAmount: q.gstAmount,
    total: q.total,
    paymentMethod: '',
    createdAt: q.createdAt,
    gstBilled: q.gstOn,
  );

  /// The rate a bill layout prints beside the GST: the quotation's own when
  /// its lines share one, otherwise the shop's, as bills do; 0 with GST off.
  static String _rateText(Quotation q, double shopRate) {
    if (!q.gstOn) return '0';
    final rates = q.gstByRate.keys.toSet();
    return _rate(rates.length == 1 ? rates.first : shopRate);
  }

  static String _date(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/'
      '${d.month.toString().padLeft(2, '0')}/${d.year}';

  static String _qty(double q) =>
      q == q.roundToDouble() ? q.toInt().toString() : q.toStringAsFixed(2);

  static String _rate(double r) =>
      r == r.roundToDouble() ? r.toInt().toString() : r.toString();

  /// ₹1,23,456.00 for rupees (lakh/crore grouping), $123,456.00 otherwise,
  /// matching how the app writes money.
  static String _money(String symbol, double v) {
    final parts = v.abs().toStringAsFixed(2).split('.');
    final s = parts[0];
    final buf = StringBuffer();
    if (symbol == '₹' && s.length > 3) {
      final head = s.substring(0, s.length - 3);
      for (var i = 0; i < head.length; i++) {
        if (i > 0 && (head.length - i) % 2 == 0) buf.write(',');
        buf.write(head[i]);
      }
      buf.write(',${s.substring(s.length - 3)}');
    } else {
      for (var i = 0; i < s.length; i++) {
        if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
        buf.write(s[i]);
      }
    }
    return '${v < 0 ? '-' : ''}$symbol$buf.${parts[1]}';
  }

  /// 'Rupees Eighteen Thousand Four Hundred Fifty and Twenty Paise Only',
  /// in the Indian system (lakh, crore).
  static String _rupeesInWords(double amount) {
    // Rounded the way the printed figure is, so the two never differ.
    final figure = amount.abs().toStringAsFixed(2).split('.');
    final rupees = int.parse(figure[0]);
    final paise = int.parse(figure[1]);
    final r = rupees == 0 ? 'Zero' : _words(rupees);
    final p = paise == 0 ? '' : ' and ${_words(paise)} Paise';
    return 'Rupees $r$p Only';
  }

  static const _ones = [
    '', 'One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight',
    'Nine', 'Ten', 'Eleven', 'Twelve', 'Thirteen', 'Fourteen', 'Fifteen',
    'Sixteen', 'Seventeen', 'Eighteen', 'Nineteen',
  ];
  static const _tens = [
    '', '', 'Twenty', 'Thirty', 'Forty', 'Fifty', 'Sixty', 'Seventy',
    'Eighty', 'Ninety',
  ];

  static String _words(int n) {
    String under100(int n) => n < 20
        ? _ones[n]
        : [_tens[n ~/ 10], _ones[n % 10]].where((w) => w.isNotEmpty).join(' ');
    String under1000(int n) => [
      if (n >= 100) '${_ones[n ~/ 100]} Hundred',
      if (n % 100 > 0) under100(n % 100),
    ].join(' ');
    final parts = <String>[];
    final crore = n ~/ 10000000;
    final lakh = (n ~/ 100000) % 100;
    final thousand = (n ~/ 1000) % 100;
    final rest = n % 1000;
    if (crore > 0) parts.add('${_words(crore)} Crore');
    if (lakh > 0) parts.add('${under100(lakh)} Lakh');
    if (thousand > 0) parts.add('${under100(thousand)} Thousand');
    if (rest > 0) parts.add(under1000(rest));
    return parts.join(' ');
  }
}
