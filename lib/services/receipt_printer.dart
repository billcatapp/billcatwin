import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
export 'package:printing/printing.dart' show Printer;
import '../models/transaction_record.dart';
import 'thermal_logo.dart';
import 'thermal_printer.dart';

/// What turns a bill layout into a quotation: the day its prices hold till,
/// and the customer's GSTIN and address (a bill carries neither). Given one,
/// a layout says Quotation where a bill says Tax Invoice, and leaves out
/// what only a paid bill has — payment mode, amount received, balance,
/// change — and the Ship To box.
class QuotationDetails {
  const QuotationDetails({
    required this.validTill,
    this.customerGstin = '',
    this.customerAddress = '',
  });

  final DateTime validTill;
  final String customerGstin;
  final String customerAddress;
}

class ReceiptPrinter {
  static pw.Font? _regular;
  static pw.Font? _bold;

  /// Load fonts from bundled assets (no network) so first print is instant.
  static Future<void> preWarm() async {
    if (_regular != null) return;
    final r = await rootBundle.load('assets/fonts/NotoSans-Regular.ttf');
    final b = await rootBundle.load('assets/fonts/NotoSans-Bold.ttf');
    _regular = pw.Font.ttf(r);
    _bold    = pw.Font.ttf(b);
  }

  static Future<void> printReceipt(
    TransactionRecord tx, {
    Printer? printer,
    required String storeName,
    required String storeAddress,
    String storePhone = '',
    String storeEmail = '',
    String storeGstin = '',
    required String receiptFooter,
    required String taxLabel,
    required String taxRate,
    required String currencySymbol,
    required String paperSize,
    String orientation = 'Portrait',
    String layout = 'Classic',
    String storeTerms = '',
    String logoPath = '',
  }) async {
    final pdfBytes = await buildPdf(
      tx,
      storeName: storeName,
      storeAddress: storeAddress,
      storePhone: storePhone,
      storeEmail: storeEmail,
      storeGstin: storeGstin,
      receiptFooter: receiptFooter,
      taxLabel: taxLabel,
      taxRate: taxRate,
      currencySymbol: currencySymbol,
      paperSize: paperSize,
      orientation: orientation,
      layout: layout,
      storeTerms: storeTerms,
      logoPath: logoPath,
    );
    // Yield to the event loop so macOS finishes rendering the current frame
    // before the native print panel is presented — prevents spinning cursor.
    await Future.delayed(const Duration(milliseconds: 80));
    await Printing.layoutPdf(
      onLayout: (_) async => pdfBytes,
      name: 'Receipt-${tx.displayInvoice.replaceAll('#', '')}',
    );
  }

  static Future<void> exportPdf(
    TransactionRecord tx, {
    required String storeName,
    required String storeAddress,
    String storePhone = '',
    String storeEmail = '',
    String storeGstin = '',
    required String receiptFooter,
    required String taxLabel,
    required String taxRate,
    required String currencySymbol,
    required String paperSize,
    String orientation = 'Portrait',
    String layout = 'Classic',
    String storeTerms = '',
    String logoPath = '',
  }) async {
    final pdfBytes = await buildPdf(
      tx,
      storeName: storeName,
      storeAddress: storeAddress,
      storePhone: storePhone,
      storeEmail: storeEmail,
      storeGstin: storeGstin,
      receiptFooter: receiptFooter,
      taxLabel: taxLabel,
      taxRate: taxRate,
      currencySymbol: currencySymbol,
      paperSize: paperSize,
      orientation: orientation,
      layout: layout,
      storeTerms: storeTerms,
      logoPath: logoPath,
    );
    await Printing.sharePdf(
      bytes: pdfBytes,
      filename: 'Receipt-${tx.displayInvoice.replaceAll('#', '')}.pdf',
    );
  }

  /// A quotation printed in one of the A4 bill layouts (Classic, Simple,
  /// Modern, GST, Landscape), from [tx] holding its lines and totals the
  /// way a bill holds them. Without [QuotationDetails] those layouts print
  /// bills exactly as before; [buildPdf] never passes any.
  static Future<Uint8List> buildQuotationPdf(
    TransactionRecord tx, {
    required QuotationDetails quotation,
    required String layout,
    required String storeName,
    required String storeAddress,
    String storePhone = '',
    String storeEmail = '',
    String storeGstin = '',
    String storeState = '',
    required String receiptFooter,
    required String taxLabel,
    required String taxRate,
    required String currencySymbol,
    String storeTerms = '',
    String logoPath = '',
  }) {
    switch (layout) {
      case 'Simple':
        return _buildSimplePdf(tx, storeName: storeName, storeAddress: storeAddress, storePhone: storePhone, storeEmail: storeEmail, storeGstin: storeGstin, receiptFooter: receiptFooter, taxLabel: taxLabel, taxRate: taxRate, currencySymbol: currencySymbol, storeTerms: storeTerms, logoPath: logoPath, quotation: quotation);
      case 'Modern':
        return _buildModern4Pdf(tx, storeName: storeName, storeAddress: storeAddress, storePhone: storePhone, storeEmail: storeEmail, storeGstin: storeGstin, receiptFooter: receiptFooter, taxLabel: taxLabel, taxRate: taxRate, currencySymbol: currencySymbol, storeTerms: storeTerms, logoPath: logoPath, quotation: quotation);
      case 'GST':
        return _buildGstPdf(tx, storeName: storeName, storeAddress: storeAddress, storePhone: storePhone, storeEmail: storeEmail, storeGstin: storeGstin, receiptFooter: receiptFooter, taxLabel: taxLabel, taxRate: taxRate, currencySymbol: currencySymbol, storeTerms: storeTerms, logoPath: logoPath, quotation: quotation);
      case 'Landscape':
        return _buildLandscapePdf(tx, storeName: storeName, storeAddress: storeAddress, storePhone: storePhone, storeEmail: storeEmail, storeGstin: storeGstin, receiptFooter: receiptFooter, taxLabel: taxLabel, taxRate: taxRate, currencySymbol: currencySymbol, storeTerms: storeTerms, logoPath: logoPath, quotation: quotation);
      default:
        return _buildClassicInvoicePdf(tx, storeName: storeName, storeAddress: storeAddress, storePhone: storePhone, storeEmail: storeEmail, storeGstin: storeGstin, storeState: storeState, receiptFooter: receiptFooter, taxLabel: taxLabel, taxRate: taxRate, currencySymbol: currencySymbol, storeTerms: storeTerms, logoPath: logoPath, quotation: quotation);
    }
  }

  static Future<Uint8List> buildPdf(
    TransactionRecord tx, {
    required String storeName,
    required String storeAddress,
    String storePhone = '',
    String storeEmail = '',
    String storeGstin = '',
    String storeState = '',
    /// Cash actually handed over, when the caller knows it (the receipt
    /// printed right after payment). Null everywhere else: a reprint from
    /// history has no record of it, since only the balance due is stored.
    double? amountTendered,
    required String receiptFooter,
    required String taxLabel,
    required String taxRate,
    required String currencySymbol,
    required String paperSize,
    String orientation = 'Portrait',
    String layout = 'Classic',
    String storeTerms = '',
    String logoPath = '',
    String storeUpiId = '',
    String docType = 'Invoice',
  }) async {
    // Big Total and Paper Saver are drawn from what the thermal printer is
    // sent. Ahead of the footer note below: that receipt carries a return's
    // reason among its own details.
    if (ThermalPrinter.styledLayouts.contains(layout)) {
      try {
        return await _buildThermalStyledPdf(
          tx,
          layout: layout,
          storeName: storeName,
          storeAddress: storeAddress,
          storePhone: storePhone,
          storeGstin: storeGstin,
          receiptFooter: receiptFooter,
          taxLabel: taxLabel,
          taxRate: taxRate,
          currencySymbol: currencySymbol,
          paperSize: paperSize,
          storeUpiId: storeUpiId,
          logoPath: logoPath,
        );
      } catch (e, st) {
        // Could not be drawn: the plain thermal layout, rather than no
        // bill at all. Said only while developing.
        assert(() {
          // ignore: avoid_print
          print('Template "$layout" could not be drawn: $e\n$st');
          return true;
        }());
        layout = 'Theme 1';
      }
    }
    // A return's reason prints just above the footer, which every layout
    // shows, so no layout needs its own copy.
    if (tx.reason.isNotEmpty) {
      receiptFooter = receiptFooter.isEmpty
          ? 'Reason: ${tx.reason}'
          : 'Reason: ${tx.reason}\n$receiptFooter';
    }
    // ── Named-layout routers ──────────────────────────────────────────────
    final _sharedArgs = (
      storeName: storeName, storeAddress: storeAddress,
      storePhone: storePhone, storeEmail: storeEmail, storeGstin: storeGstin,
      storeState: storeState,
      receiptFooter: receiptFooter, taxLabel: taxLabel, taxRate: taxRate,
      currencySymbol: currencySymbol, storeTerms: storeTerms, logoPath: logoPath,
    );

    // The ten Regular templates share one builder.
    if (templateLayouts.contains(layout)) {
      try {
        return await _buildTemplatePdf(
          tx,
          style: layout,
          storeName: storeName,
          storeAddress: storeAddress,
          storePhone: storePhone,
          storeEmail: storeEmail,
          storeGstin: storeGstin,
          storeState: storeState,
          amountTendered: amountTendered,
          receiptFooter: receiptFooter,
          taxLabel: taxLabel,
          taxRate: taxRate,
          currencySymbol: currencySymbol,
          storeTerms: storeTerms,
          logoPath: logoPath,
          storeUpiId: storeUpiId,
          docType: docType,
        );
      } catch (e, st) {
        // Could not be drawn: print the bill the way it printed before the
        // templates, rather than no bill at all. Said only while developing.
        assert(() {
          // ignore: avoid_print
          print('Template "$layout" could not be drawn: $e\n$st');
          return true;
        }());
        if (!const ['Classic', 'Simple', 'Modern'].contains(layout)) {
          layout = 'Classic';
        }
      }
    }

    switch (layout) {
      case 'Classic':
        return _buildClassicInvoicePdf(tx, amountTendered: amountTendered, storeName: _sharedArgs.storeName, storeAddress: _sharedArgs.storeAddress, storePhone: _sharedArgs.storePhone, storeEmail: _sharedArgs.storeEmail, storeGstin: _sharedArgs.storeGstin, storeState: _sharedArgs.storeState, receiptFooter: _sharedArgs.receiptFooter, taxLabel: _sharedArgs.taxLabel, taxRate: _sharedArgs.taxRate, currencySymbol: _sharedArgs.currencySymbol, storeTerms: _sharedArgs.storeTerms, logoPath: _sharedArgs.logoPath);
      case 'Modern':
        return _buildModern4Pdf(tx, storeName: _sharedArgs.storeName, storeAddress: _sharedArgs.storeAddress, storePhone: _sharedArgs.storePhone, storeEmail: _sharedArgs.storeEmail, storeGstin: _sharedArgs.storeGstin, receiptFooter: _sharedArgs.receiptFooter, taxLabel: _sharedArgs.taxLabel, taxRate: _sharedArgs.taxRate, currencySymbol: _sharedArgs.currencySymbol, storeTerms: _sharedArgs.storeTerms, logoPath: _sharedArgs.logoPath);
      case 'GST':
        return _buildGstPdf(tx, storeName: _sharedArgs.storeName, storeAddress: _sharedArgs.storeAddress, storePhone: _sharedArgs.storePhone, storeEmail: _sharedArgs.storeEmail, storeGstin: _sharedArgs.storeGstin, receiptFooter: _sharedArgs.receiptFooter, taxLabel: _sharedArgs.taxLabel, taxRate: _sharedArgs.taxRate, currencySymbol: _sharedArgs.currencySymbol, storeTerms: _sharedArgs.storeTerms, logoPath: _sharedArgs.logoPath);
      case 'Landscape':
        return _buildLandscapePdf(tx, storeName: _sharedArgs.storeName, storeAddress: _sharedArgs.storeAddress, storePhone: _sharedArgs.storePhone, storeEmail: _sharedArgs.storeEmail, storeGstin: _sharedArgs.storeGstin, receiptFooter: _sharedArgs.receiptFooter, taxLabel: _sharedArgs.taxLabel, taxRate: _sharedArgs.taxRate, currencySymbol: _sharedArgs.currencySymbol, storeTerms: _sharedArgs.storeTerms, logoPath: _sharedArgs.logoPath);
      case 'Simple':
        return _buildSimplePdf(tx, storeName: _sharedArgs.storeName, storeAddress: _sharedArgs.storeAddress, storePhone: _sharedArgs.storePhone, storeEmail: _sharedArgs.storeEmail, storeGstin: _sharedArgs.storeGstin, receiptFooter: _sharedArgs.receiptFooter, taxLabel: _sharedArgs.taxLabel, taxRate: _sharedArgs.taxRate, currencySymbol: _sharedArgs.currencySymbol, storeTerms: _sharedArgs.storeTerms, logoPath: _sharedArgs.logoPath);
      case 'Theme 5':
        return _buildDetailedPdf(tx, storeName: _sharedArgs.storeName, storeAddress: _sharedArgs.storeAddress, storePhone: _sharedArgs.storePhone, storeGstin: _sharedArgs.storeGstin, receiptFooter: _sharedArgs.receiptFooter, taxLabel: _sharedArgs.taxLabel, taxRate: _sharedArgs.taxRate, currencySymbol: _sharedArgs.currencySymbol, paperSize: paperSize);
    }

    final doc = pw.Document();
    final _isThermalLayout = layout.startsWith('Theme');
    final isNarrow = paperSize.contains('inch') || _isThermalLayout;
    final isLandscape = (layout == 'Landscape' || orientation == 'Landscape') && !isNarrow;
    final isGst = layout == 'Theme 4';
    final isCompact = layout == 'Simple' || layout == 'Theme 2';
    final isBold = layout == 'Theme 3';
    final isMinimal = false;
    final isElegant = false;
    final isReceiptStyle = false;

    var pageFormat = _pageFormat(paperSize, tx.items.length);
    if (isLandscape) {
      pageFormat = pageFormat.landscape;
    }

    await preWarm();
    final regular = _regular!;
    final bold    = _bold!;

    final double fs = isCompact ? 7.5 : (isNarrow ? 8.5 : paperSize == 'A5' ? 9.0 : 10.0);
    final double titleFs = isNarrow ? 13.0 : paperSize == 'A5' ? 15.0 : 18.0;
    final pw.Widget sep = isMinimal
        ? pw.SizedBox(height: 6)
        : pw.Divider(color: PdfColors.grey400, thickness: isElegant ? 1.0 : 0.5);

    // Receipt Style: narrow content centered on A4
    if (isReceiptStyle) {
      pageFormat = PdfPageFormat.a4;
    }

    doc.addPage(
      pw.Page(
        pageFormat: pageFormat,
        margin: isNarrow
            ? const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 12)
            : const pw.EdgeInsets.all(28),
        build: (_) {
          // Receipt Style wraps content in a centered narrow container
          pw.Widget buildContent() => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            // ── Store header ──────────────────────────────────────────────
            if (isElegant) ...[
              pw.Divider(color: PdfColors.grey600, thickness: 1),
              pw.SizedBox(height: 2),
            ],
            pw.Center(child: pw.Text(storeName,
                style: pw.TextStyle(font: bold, fontSize: titleFs),
                textAlign: pw.TextAlign.center)),
            if (storeAddress.isNotEmpty) ...[
              pw.SizedBox(height: 3),
              pw.Center(child: pw.Text(storeAddress,
                  style: pw.TextStyle(font: regular, fontSize: fs - 1, color: PdfColors.grey600),
                  textAlign: pw.TextAlign.center)),
            ],
            if (storePhone.isNotEmpty) ...[
              pw.SizedBox(height: 2),
              pw.Center(child: pw.Text('Tel: $storePhone',
                  style: pw.TextStyle(font: regular, fontSize: fs - 1, color: PdfColors.grey600))),
            ],
            if (storeEmail.isNotEmpty) ...[
              pw.SizedBox(height: 2),
              pw.Center(child: pw.Text(storeEmail,
                  style: pw.TextStyle(font: regular, fontSize: fs - 1, color: PdfColors.grey600))),
            ],
            if (isGst && storeGstin.isNotEmpty) ...[
              pw.SizedBox(height: 2),
              pw.Center(child: pw.Text('GSTIN: $storeGstin',
                  style: pw.TextStyle(font: regular, fontSize: fs - 1, color: PdfColors.grey700))),
            ],
            pw.SizedBox(height: 6),
            sep,
            pw.SizedBox(height: 5),

            // ── Bill metadata ─────────────────────────────────────────────
            pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
              pw.Text('Bill ${tx.displayInvoice}',
                  style: pw.TextStyle(font: regular, fontSize: fs - 1, color: PdfColors.grey600)),
              pw.Text(_fmt(tx.createdAt),
                  style: pw.TextStyle(font: regular, fontSize: fs - 1, color: PdfColors.grey600)),
            ]),
            if (tx.customerName != null && tx.customerName!.isNotEmpty) ...[
              pw.SizedBox(height: 3),
              pw.Text(
                'Customer: ${tx.customerName}${tx.customerPhone != null && tx.customerPhone!.isNotEmpty ? "  |  ${tx.customerPhone}" : ""}',
                style: pw.TextStyle(font: regular, fontSize: fs - 1, color: PdfColors.grey600),
              ),
            ],
            pw.SizedBox(height: 6),
            sep,
            pw.SizedBox(height: 5),

            // ── Column headers ────────────────────────────────────────────
            pw.Row(children: [
              pw.Expanded(flex: 5, child: pw.Text('ITEM',
                  style: pw.TextStyle(font: bold, fontSize: fs - 1.5, color: PdfColors.grey500))),
              pw.Container(width: 28, child: pw.Text('QTY',
                  textAlign: pw.TextAlign.center,
                  style: pw.TextStyle(font: bold, fontSize: fs - 1.5, color: PdfColors.grey500))),
              pw.Expanded(flex: 2, child: pw.Text('UNIT',
                  textAlign: pw.TextAlign.right,
                  style: pw.TextStyle(font: bold, fontSize: fs - 1.5, color: PdfColors.grey500))),
              pw.Expanded(flex: 2, child: pw.Text('TOTAL',
                  textAlign: pw.TextAlign.right,
                  style: pw.TextStyle(font: bold, fontSize: fs - 1.5, color: PdfColors.grey500))),
            ]),
            pw.SizedBox(height: 4),

            // ── Line items ────────────────────────────────────────────────
            ...tx.items.map((item) => pw.Padding(
                  padding: pw.EdgeInsets.symmetric(vertical: isCompact ? 1.5 : 2.5),
                  child: pw.Row(children: [
                    pw.Expanded(flex: 5, child: pw.Text(item.displayName,
                        style: pw.TextStyle(font: regular, fontSize: fs))),
                    pw.Container(width: 28, child: pw.Text('x${item.quantity}',
                        textAlign: pw.TextAlign.center,
                        style: pw.TextStyle(font: regular, fontSize: fs))),
                    pw.Expanded(flex: 2, child: pw.Text(
                        '$currencySymbol${item.price.toStringAsFixed(2)}',
                        textAlign: pw.TextAlign.right,
                        style: pw.TextStyle(font: regular, fontSize: fs))),
                    pw.Expanded(flex: 2, child: pw.Text(
                        '$currencySymbol${item.total.toStringAsFixed(2)}',
                        textAlign: pw.TextAlign.right,
                        style: pw.TextStyle(font: bold, fontSize: fs))),
                  ]),
                )),

            pw.SizedBox(height: 6),
            sep,
            pw.SizedBox(height: 5),

            // ── Totals ────────────────────────────────────────────────────
            _totalRow('Subtotal', '$currencySymbol${tx.subtotal.toStringAsFixed(2)}', regular, fs),
            if (tx.discountAmount > 0)
              _totalRow('Discount', '-$currencySymbol${tx.discountAmount.toStringAsFixed(2)}', regular, fs,
                  valueColor: PdfColors.green800),
            if (_handRoundOff(tx) > 0)
              _totalRow('Round off', '-$currencySymbol${_handRoundOff(tx).toStringAsFixed(2)}', regular, fs),
            ..._taxRows(tx, taxLabel, taxRate, currencySymbol, regular, fs),
            pw.SizedBox(height: 4),
            pw.Divider(thickness: 1, color: PdfColors.black),
            pw.SizedBox(height: 4),
            pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
              pw.Text('TOTAL', style: pw.TextStyle(font: bold, fontSize: fs + 3)),
              pw.Text('$currencySymbol${tx.total.toStringAsFixed(2)}',
                  style: pw.TextStyle(font: bold, fontSize: fs + 3)),
            ]),
            pw.SizedBox(height: 4),
            _totalRow('Payment', tx.paymentMethod.toUpperCase(), regular, fs),

            // ── GST tax summary table (GST Invoice layout) ────────────────
            if (isGst) ...[
              pw.SizedBox(height: 8),
              sep,
              pw.SizedBox(height: 4),
              pw.Text('Tax Summary',
                  style: pw.TextStyle(font: bold, fontSize: fs - 0.5, color: PdfColors.grey700)),
              pw.SizedBox(height: 4),
              pw.TableHelper.fromTextArray(
                headers: ['HSN/SAC', 'Taxable', 'CGST', 'SGST', 'Total Tax'],
                data: [
                  [
                    '—',
                    '$currencySymbol${tx.subtotal.toStringAsFixed(2)}',
                    '$currencySymbol${(tx.taxAmount / 2).toStringAsFixed(2)}',
                    '$currencySymbol${(tx.taxAmount / 2).toStringAsFixed(2)}',
                    '$currencySymbol${tx.taxAmount.toStringAsFixed(2)}',
                  ]
                ],
                headerStyle: pw.TextStyle(font: bold, fontSize: fs - 1.5, color: PdfColors.white),
                headerDecoration: const pw.BoxDecoration(color: PdfColors.grey700),
                cellStyle: pw.TextStyle(font: regular, fontSize: fs - 1.5),
                cellHeight: 16,
                cellAlignments: {
                  0: pw.Alignment.centerLeft,
                  1: pw.Alignment.centerRight,
                  2: pw.Alignment.centerRight,
                  3: pw.Alignment.centerRight,
                  4: pw.Alignment.centerRight,
                },
                border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
              ),
            ],

            // ── Bold: extra-large total ───────────────────────────────────
            if (isBold) ...[
              pw.SizedBox(height: 6),
              pw.Divider(thickness: 2, color: PdfColors.black),
              pw.SizedBox(height: 4),
              pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
                pw.Text('TOTAL', style: pw.TextStyle(font: bold, fontSize: fs + 8)),
                pw.Text('$currencySymbol${tx.total.toStringAsFixed(2)}',
                    style: pw.TextStyle(font: bold, fontSize: fs + 8)),
              ]),
              pw.Divider(thickness: 2, color: PdfColors.black),
            ],

            pw.SizedBox(height: 12),
            sep,
            pw.SizedBox(height: 8),

            // ── Footer ────────────────────────────────────────────────────
            if (isElegant) pw.Divider(color: PdfColors.grey600, thickness: 1),
            pw.Center(child: pw.Text(receiptFooter,
                style: pw.TextStyle(font: regular, fontSize: fs - 0.5, color: PdfColors.grey600),
                textAlign: pw.TextAlign.center)),
          ]);

          if (isReceiptStyle) {
            return pw.Center(
              child: pw.SizedBox(
                width: 240,
                child: buildContent(),
              ),
            );
          }
          return buildContent();
        },
      ),
    );

    return doc.save();
  }

  // ── Modern (dark header band) ────────────────────────────────────────────
  static Future<Uint8List> _buildModernPdf(TransactionRecord tx, {
    required String storeName, required String storeAddress,
    String storePhone = '', String storeEmail = '', String storeGstin = '',
    required String receiptFooter, required String taxLabel,
    required String taxRate, required String currencySymbol, required String paperSize,
  }) async {
    await preWarm();
    final r = _regular!; final b = _bold!;
    const fs = 9.5;
    final fmt = _pageFormat(paperSize, tx.items.length);
    final doc = pw.Document();
    doc.addPage(pw.Page(pageFormat: fmt == PdfPageFormat.a4 ? fmt : PdfPageFormat.a4, margin: const pw.EdgeInsets.all(0), build: (_) {
      return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
        // Dark header band
        pw.Container(
          color: const PdfColor.fromInt(0xFF2D2D2D),
          padding: const pw.EdgeInsets.symmetric(horizontal: 28, vertical: 18),
          child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text(storeName.isNotEmpty ? storeName : 'Company', style: pw.TextStyle(font: b, fontSize: 20, color: PdfColors.white)),
              if (storeAddress.isNotEmpty) pw.Text(storeAddress, style: pw.TextStyle(font: r, fontSize: fs - 1.5, color: PdfColors.grey300)),
              if (storePhone.isNotEmpty) pw.Text('Tel: $storePhone', style: pw.TextStyle(font: r, fontSize: fs - 1, color: PdfColors.grey300)),
              if (storeGstin.isNotEmpty) pw.Text('GSTIN: $storeGstin', style: pw.TextStyle(font: b, fontSize: fs - 1, color: PdfColors.grey100)),
            ])),
            pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
              pw.Text('INVOICE', style: pw.TextStyle(font: b, fontSize: 16, color: PdfColors.grey300, letterSpacing: 2)),
              pw.SizedBox(height: 4),
              pw.Text(tx.displayInvoice, style: pw.TextStyle(font: b, fontSize: fs, color: PdfColors.white)),
              pw.Text(_fmt(tx.createdAt), style: pw.TextStyle(font: r, fontSize: fs - 1, color: PdfColors.grey300)),
              if (tx.customerName?.isNotEmpty == true) pw.Text(tx.customerName!, style: pw.TextStyle(font: b, fontSize: fs - 0.5, color: PdfColors.white)),
            ]),
          ]),
        ),
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 28, vertical: 20),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
            // Items
            pw.TableHelper.fromTextArray(
              headers: ['ITEM', 'QTY', 'UNIT PRICE', 'TOTAL'],
              data: tx.items.map((i) => [i.displayName, '${i.quantity}', '$currencySymbol${i.price.toStringAsFixed(2)}', '$currencySymbol${i.total.toStringAsFixed(2)}']).toList(),
              headerStyle: pw.TextStyle(font: b, fontSize: fs - 1.5, color: PdfColors.white),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.grey800),
              cellStyle: pw.TextStyle(font: r, fontSize: fs - 0.5),
              cellHeight: 20,
              cellAlignments: {0: pw.Alignment.centerLeft, 1: pw.Alignment.center, 2: pw.Alignment.centerRight, 3: pw.Alignment.centerRight},
              border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
            ),
            pw.SizedBox(height: 16),
            pw.Row(mainAxisAlignment: pw.MainAxisAlignment.end, children: [
              pw.SizedBox(width: 200, child: pw.Column(children: [
                _totalRow('Subtotal', '$currencySymbol${tx.subtotal.toStringAsFixed(2)}', r, fs),
                if (tx.discountAmount > 0) _totalRow('Discount', '-$currencySymbol${tx.discountAmount.toStringAsFixed(2)}', r, fs, valueColor: PdfColors.green800),
                if (_handRoundOff(tx) > 0) _totalRow('Round off', '-$currencySymbol${_handRoundOff(tx).toStringAsFixed(2)}', r, fs),
                ..._taxRows(tx, taxLabel, taxRate, currencySymbol, r, fs),
                pw.Divider(thickness: 1.5, color: const PdfColor.fromInt(0xFF2D2D2D)),
                pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
                  pw.Text('TOTAL', style: pw.TextStyle(font: b, fontSize: fs + 4, color: const PdfColor.fromInt(0xFF2D2D2D))),
                  pw.Text('$currencySymbol${tx.total.toStringAsFixed(2)}', style: pw.TextStyle(font: b, fontSize: fs + 4, color: const PdfColor.fromInt(0xFF2D2D2D))),
                ]),
                pw.SizedBox(height: 2),
                _totalRow('Payment', tx.paymentMethod.toUpperCase(), r, fs),
              ])),
            ]),
            if (receiptFooter.isNotEmpty) ...[
              pw.SizedBox(height: 20),
              pw.Divider(color: PdfColors.grey400, thickness: 0.5),
              pw.Center(child: pw.Text(receiptFooter, style: pw.TextStyle(font: r, fontSize: fs - 1, color: PdfColors.grey600))),
            ],
          ]),
        ),
      ]);
    }));
    return doc.save();
  }

  // ── Professional (two-col header, full borders) ───────────────────────────
  static Future<Uint8List> _buildProfessionalPdf(TransactionRecord tx, {
    required String storeName, required String storeAddress,
    String storePhone = '', String storeEmail = '', String storeGstin = '',
    required String receiptFooter, required String taxLabel,
    required String taxRate, required String currencySymbol, required String paperSize,
  }) async {
    await preWarm();
    final r = _regular!; final b = _bold!;
    const fs = 9.0;
    const grey4 = pw.BorderSide(color: PdfColors.grey400, width: 0.5);
    final doc = pw.Document();
    doc.addPage(pw.Page(pageFormat: PdfPageFormat.a4, margin: const pw.EdgeInsets.all(28), build: (_) {
      return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
        pw.Center(child: pw.Text('INVOICE', style: pw.TextStyle(font: b, fontSize: 18, letterSpacing: 3))),
        pw.SizedBox(height: 12),
        pw.Table(border: const pw.TableBorder(bottom: grey4, verticalInside: grey4),
          columnWidths: const {0: pw.FlexColumnWidth(55), 1: pw.FlexColumnWidth(45)},
          children: [pw.TableRow(children: [
            pw.Padding(padding: const pw.EdgeInsets.all(10), child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text(storeName.isNotEmpty ? storeName : 'Company', style: pw.TextStyle(font: b, fontSize: 13)),
              if (storeAddress.isNotEmpty) ...[pw.SizedBox(height: 2), pw.Text(storeAddress, style: pw.TextStyle(font: r, fontSize: fs - 1, color: PdfColors.grey700))],
              if (storePhone.isNotEmpty) ...[pw.SizedBox(height: 2), pw.Text('Phone: $storePhone', style: pw.TextStyle(font: r, fontSize: fs - 1, color: PdfColors.grey700))],
              if (storeEmail.isNotEmpty) ...[pw.SizedBox(height: 2), pw.Text(storeEmail, style: pw.TextStyle(font: r, fontSize: fs - 1.5, color: PdfColors.grey700))],
              if (storeGstin.isNotEmpty) ...[pw.SizedBox(height: 2), pw.Text('GSTIN: $storeGstin', style: pw.TextStyle(font: b, fontSize: fs - 1))],
            ])),
            pw.Padding(padding: const pw.EdgeInsets.all(10), child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              _tiTotalRow('Invoice No.', tx.displayInvoice, r, fs - 1),
              _tiTotalRow('Date', _fmtDate(tx.createdAt), r, fs - 1),
              _tiTotalRow('Time', _fmtTime(tx.createdAt), r, fs - 1),
              if (tx.customerName?.isNotEmpty == true) _tiTotalRow('Bill To', tx.customerName!, b, fs - 1),
            ])),
          ])],
        ),
        pw.SizedBox(height: 12),
        pw.TableHelper.fromTextArray(
          headers: ['#', 'Item Name', 'Qty', 'Unit Price', 'Amount'],
          data: tx.items.asMap().entries.map((e) => ['${e.key+1}', e.value.displayName, '${e.value.quantity}', '$currencySymbol${e.value.price.toStringAsFixed(2)}', '$currencySymbol${e.value.total.toStringAsFixed(2)}']).toList(),
          headerStyle: pw.TextStyle(font: b, fontSize: fs - 1.5, color: PdfColors.white),
          headerDecoration: const pw.BoxDecoration(color: PdfColors.grey700),
          cellStyle: pw.TextStyle(font: r, fontSize: fs - 0.5),
          cellHeight: 20,
          cellAlignments: {0: pw.Alignment.center, 1: pw.Alignment.centerLeft, 2: pw.Alignment.center, 3: pw.Alignment.centerRight, 4: pw.Alignment.centerRight},
          border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
        ),
        pw.SizedBox(height: 12),
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.end, children: [
          pw.Container(
            width: 220,
            decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey400, width: 0.5)),
            padding: const pw.EdgeInsets.all(10),
            child: pw.Column(children: [
              _totalRow('Subtotal', '$currencySymbol${tx.subtotal.toStringAsFixed(2)}', r, fs),
              if (tx.discountAmount > 0) _totalRow('Discount', '-$currencySymbol${tx.discountAmount.toStringAsFixed(2)}', r, fs, valueColor: PdfColors.green800),
              if (_handRoundOff(tx) > 0) _totalRow('Round off', '-$currencySymbol${_handRoundOff(tx).toStringAsFixed(2)}', r, fs),
              ..._taxRows(tx, taxLabel, taxRate, currencySymbol, r, fs),
              pw.Divider(thickness: 0.5),
              pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
                pw.Text('TOTAL', style: pw.TextStyle(font: b, fontSize: fs + 3)),
                pw.Text('$currencySymbol${tx.total.toStringAsFixed(2)}', style: pw.TextStyle(font: b, fontSize: fs + 3)),
              ]),
              _totalRow('Payment', tx.paymentMethod.toUpperCase(), r, fs),
            ]),
          ),
        ]),
        pw.SizedBox(height: 16),
        if (receiptFooter.isNotEmpty) pw.Center(child: pw.Text(receiptFooter, style: pw.TextStyle(font: r, fontSize: fs - 1, color: PdfColors.grey600))),
      ]);
    }));
    return doc.save();
  }

  // ── Detailed (extra item columns: HSN, discount, tax per item) ────────────
  static Future<Uint8List> _buildDetailedPdf(TransactionRecord tx, {
    required String storeName, required String storeAddress,
    String storePhone = '', String storeGstin = '',
    required String receiptFooter, required String taxLabel,
    required String taxRate, required String currencySymbol, required String paperSize,
  }) async {
    await preWarm();
    final r = _regular!; final b = _bold!;
    final isNarrow = paperSize.contains('inch');
    final double fs = isNarrow ? 7.5 : 8.5;
    final fmt = _pageFormat(paperSize, tx.items.length);
    final taxRateVal = double.tryParse(taxRate) ?? 18.0;
    final doc = pw.Document();
    doc.addPage(pw.Page(pageFormat: isNarrow ? fmt : PdfPageFormat.a4, margin: isNarrow ? const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 10) : const pw.EdgeInsets.all(24), build: (_) {
      return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
        pw.Center(child: pw.Text(storeName.isNotEmpty ? storeName : 'Company', style: pw.TextStyle(font: b, fontSize: isNarrow ? 13 : 16))),
        if (storeAddress.isNotEmpty) pw.Center(child: pw.Text(storeAddress, style: pw.TextStyle(font: r, fontSize: fs - 1, color: PdfColors.grey600))),
        if (storeGstin.isNotEmpty) pw.Center(child: pw.Text('GSTIN: $storeGstin', style: pw.TextStyle(font: b, fontSize: fs - 1))),
        pw.SizedBox(height: 6),
        pw.Divider(color: PdfColors.grey400, thickness: 0.5),
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          pw.Text('Bill: ${tx.displayInvoice}', style: pw.TextStyle(font: r, fontSize: fs - 1, color: PdfColors.grey600)),
          pw.Text(_fmt(tx.createdAt), style: pw.TextStyle(font: r, fontSize: fs - 1, color: PdfColors.grey600)),
        ]),
        if (tx.customerName?.isNotEmpty == true) pw.Text('Customer: ${tx.customerName}', style: pw.TextStyle(font: r, fontSize: fs - 1, color: PdfColors.grey600)),
        pw.SizedBox(height: 6),
        pw.TableHelper.fromTextArray(
          headers: isNarrow ? ['Item', 'Qty', 'Rate', 'Tax', 'Amt'] : ['#', 'Item Name', 'HSN/SAC', 'Qty', 'Rate', 'Disc', 'Tax%', 'Amount'],
          data: isNarrow
              ? tx.items.map((i) => [i.displayName, '${i.quantity}', '$currencySymbol${i.price.toStringAsFixed(2)}', '$currencySymbol${(i.price * i.quantity * taxRateVal / 100).toStringAsFixed(2)}', '$currencySymbol${i.total.toStringAsFixed(2)}']).toList()
              : tx.items.asMap().entries.map((e) => ['${e.key+1}', e.value.displayName, '—', '${e.value.quantity}', '$currencySymbol${e.value.price.toStringAsFixed(2)}', '${currencySymbol}0.00', '$taxRate%', '$currencySymbol${e.value.total.toStringAsFixed(2)}']).toList(),
          headerStyle: pw.TextStyle(font: b, fontSize: fs - 2, color: PdfColors.white),
          headerDecoration: const pw.BoxDecoration(color: PdfColors.grey700),
          cellStyle: pw.TextStyle(font: r, fontSize: fs - 1.5),
          cellHeight: 18,
          cellAlignments: isNarrow
              ? {0: pw.Alignment.centerLeft, 1: pw.Alignment.center, 2: pw.Alignment.centerRight, 3: pw.Alignment.centerRight, 4: pw.Alignment.centerRight}
              : {0: pw.Alignment.center, 1: pw.Alignment.centerLeft, 2: pw.Alignment.center, 3: pw.Alignment.center, 4: pw.Alignment.centerRight, 5: pw.Alignment.centerRight, 6: pw.Alignment.center, 7: pw.Alignment.centerRight},
          border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
        ),
        pw.SizedBox(height: 8),
        pw.Divider(color: PdfColors.grey400, thickness: 0.5),
        _totalRow('Subtotal', '$currencySymbol${tx.subtotal.toStringAsFixed(2)}', r, fs),
        if (tx.discountAmount > 0) _totalRow('Discount', '-$currencySymbol${tx.discountAmount.toStringAsFixed(2)}', r, fs, valueColor: PdfColors.green800),
        if (_handRoundOff(tx) > 0) _totalRow('Round off', '-$currencySymbol${_handRoundOff(tx).toStringAsFixed(2)}', r, fs),
        ..._taxRows(tx, taxLabel, taxRate, currencySymbol, r, fs),
        pw.Divider(thickness: 1, color: PdfColors.black),
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          pw.Text('TOTAL', style: pw.TextStyle(font: b, fontSize: fs + 3)),
          pw.Text('$currencySymbol${tx.total.toStringAsFixed(2)}', style: pw.TextStyle(font: b, fontSize: fs + 3)),
        ]),
        _totalRow('Payment', tx.paymentMethod.toUpperCase(), r, fs),
        pw.SizedBox(height: 8),
        pw.Divider(color: PdfColors.grey400, thickness: 0.5),
        pw.Center(child: pw.Text(receiptFooter, style: pw.TextStyle(font: r, fontSize: fs - 1, color: PdfColors.grey600), textAlign: pw.TextAlign.center)),
      ]);
    }));
    return doc.save();
  }

  // ── Two Column (items split in two columns) ───────────────────────────────
  static Future<Uint8List> _buildTwoColumnPdf(TransactionRecord tx, {
    required String storeName, required String storeAddress,
    String storePhone = '',
    required String receiptFooter, required String taxLabel,
    required String taxRate, required String currencySymbol, required String paperSize,
  }) async {
    await preWarm();
    final r = _regular!; final b = _bold!;
    const fs = 9.0;
    final doc = pw.Document();
    final half = (tx.items.length / 2).ceil();
    final leftItems = tx.items.sublist(0, half);
    final rightItems = tx.items.sublist(half);

    pw.Widget itemList(List<TransactionItem> items) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
      pw.Table(
        border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
        columnWidths: const {0: pw.FlexColumnWidth(3), 1: pw.FixedColumnWidth(24), 2: pw.FlexColumnWidth(2)},
        children: [
          pw.TableRow(decoration: const pw.BoxDecoration(color: PdfColors.grey700), children: [
            for (final h in ['ITEM', 'QTY', 'AMT'])
              pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 3), child: pw.Text(h, style: pw.TextStyle(font: b, fontSize: fs - 2, color: PdfColors.white))),
          ]),
          ...items.map((i) => pw.TableRow(children: [
            pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 3), child: pw.Text(i.displayName, style: pw.TextStyle(font: r, fontSize: fs - 1.5))),
            pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 3), child: pw.Text('${i.quantity}', textAlign: pw.TextAlign.center, style: pw.TextStyle(font: r, fontSize: fs - 1.5))),
            pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 3), child: pw.Text('$currencySymbol${i.total.toStringAsFixed(0)}', textAlign: pw.TextAlign.right, style: pw.TextStyle(font: b, fontSize: fs - 1.5))),
          ])),
        ],
      ),
    ]);

    doc.addPage(pw.Page(pageFormat: PdfPageFormat.a4, margin: const pw.EdgeInsets.all(28), build: (_) {
      return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
        pw.Center(child: pw.Text(storeName.isNotEmpty ? storeName : 'Company', style: pw.TextStyle(font: b, fontSize: 18))),
        if (storeAddress.isNotEmpty) pw.Center(child: pw.Text(storeAddress, style: pw.TextStyle(font: r, fontSize: fs - 1, color: PdfColors.grey600))),
        if (storePhone.isNotEmpty) pw.Center(child: pw.Text('Tel: $storePhone', style: pw.TextStyle(font: r, fontSize: fs - 1, color: PdfColors.grey600))),
        pw.SizedBox(height: 6), pw.Divider(color: PdfColors.grey400, thickness: 0.5), pw.SizedBox(height: 5),
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          pw.Text('Bill ${tx.displayInvoice}', style: pw.TextStyle(font: r, fontSize: fs - 1, color: PdfColors.grey600)),
          pw.Text(_fmt(tx.createdAt), style: pw.TextStyle(font: r, fontSize: fs - 1, color: PdfColors.grey600)),
        ]),
        if (tx.customerName?.isNotEmpty == true) pw.Text('Customer: ${tx.customerName}', style: pw.TextStyle(font: r, fontSize: fs - 1, color: PdfColors.grey600)),
        pw.SizedBox(height: 8),
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Expanded(child: itemList(leftItems)),
          pw.SizedBox(width: 12),
          pw.Expanded(child: rightItems.isNotEmpty ? itemList(rightItems) : pw.SizedBox()),
        ]),
        pw.SizedBox(height: 12), pw.Divider(color: PdfColors.grey400, thickness: 0.5), pw.SizedBox(height: 6),
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.end, children: [
          pw.SizedBox(width: 200, child: pw.Column(children: [
            _totalRow('Subtotal', '$currencySymbol${tx.subtotal.toStringAsFixed(2)}', r, fs),
            if (tx.discountAmount > 0) _totalRow('Discount', '-$currencySymbol${tx.discountAmount.toStringAsFixed(2)}', r, fs, valueColor: PdfColors.green800),
            if (_handRoundOff(tx) > 0) _totalRow('Round off', '-$currencySymbol${_handRoundOff(tx).toStringAsFixed(2)}', r, fs),
            ..._taxRows(tx, taxLabel, taxRate, currencySymbol, r, fs),
            pw.Divider(thickness: 1, color: PdfColors.black),
            pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
              pw.Text('TOTAL', style: pw.TextStyle(font: b, fontSize: fs + 3)),
              pw.Text('$currencySymbol${tx.total.toStringAsFixed(2)}', style: pw.TextStyle(font: b, fontSize: fs + 3)),
            ]),
            _totalRow('Payment', tx.paymentMethod.toUpperCase(), r, fs),
          ])),
        ]),
        if (receiptFooter.isNotEmpty) ...[pw.SizedBox(height: 12), pw.Center(child: pw.Text(receiptFooter, style: pw.TextStyle(font: r, fontSize: fs - 1, color: PdfColors.grey600)))],
      ]);
    }));
    return doc.save();
  }

  // ── Summary (stats box first, then full items) ────────────────────────────
  static Future<Uint8List> _buildSummaryPdf(TransactionRecord tx, {
    required String storeName, required String storeAddress,
    String storePhone = '',
    required String receiptFooter, required String taxLabel,
    required String taxRate, required String currencySymbol, required String paperSize,
  }) async {
    await preWarm();
    final r = _regular!; final b = _bold!;
    const fs = 9.0;
    final totalQty = tx.items.fold<int>(0, (s, i) => s + i.quantity);
    final doc = pw.Document();
    doc.addPage(pw.Page(pageFormat: PdfPageFormat.a4, margin: const pw.EdgeInsets.all(28), build: (_) {
      return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
        pw.Center(child: pw.Text(storeName.isNotEmpty ? storeName : 'Company', style: pw.TextStyle(font: b, fontSize: 18))),
        if (storeAddress.isNotEmpty) pw.Center(child: pw.Text(storeAddress, style: pw.TextStyle(font: r, fontSize: fs - 1, color: PdfColors.grey600))),
        pw.SizedBox(height: 4),
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          pw.Text('Bill ${tx.displayInvoice}', style: pw.TextStyle(font: r, fontSize: fs - 1, color: PdfColors.grey600)),
          pw.Text(_fmt(tx.createdAt), style: pw.TextStyle(font: r, fontSize: fs - 1, color: PdfColors.grey600)),
        ]),
        pw.SizedBox(height: 12),
        // Summary stats boxes
        pw.Table(
          border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
          children: [
            pw.TableRow(decoration: const pw.BoxDecoration(color: PdfColors.grey100), children: [
              for (final item in [('Items', '${tx.items.length}'), ('Total Qty', '$totalQty'), ('Subtotal', '$currencySymbol${tx.subtotal.toStringAsFixed(2)}'), ('Tax', '$currencySymbol${tx.taxAmount.toStringAsFixed(2)}'), ('Total', '$currencySymbol${tx.total.toStringAsFixed(2)}')])
                pw.Padding(padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 8), child: pw.Column(children: [
                  pw.Text(item.$1, style: pw.TextStyle(font: r, fontSize: fs - 2, color: PdfColors.grey600)),
                  pw.SizedBox(height: 2),
                  pw.Text(item.$2, style: pw.TextStyle(font: b, fontSize: fs + 1)),
                ])),
            ]),
          ],
        ),
        pw.SizedBox(height: 12),
        pw.Divider(color: PdfColors.grey400, thickness: 0.5),
        pw.SizedBox(height: 6),
        pw.TableHelper.fromTextArray(
          headers: ['#', 'Item Name', 'Qty', 'Unit Price', 'Amount'],
          data: tx.items.asMap().entries.map((e) => ['${e.key+1}', e.value.displayName, '${e.value.quantity}', '$currencySymbol${e.value.price.toStringAsFixed(2)}', '$currencySymbol${e.value.total.toStringAsFixed(2)}']).toList(),
          headerStyle: pw.TextStyle(font: b, fontSize: fs - 1.5, color: PdfColors.white),
          headerDecoration: const pw.BoxDecoration(color: PdfColors.grey700),
          cellStyle: pw.TextStyle(font: r, fontSize: fs - 0.5),
          cellHeight: 18,
          cellAlignments: {0: pw.Alignment.center, 1: pw.Alignment.centerLeft, 2: pw.Alignment.center, 3: pw.Alignment.centerRight, 4: pw.Alignment.centerRight},
          border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
        ),
        pw.SizedBox(height: 12),
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('Payment: ${tx.paymentMethod.toUpperCase()}', style: pw.TextStyle(font: b, fontSize: fs)),
            if (tx.customerName?.isNotEmpty == true) pw.Text('Customer: ${tx.customerName}', style: pw.TextStyle(font: r, fontSize: fs - 1, color: PdfColors.grey600)),
          ]),
          pw.Container(
            decoration: pw.BoxDecoration(color: PdfColors.grey800, borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6))),
            padding: const pw.EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: pw.Row(children: [
              pw.Text('TOTAL  ', style: pw.TextStyle(font: b, fontSize: fs + 4, color: PdfColors.white)),
              pw.Text('$currencySymbol${tx.total.toStringAsFixed(2)}', style: pw.TextStyle(font: b, fontSize: fs + 4, color: PdfColors.white)),
            ]),
          ),
        ]),
        if (receiptFooter.isNotEmpty) ...[pw.SizedBox(height: 12), pw.Divider(color: PdfColors.grey400, thickness: 0.5), pw.Center(child: pw.Text(receiptFooter, style: pw.TextStyle(font: r, fontSize: fs - 1, color: PdfColors.grey600)))],
      ]);
    }));
    return doc.save();
  }

  // ── Official (government/formal style, two signature blocks) ─────────────
  static Future<Uint8List> _buildOfficialPdf(TransactionRecord tx, {
    required String storeName, required String storeAddress,
    String storePhone = '', String storeGstin = '',
    required String receiptFooter, required String taxLabel,
    required String taxRate, required String currencySymbol,
    String storeTerms = '', required String paperSize,
  }) async {
    await preWarm();
    final r = _regular!; final b = _bold!;
    const fs = 9.0;
    const grey4 = pw.BorderSide(color: PdfColors.grey400, width: 0.5);
    final invoiceNo = tx.displayInvoice;
    final doc = pw.Document();
    doc.addPage(pw.Page(pageFormat: PdfPageFormat.a4, margin: const pw.EdgeInsets.all(28), build: (_) {
      return pw.Container(
        decoration: const pw.BoxDecoration(border: pw.Border(top: grey4, bottom: grey4, left: grey4, right: grey4)),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
          pw.Container(
            decoration: const pw.BoxDecoration(border: pw.Border(bottom: grey4)),
            padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: pw.Row(children: [
              pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Text(storeName.isNotEmpty ? storeName : 'Company', style: pw.TextStyle(font: b, fontSize: 14)),
                if (storeAddress.isNotEmpty) pw.Text(storeAddress, style: pw.TextStyle(font: r, fontSize: fs - 1, color: PdfColors.grey700)),
                if (storePhone.isNotEmpty) pw.Text('Phone: $storePhone', style: pw.TextStyle(font: r, fontSize: fs - 1, color: PdfColors.grey700)),
                if (storeGstin.isNotEmpty) pw.Text('GSTIN: $storeGstin', style: pw.TextStyle(font: b, fontSize: fs - 1)),
              ])),
              pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
                pw.Text('TAX INVOICE', style: pw.TextStyle(font: b, fontSize: 14, letterSpacing: 1)),
                pw.SizedBox(height: 4),
                pw.Text('No.: $invoiceNo', style: pw.TextStyle(font: r, fontSize: fs - 1)),
                pw.Text('Date: ${_fmtDate(tx.createdAt)}', style: pw.TextStyle(font: r, fontSize: fs - 1)),
                pw.Text('ORIGINAL FOR RECIPIENT', style: pw.TextStyle(font: r, fontSize: fs - 2, color: PdfColors.grey600)),
              ]),
            ]),
          ),
          if (tx.customerName?.isNotEmpty == true)
            pw.Container(
              decoration: const pw.BoxDecoration(border: pw.Border(bottom: grey4)),
              padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: pw.Row(children: [
                pw.Text('Consignee/Buyer: ', style: pw.TextStyle(font: b, fontSize: fs - 0.5)),
                pw.Text('${tx.customerName}${tx.customerPhone?.isNotEmpty == true ? "  |  ${tx.customerPhone}" : ""}', style: pw.TextStyle(font: r, fontSize: fs - 0.5)),
              ]),
            ),
          pw.Padding(
            padding: const pw.EdgeInsets.all(0),
            child: pw.TableHelper.fromTextArray(
              headers: ['Sl.', 'Description of Goods', 'HSN/SAC', 'Qty', 'Rate', 'Disc.', 'Amount'],
              data: tx.items.asMap().entries.map((e) => ['${e.key+1}', e.value.displayName, '—', '${e.value.quantity}', '$currencySymbol${e.value.price.toStringAsFixed(2)}', '—', '$currencySymbol${e.value.total.toStringAsFixed(2)}']).toList(),
              headerStyle: pw.TextStyle(font: b, fontSize: fs - 1.5, color: PdfColors.white),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.grey700),
              cellStyle: pw.TextStyle(font: r, fontSize: fs - 0.5),
              cellHeight: 18,
              cellAlignments: {0: pw.Alignment.center, 1: pw.Alignment.centerLeft, 2: pw.Alignment.center, 3: pw.Alignment.center, 4: pw.Alignment.centerRight, 5: pw.Alignment.center, 6: pw.Alignment.centerRight},
              border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
            ),
          ),
          pw.Container(
            decoration: const pw.BoxDecoration(border: pw.Border(top: grey4)),
            padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.end, children: [
              pw.SizedBox(width: 220, child: pw.Column(children: [
                _totalRow('Taxable Value', '$currencySymbol${tx.subtotal.toStringAsFixed(2)}', r, fs - 0.5),
                if (tx.discountAmount > 0) _totalRow('Discount', '-$currencySymbol${tx.discountAmount.toStringAsFixed(2)}', r, fs - 0.5, valueColor: PdfColors.green800),
                if (_handRoundOff(tx) > 0) _totalRow('Round off', '-$currencySymbol${_handRoundOff(tx).toStringAsFixed(2)}', r, fs - 0.5),
                ..._taxRows(tx, taxLabel, taxRate, currencySymbol, r, fs - 0.5),
                pw.Divider(thickness: 1, color: PdfColors.black),
                pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
                  pw.Text('Grand Total', style: pw.TextStyle(font: b, fontSize: fs + 2)),
                  pw.Text('$currencySymbol${tx.total.toStringAsFixed(2)}', style: pw.TextStyle(font: b, fontSize: fs + 2)),
                ]),
              ])),
            ]),
          ),
          pw.Container(
            decoration: const pw.BoxDecoration(border: pw.Border(top: grey4, bottom: grey4)),
            padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: pw.Text('Amount in Words: ${_numberToWords(tx.total)}', style: pw.TextStyle(font: b, fontSize: fs - 1)),
          ),
          pw.Container(
            decoration: const pw.BoxDecoration(border: pw.Border(bottom: grey4)),
            padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: pw.Row(children: [
              pw.Text('Payment Mode: ', style: pw.TextStyle(font: b, fontSize: fs - 0.5)),
              pw.Text(tx.paymentMethod.toUpperCase(), style: pw.TextStyle(font: r, fontSize: fs - 0.5)),
              if (receiptFooter.isNotEmpty) ...[
                pw.Text('    E. & O. E.    ', style: pw.TextStyle(font: r, fontSize: fs - 1, color: PdfColors.grey600)),
                pw.Expanded(child: pw.Text(receiptFooter, style: pw.TextStyle(font: r, fontSize: fs - 1.5, color: PdfColors.grey600))),
              ],
            ]),
          ),
          // Signature blocks
          pw.Table(
            border: const pw.TableBorder(verticalInside: grey4),
            children: [pw.TableRow(children: [
              pw.Padding(padding: const pw.EdgeInsets.all(10), child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Text("Receiver's Seal & Signature:", style: pw.TextStyle(font: b, fontSize: fs - 1, color: PdfColors.grey700)),
                pw.SizedBox(height: 28),
                pw.Text('Name & Signature', style: pw.TextStyle(font: r, fontSize: fs - 2, color: PdfColors.grey500)),
              ])),
              pw.Padding(padding: const pw.EdgeInsets.all(10), child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Text('For: ${storeName.isNotEmpty ? storeName : "Company"}', style: pw.TextStyle(font: b, fontSize: fs - 1, color: PdfColors.grey700)),
                pw.SizedBox(height: 28),
                pw.Center(child: pw.Text('Authorised Signatory', style: pw.TextStyle(font: r, fontSize: fs - 2, color: PdfColors.grey500))),
              ])),
            ])],
          ),
        ]),
      );
    }));
    return doc.save();
  }

  // ── Classic Invoice (Vyapar Classic / Tally Theme layout) ────────────────
  static Future<Uint8List> _buildClassicInvoicePdf(
    TransactionRecord tx, {
    required String storeName,
    required String storeAddress,
    String storePhone = '',
    String storeEmail = '',
    String storeGstin = '',
    String storeState = '',
    double? amountTendered,
    required String receiptFooter,
    required String taxLabel,
    required String taxRate,
    required String currencySymbol,
    String storeTerms = '',
    String logoPath = '',
    QuotationDetails? quotation,
  }) async {
    final q = quotation;
    await preWarm();
    final r = _regular!;
    final b = _bold!;
    pw.ImageProvider? logoImage;
    if (logoPath.isNotEmpty) {
      try {
        final bytes = await File(logoPath).readAsBytes();
        logoImage = pw.MemoryImage(bytes);
      } catch (_) {}
    }
    const fs = 8.5;
    final taxRateVal = double.tryParse(taxRate) ?? 0.0;
    final halfRate   = taxRateVal / 2;
    final cgst       = tx.taxAmount / 2;
    final sgst       = tx.taxAmount / 2;
    final totalQty   = tx.items.fold<int>(0, (s, i) => s + i.quantity);
    final invoiceNo = tx.displayInvoice;
    // What was handed over, and what goes back. Unknown on a reprint, where
    // the bill total is the best the record can offer.
    final received = amountTendered ?? tx.total;
    final changeGiven =
        received - tx.total > 0.005 ? received - tx.total : 0.0;

    const grey4 = pw.BorderSide(color: PdfColors.grey400, width: 0.5);
    const grey6 = pw.BorderSide(color: PdfColors.grey600, width: 0.8);

    pw.Widget tx_(String v, {pw.Font? f, double? s, PdfColor? c,
        pw.TextAlign a = pw.TextAlign.left}) =>
        pw.Text(v, textAlign: a,
            style: pw.TextStyle(font: f ?? r, fontSize: s ?? fs, color: c));

    pw.Widget pd(pw.Widget w, [pw.EdgeInsets? e]) =>
        pw.Padding(
            padding: e ?? const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 3),
            child: w);

    // "Label: Value" detail row used in Invoice Details and totals
    pw.Widget detRow(String lbl, String val) => pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 3),
      child: pw.Row(children: [
        tx_(lbl, s: fs - 1, c: PdfColors.grey700),
        tx_(': ', s: fs - 1, c: PdfColors.grey700),
        pw.Expanded(child: tx_(val, s: fs - 1)),
      ]),
    );

    // Totals right-panel row
    pw.Widget totRow(String lbl, String val, {bool bold = false,
        double? fs2, PdfColor? vc}) => pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
      child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        tx_(lbl, f: bold ? b : r, s: fs2 ?? (fs - 0.5), c: bold ? null : PdfColors.grey700),
        pw.Row(children: [
          tx_(':', f: bold ? b : r, s: fs2 ?? (fs - 0.5), c: bold ? null : PdfColors.grey700),
          pw.SizedBox(width: 6),
          tx_(val, f: bold ? b : r, s: fs2 ?? (fs - 0.5), c: vc),
        ]),
      ]),
    );

    // Items table rows
    final itemRows = tx.items.asMap().entries.map((e) {
      final itemTotal = e.value.price * e.value.quantity;
      final disc = itemTotal * (0.0 / 100);
      return pw.TableRow(children: [
        pd(tx_('${e.key + 1}', a: pw.TextAlign.center, s: fs - 1)),
        pd(tx_(e.value.displayName, f: b, s: fs - 1)),
        pd(tx_('—', a: pw.TextAlign.center, s: fs - 1)),
        pd(tx_('${e.value.quantity}', a: pw.TextAlign.center, s: fs - 1)),
        pd(tx_(e.value.price.toStringAsFixed(2), a: pw.TextAlign.right, s: fs - 1)),
        pd(tx_('${disc.toStringAsFixed(2)} (0%)', a: pw.TextAlign.right, s: fs - 2)),
        pd(tx_(e.value.total.toStringAsFixed(2), f: b, a: pw.TextAlign.right, s: fs - 1)),
      ]);
    }).toList();

    final doc = pw.Document();
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(20),
      build: (_) => pw.Container(
        decoration: pw.BoxDecoration(
          border: pw.Border(top: grey6, bottom: grey6, left: grey6, right: grey6),
        ),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [

          // ── Title ──────────────────────────────────────────────────────
          pw.Container(
            decoration: const pw.BoxDecoration(border: pw.Border(bottom: grey4)),
            padding: const pw.EdgeInsets.symmetric(vertical: 6),
            child: pw.Center(child: tx_(q == null ? 'Tax Invoice' : 'Quotation', f: b, s: fs + 1)),
          ),

          // ── Company info (left) | Invoice details (right) ─────────────
          pw.Table(
            border: const pw.TableBorder(bottom: grey4, verticalInside: grey4),
            columnWidths: const {0: pw.FlexColumnWidth(55), 1: pw.FlexColumnWidth(45)},
            children: [pw.TableRow(children: [
              pw.Padding(
                padding: const pw.EdgeInsets.all(10),
                child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  pw.Container(
                    width: 60, height: 60,
                    decoration: pw.BoxDecoration(
                      color: PdfColors.grey200,
                      border: pw.Border.all(color: PdfColors.grey400, width: 0.5),
                    ),
                    child: logoImage != null
                        ? pw.Image(logoImage, fit: pw.BoxFit.contain)
                        : pw.Center(child: tx_('Image', s: 7, c: PdfColors.grey500)),
                  ),
                  pw.SizedBox(width: 10),
                  pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                    tx_(storeName.isNotEmpty ? storeName : 'Company', f: b, s: 18),
                    pw.SizedBox(height: 3),
                    if (storeAddress.isNotEmpty) ...[
                      tx_(storeAddress, s: fs - 1, c: PdfColors.grey700),
                      pw.SizedBox(height: 2),
                    ],
                    if (storePhone.isNotEmpty) pw.RichText(text: pw.TextSpan(children: [
                      pw.TextSpan(text: 'Phone: ', style: pw.TextStyle(font: r, fontSize: fs - 1, color: PdfColors.grey700)),
                      pw.TextSpan(text: storePhone, style: pw.TextStyle(font: b, fontSize: fs - 1)),
                    ])),
                    if (storeEmail.isNotEmpty) ...[
                      pw.SizedBox(height: 2),
                      pw.RichText(text: pw.TextSpan(children: [
                        pw.TextSpan(text: 'Email: ', style: pw.TextStyle(font: r, fontSize: fs - 1, color: PdfColors.grey700)),
                        pw.TextSpan(text: storeEmail, style: pw.TextStyle(font: b, fontSize: fs - 1)),
                      ])),
                    ],
                    if (storeGstin.isNotEmpty) ...[
                      pw.SizedBox(height: 2),
                      tx_('GSTIN: $storeGstin', f: b, s: fs - 1),
                    ],
                    if (storeState.isNotEmpty) ...[
                      pw.SizedBox(height: 2),
                      tx_('State: $storeState', f: b, s: fs - 1),
                    ],
                  ])),
                ]),
              ),
              pw.Padding(
                padding: const pw.EdgeInsets.all(10),
                child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  detRow(q == null ? 'Invoice No.' : 'Quotation No.', invoiceNo),
                  detRow('Date', _fmtDate(tx.createdAt)),
                  if (q == null) ...[
                    detRow('Time', _fmtTime(tx.createdAt)),
                    detRow('Due Date', _fmtDate(tx.createdAt)),
                  ] else
                    detRow('Valid till', _fmtDate(q.validTill)),
                ]),
              ),
            ])],
          ),

          // ── Bill To (full width) ───────────────────────────────────────
          pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
            pw.Container(
              decoration: pw.BoxDecoration(color: PdfColors.grey200, border: pw.Border(bottom: grey4)),
              padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              child: tx_(q == null ? 'Bill To:' : 'Quotation To:', f: b, s: fs - 0.5),
            ),
            pw.Container(
              decoration: const pw.BoxDecoration(border: pw.Border(bottom: grey4)),
              padding: const pw.EdgeInsets.all(8),
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                tx_(tx.customerName?.isNotEmpty == true ? tx.customerName! : 'Walk-In Customer', s: fs - 1),
                pw.SizedBox(height: 3),
                if (tx.customerPhone != null && tx.customerPhone!.isNotEmpty)
                  tx_('Contact No.: ${tx.customerPhone}', s: fs - 1.5, c: PdfColors.grey700),
                if (q != null && q.customerGstin.isNotEmpty)
                  tx_('GSTIN: ${q.customerGstin}', s: fs - 1.5, c: PdfColors.grey700),
                if (q != null && q.customerAddress.isNotEmpty)
                  tx_(q.customerAddress, s: fs - 1.5, c: PdfColors.grey700),
                pw.SizedBox(height: 6),
              ]),
            ),
          ]),

          // ── Ship To (full width) ───────────────────────────────────────
          if (q == null) pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
            pw.Container(
              decoration: pw.BoxDecoration(color: PdfColors.grey200, border: pw.Border(bottom: grey4)),
              padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              child: tx_('Ship To:', f: b, s: fs - 0.5),
            ),
            pw.Container(
              decoration: const pw.BoxDecoration(border: pw.Border(bottom: grey4)),
              padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: tx_(
                tx.customerName?.isNotEmpty == true ? tx.customerName! : '—',
                s: fs - 1, c: PdfColors.grey700),
            ),
          ]),

          // ── Items table ────────────────────────────────────────────────
          pw.Table(
            border: const pw.TableBorder(
              bottom: grey4, horizontalInside: grey4, verticalInside: grey4,
            ),
            columnWidths: const {
              0: pw.FixedColumnWidth(14),
              1: pw.FlexColumnWidth(3.5),
              2: pw.FixedColumnWidth(40),
              3: pw.FixedColumnWidth(34),
              4: pw.FixedColumnWidth(50),
              5: pw.FixedColumnWidth(58),
              6: pw.FixedColumnWidth(48),
            },
            children: [
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                children: [
                  for (final h in [
                    ('#', pw.TextAlign.center), ('Item name', pw.TextAlign.left),
                    ('HSC/SAC', pw.TextAlign.center), ('Quantity', pw.TextAlign.center),
                    ('Price/unit', pw.TextAlign.right), ('Discount', pw.TextAlign.right),
                    ('Amount', pw.TextAlign.right),
                  ])
                    pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 5),
                      child: tx_(h.$1, f: b, s: fs - 2, a: h.$2),
                    ),
                ],
              ),
              ...itemRows,
              // TOTAL row
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: PdfColors.grey100),
                children: [
                  pw.SizedBox(),
                  pd(tx_('TOTAL', f: b, s: fs - 1)),
                  pw.SizedBox(),
                  pd(tx_('$totalQty', f: b, a: pw.TextAlign.center, s: fs - 1)),
                  pw.SizedBox(),
                  pd(tx_(tx.discountAmount.toStringAsFixed(2),
                      f: b, a: pw.TextAlign.right, s: fs - 1)),
                  pd(tx_(tx.total.toStringAsFixed(2),
                      f: b, a: pw.TextAlign.right, s: fs - 1)),
                ],
              ),
            ],
          ),

          // ── Tax Summary (left) | Totals (right) ───────────────────────
          pw.Table(
            border: const pw.TableBorder(bottom: grey4, verticalInside: grey4),
            columnWidths: const {0: pw.FlexColumnWidth(55), 1: pw.FlexColumnWidth(45)},
            children: [pw.TableRow(children: [
              // Left: merged CGST/SGST tax table + Payment Mode
              pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
                pw.Container(
                  decoration: const pw.BoxDecoration(border: pw.Border(top: grey4)),
                  child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
                    // Merged header row
                    pw.Container(
                      color: PdfColors.grey100,
                      child: pw.Row(children: [
                        pw.Expanded(flex: 12, child: pw.Container(
                          decoration: const pw.BoxDecoration(border: pw.Border(right: grey4)),
                          alignment: pw.Alignment.center,
                          padding: const pw.EdgeInsets.symmetric(horizontal: 2, vertical: 3),
                          child: tx_('HSN/\nSAC', f: b, s: fs - 3, a: pw.TextAlign.center),
                        )),
                        pw.Expanded(flex: 16, child: pw.Container(
                          decoration: const pw.BoxDecoration(border: pw.Border(right: grey4)),
                          alignment: pw.Alignment.center,
                          padding: const pw.EdgeInsets.symmetric(horizontal: 2, vertical: 3),
                          child: tx_('Taxable\namount(₹)', f: b, s: fs - 3, a: pw.TextAlign.center),
                        )),
                        // CGST group
                        pw.Expanded(flex: 24, child: pw.Container(
                          decoration: const pw.BoxDecoration(border: pw.Border(right: grey4)),
                          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
                            pw.Container(
                              decoration: const pw.BoxDecoration(border: pw.Border(bottom: grey4)),
                              padding: const pw.EdgeInsets.symmetric(vertical: 2),
                              child: pw.Center(child: tx_('CGST', f: b, s: fs - 3)),
                            ),
                            pw.Row(children: [
                              pw.Expanded(flex: 11, child: pw.Container(
                                decoration: const pw.BoxDecoration(border: pw.Border(right: grey4)),
                                padding: const pw.EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                                child: tx_('Rate(%)', f: b, s: fs - 3.5, a: pw.TextAlign.center),
                              )),
                              pw.Expanded(flex: 13, child: pw.Padding(
                                padding: const pw.EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                                child: tx_('Amount(₹)', f: b, s: fs - 3.5, a: pw.TextAlign.center),
                              )),
                            ]),
                          ]),
                        )),
                        // SGST group
                        pw.Expanded(flex: 24, child: pw.Container(
                          decoration: const pw.BoxDecoration(border: pw.Border(right: grey4)),
                          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
                            pw.Container(
                              decoration: const pw.BoxDecoration(border: pw.Border(bottom: grey4)),
                              padding: const pw.EdgeInsets.symmetric(vertical: 2),
                              child: pw.Center(child: tx_('SGST', f: b, s: fs - 3)),
                            ),
                            pw.Row(children: [
                              pw.Expanded(flex: 11, child: pw.Container(
                                decoration: const pw.BoxDecoration(border: pw.Border(right: grey4)),
                                padding: const pw.EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                                child: tx_('Rate(%)', f: b, s: fs - 3.5, a: pw.TextAlign.center),
                              )),
                              pw.Expanded(flex: 13, child: pw.Padding(
                                padding: const pw.EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                                child: tx_('Amount(₹)', f: b, s: fs - 3.5, a: pw.TextAlign.center),
                              )),
                            ]),
                          ]),
                        )),
                        // Total Tax Amount
                        pw.Expanded(flex: 15, child: pw.Container(
                          alignment: pw.Alignment.center,
                          padding: const pw.EdgeInsets.symmetric(horizontal: 2, vertical: 3),
                          child: tx_('Total Tax\nAmount(₹)', f: b, s: fs - 3, a: pw.TextAlign.center),
                        )),
                      ]),
                    ),
                    // Data row
                    _taxDataRow(
                      hsn: '—',
                      taxable: tx.subtotal.toStringAsFixed(2),
                      cgstRate: '$halfRate%', cgstAmt: cgst.toStringAsFixed(2),
                      sgstRate: '$halfRate%', sgstAmt: sgst.toStringAsFixed(2),
                      total: tx.taxAmount.toStringAsFixed(2),
                      font: r, fs: fs, grey4: grey4,
                    ),
                    // TOTAL row
                    _taxDataRow(
                      hsn: 'TOTAL',
                      taxable: tx.subtotal.toStringAsFixed(2),
                      cgstRate: '', cgstAmt: cgst.toStringAsFixed(2),
                      sgstRate: '', sgstAmt: sgst.toStringAsFixed(2),
                      total: tx.taxAmount.toStringAsFixed(2),
                      font: b, fs: fs, grey4: grey4, bg: PdfColors.grey100,
                    ),
                  ]),
                ),
                // Payment Mode below tax table
                if (q == null) pw.Container(
                  decoration: const pw.BoxDecoration(border: pw.Border(top: grey4)),
                  padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  child: pw.RichText(text: pw.TextSpan(children: [
                    pw.TextSpan(text: 'Payment Mode: ', style: pw.TextStyle(font: r, fontSize: fs - 1, color: PdfColors.grey700)),
                    pw.TextSpan(text: tx.paymentMethod, style: pw.TextStyle(font: b, fontSize: fs - 1)),
                  ])),
                ),
              ]),
              // Right: Totals breakdown
              pw.Padding(
                padding: const pw.EdgeInsets.all(8),
                child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
                  totRow('Sub Total', tx.subtotal.toStringAsFixed(2)),
                  if (tx.discountAmount > 0)
                    totRow('Discount', tx.discountAmount.toStringAsFixed(2), vc: PdfColors.green800),
                  if (_handRoundOff(tx) > 0)
                    totRow('Round off', '-${_handRoundOff(tx).toStringAsFixed(2)}'),
                  totRow('Tax ($taxRate%)', tx.taxAmount.toStringAsFixed(2)),
                  pw.Divider(thickness: 0.5, color: PdfColors.grey400),
                  totRow('Total', '$currencySymbol ${tx.total.toStringAsFixed(2)}',
                      bold: true, fs2: fs + 0.5),
                  pw.SizedBox(height: 5),
                  tx_(q == null ? 'Invoice Amount In Words :' : 'Amount In Words :', f: b, s: fs - 2, c: PdfColors.grey600),
                  pw.SizedBox(height: 2),
                  tx_(_numberToWords(tx.total), s: fs - 2.5, c: PdfColors.grey600),
                  pw.SizedBox(height: 4),
                  if (q == null) ...[
                    totRow('Received', received.toStringAsFixed(2)),
                    totRow('Balance', '0.00'),
                    if (changeGiven > 0.005)
                      totRow('Change', changeGiven.toStringAsFixed(2),
                          bold: true, vc: PdfColors.green800),
                  ],
                  if (tx.discountAmount > 0)
                    totRow('You Saved', '$currencySymbol ${tx.discountAmount.toStringAsFixed(2)}',
                        bold: true, vc: PdfColors.green800),
                ]),
              ),
            ])],
          ),

          // ── Footer: Description+Bank (left) | Terms+Signatory (right) ──
          pw.Table(
            border: const pw.TableBorder(verticalInside: grey4),
            columnWidths: const {0: pw.FlexColumnWidth(55), 1: pw.FlexColumnWidth(45)},
            children: [pw.TableRow(children: [
              pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
                pw.Container(
                  decoration: const pw.BoxDecoration(border: pw.Border(top: grey4)),
                  padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  child: tx_('Description:', f: b, s: fs - 0.5),
                ),
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: tx_(receiptFooter.isNotEmpty ? receiptFooter : 'Sale Description',
                      s: fs - 1.5, c: PdfColors.grey600),
                ),
                pw.Container(
                  decoration: const pw.BoxDecoration(border: pw.Border(top: grey4)),
                  padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  child: tx_('Bank Details:', f: b, s: fs - 0.5),
                ),
                pw.Padding(
                  padding: const pw.EdgeInsets.all(8),
                  child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                    pw.Container(
                      width: 38, height: 38,
                      decoration: pw.BoxDecoration(
                        color: PdfColors.grey300,
                        border: pw.Border.all(color: PdfColors.grey500, width: 0.5),
                      ),
                      child: pw.Center(child: tx_('QR', s: 7, c: PdfColors.grey600)),
                    ),
                    pw.SizedBox(width: 8),
                    pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                      pw.SizedBox(height: 2),
                      tx_('Bank Name: —', s: fs - 2, c: PdfColors.grey700),
                      pw.SizedBox(height: 2),
                      tx_('Account No.: —', s: fs - 2, c: PdfColors.grey700),
                      pw.SizedBox(height: 2),
                      tx_('IFSC Code: —', s: fs - 2, c: PdfColors.grey700),
                    ]),
                  ]),
                ),
              ]),
              pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
                pw.Container(
                  decoration: const pw.BoxDecoration(border: pw.Border(top: grey4)),
                  padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  child: tx_('Terms & Conditions:', f: b, s: fs - 0.5),
                ),
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: tx_(storeTerms.isNotEmpty ? storeTerms : 'Thanks for doing business with us!',
                      s: fs - 1.5, c: PdfColors.grey600),
                ),
                pw.Container(
                  decoration: const pw.BoxDecoration(border: pw.Border(top: grey4)),
                  padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  child: tx_('For: ${storeName.isNotEmpty ? storeName : "Company"}:', f: b, s: fs - 0.5),
                ),
                pw.Padding(
                  padding: const pw.EdgeInsets.all(8),
                  child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
                    pw.Container(
                      width: 54, height: 46,
                      decoration: pw.BoxDecoration(
                        color: PdfColors.grey200,
                        border: pw.Border.all(color: PdfColors.grey400, width: 0.5),
                      ),
                      child: pw.Center(child: tx_('Image', s: 7, c: PdfColors.grey500)),
                    ),
                    pw.SizedBox(height: 4),
                    tx_('Authorized Signatory', s: fs - 1.5, c: PdfColors.grey600),
                  ]),
                ),
              ]),
            ])],
          ),

        ]),
      ),
    ));
    return doc.save();
  }

  // ── Tax Invoice (A4, Vyapar-style layout) ────────────────────────────────
  static Future<Uint8List> _buildTaxInvoicePdf(
    TransactionRecord tx, {
    required String storeName,
    required String storeAddress,
    String storePhone = '',
    String storeEmail = '',
    String storeGstin = '',
    required String receiptFooter,
    required String taxLabel,
    required String taxRate,
    required String currencySymbol,
    String storeTerms = '',
  }) async {
    await preWarm();
    final regular = _regular!;
    final bold    = _bold!;

    const double fs = 8.5;
    const double headerFs = 13.0;

    final cgst = tx.taxAmount / 2;
    final sgst = tx.taxAmount / 2;
    final halfRate = (double.tryParse(taxRate) ?? 18.0) / 2;
    final totalQty = tx.items.fold<int>(0, (s, i) => s + i.quantity);
    final invoiceNo = tx.displayInvoice;

    final doc = pw.Document();
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (_) {
          // ── Local helpers ──────────────────────────────────────────────
          const grey4 = pw.BorderSide(color: PdfColors.grey400, width: 0.5);
          const grey5 = pw.BorderSide(color: PdfColors.grey500, width: 0.8);

          pw.Widget t(String v, {pw.Font? f, double? s, PdfColor? c, pw.TextAlign a = pw.TextAlign.left}) =>
              pw.Text(v, textAlign: a, style: pw.TextStyle(font: f ?? regular, fontSize: s ?? fs, color: c));

          pw.Widget pad(pw.Widget w, [pw.EdgeInsets? e]) =>
              pw.Padding(padding: e ?? const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4), child: w);

          pw.Widget taxCell(String v, {pw.Font? f, pw.TextAlign a = pw.TextAlign.right}) =>
              pad(t(v, f: f, s: fs - 3, a: a), const pw.EdgeInsets.symmetric(horizontal: 2, vertical: 3));

          pw.Widget detailRow(String lbl, String val) => pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 2.5),
            child: pw.Row(children: [
              pw.SizedBox(width: 62, child: t(lbl, s: fs - 1.5, c: PdfColors.grey600)),
              t(': ', s: fs - 1.5, c: PdfColors.grey600),
              pw.Expanded(child: t(val, f: bold, s: fs - 1.5)),
            ]),
          );

          // Items rows
          final itemRows = [
            ...tx.items.asMap().entries.map((e) => pw.TableRow(children: [
              pad(t('${e.key + 1}', a: pw.TextAlign.center)),
              pad(t(e.value.displayName, s: fs - 0.5)),
              pad(t('—', a: pw.TextAlign.center)),
              pad(t('${e.value.quantity}', a: pw.TextAlign.center)),
              pad(t('$currencySymbol${e.value.price.toStringAsFixed(2)}', a: pw.TextAlign.right)),
              pad(t('${currencySymbol}0.00', a: pw.TextAlign.right)),
              pad(t('$taxRate%', a: pw.TextAlign.center)),
              pad(t('$currencySymbol${e.value.total.toStringAsFixed(2)}', f: bold, a: pw.TextAlign.right)),
            ])),
            pw.TableRow(
              decoration: const pw.BoxDecoration(color: PdfColors.grey100),
              children: [
                pw.SizedBox(),
                pad(t('TOTAL', f: bold)),
                pw.SizedBox(),
                pad(t('$totalQty', f: bold, a: pw.TextAlign.center)),
                pw.SizedBox(), pw.SizedBox(), pw.SizedBox(),
                pad(t('$currencySymbol${tx.subtotal.toStringAsFixed(2)}', f: bold, a: pw.TextAlign.right)),
              ],
            ),
          ];

          const colWidths = {
            0: pw.FixedColumnWidth(18),
            1: pw.FlexColumnWidth(4.0),
            2: pw.FixedColumnWidth(46),
            3: pw.FixedColumnWidth(30),
            4: pw.FixedColumnWidth(52),
            5: pw.FixedColumnWidth(44),
            6: pw.FixedColumnWidth(34),
            7: pw.FixedColumnWidth(52),
          };

          // ── Page ─────────────────────────────────────────────────────────
          return pw.Container(
            decoration: const pw.BoxDecoration(
              border: pw.Border(top: grey5, bottom: grey5, left: grey5, right: grey5),
            ),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [

              // ─ Title ─────────────────────────────────────────────────────
              pw.Container(
                decoration: const pw.BoxDecoration(border: pw.Border(bottom: grey4)),
                padding: const pw.EdgeInsets.symmetric(vertical: 7),
                child: pw.Center(child: t('Tax Invoice', f: bold, s: 14)),
              ),

              // ─ Company header (logo + info | invoice details) ─────────────
              pw.Table(
                border: const pw.TableBorder(
                  bottom: grey4,
                  verticalInside: grey4,
                ),
                columnWidths: const {0: pw.FlexColumnWidth(58), 1: pw.FlexColumnWidth(42)},
                children: [
                  pw.TableRow(children: [
                    // Logo + company
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(10),
                      child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                        pw.Container(
                          width: 52, height: 52,
                          decoration: pw.BoxDecoration(
                            border: pw.Border.all(color: PdfColors.grey300, width: 0.5),
                            color: PdfColors.grey100,
                          ),
                          child: pw.Center(child: t('Image', s: 7, c: PdfColors.grey500)),
                        ),
                        pw.SizedBox(width: 10),
                        pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                          t(storeName.isNotEmpty ? storeName : 'Company', f: bold, s: headerFs),
                          if (storeAddress.isNotEmpty) ...[pw.SizedBox(height: 2), t(storeAddress, s: fs - 1.5, c: PdfColors.grey700)],
                          if (storePhone.isNotEmpty) ...[pw.SizedBox(height: 2), t('Phone: $storePhone', s: fs - 1, c: PdfColors.grey700)],
                          if (storeEmail.isNotEmpty) ...[pw.SizedBox(height: 1), t(storeEmail, s: fs - 1.5, c: PdfColors.grey700)],
                          if (storeGstin.isNotEmpty) ...[pw.SizedBox(height: 2), t('GSTIN: $storeGstin', f: bold, s: fs - 1)],
                        ])),
                      ]),
                    ),
                    // Invoice details
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(10),
                      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                        detailRow('Invoice No.', invoiceNo),
                        detailRow('Date', _fmtDate(tx.createdAt)),
                        detailRow('Time', _fmtTime(tx.createdAt)),
                      ]),
                    ),
                  ]),
                ],
              ),

              // ─ Bill To ───────────────────────────────────────────────────
              pw.Container(
                decoration: const pw.BoxDecoration(border: pw.Border(bottom: grey4)),
                padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  t('Bill To:', f: bold, s: fs - 0.5, c: PdfColors.grey600),
                  pw.SizedBox(height: 3),
                  t(tx.customerName?.isNotEmpty == true ? tx.customerName! : 'Walk-In Customer',
                      f: bold, s: fs + 0.5),
                  if (tx.customerPhone != null && tx.customerPhone!.isNotEmpty) ...[
                    pw.SizedBox(height: 2),
                    t('Contact No.: ${tx.customerPhone}', s: fs - 1, c: PdfColors.grey700),
                  ],
                ]),
              ),

              // ─ Items table ───────────────────────────────────────────────
              pw.Table(
                border: const pw.TableBorder(
                  bottom: grey4,
                  horizontalInside: grey4,
                  verticalInside: grey4,
                ),
                columnWidths: colWidths,
                children: [
                  pw.TableRow(
                    decoration: const pw.BoxDecoration(color: PdfColors.grey800),
                    children: [
                      for (final h in [
                        ('#', pw.TextAlign.center), ('Item Name', pw.TextAlign.left),
                        ('HSC/SAC', pw.TextAlign.center), ('Qty', pw.TextAlign.center),
                        ('Price/Unit', pw.TextAlign.right), ('Discount', pw.TextAlign.right),
                        ('GST', pw.TextAlign.center), ('Amount', pw.TextAlign.right),
                      ])
                        pw.Padding(
                          padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                          child: t(h.$1, f: bold, s: fs - 2.5, c: PdfColors.white, a: h.$2),
                        ),
                    ],
                  ),
                  ...itemRows,
                ],
              ),

              // ─ Summary line (Sub Total | Discount | Tax | Total) ──────────
              pw.Container(
                decoration: const pw.BoxDecoration(border: pw.Border(bottom: grey4)),
                padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: pw.Row(children: [
                  t('Sub Total', s: fs - 0.5),
                  t(': ', s: fs - 0.5, c: PdfColors.grey600),
                  t('$currencySymbol${tx.subtotal.toStringAsFixed(2)}', f: bold, s: fs - 0.5),
                  if (tx.discountAmount > 0) ...[
                    pw.SizedBox(width: 12),
                    t('Discount', s: fs - 0.5),
                    t(': ', s: fs - 0.5, c: PdfColors.grey600),
                    t('-$currencySymbol${tx.discountAmount.toStringAsFixed(2)}', f: bold, s: fs - 0.5, c: PdfColors.green800),
                  ],
                  pw.SizedBox(width: 12),
                  t('Tax ($taxRate%)', s: fs - 0.5),
                  t(': ', s: fs - 0.5, c: PdfColors.grey600),
                  t('$currencySymbol${tx.taxAmount.toStringAsFixed(2)}', f: bold, s: fs - 0.5),
                  pw.Spacer(),
                  t('Total', f: bold, s: fs - 0.5),
                  t(': ', f: bold, s: fs - 0.5, c: PdfColors.grey600),
                  t('$currencySymbol${tx.total.toStringAsFixed(2)} (${_numberToWords(tx.total)})',
                      f: bold, s: fs - 0.5),
                ]),
              ),

              // ─ Tax Summary (left) | Totals (right) ───────────────────────
              pw.Table(
                border: const pw.TableBorder(
                  bottom: grey4,
                  verticalInside: grey4,
                ),
                columnWidths: const {0: pw.FlexColumnWidth(58), 1: pw.FlexColumnWidth(42)},
                children: [
                  pw.TableRow(children: [
                    // Tax Summary
                    pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
                      pw.Table(
                        border: const pw.TableBorder(
                          horizontalInside: grey4,
                          verticalInside: grey4,
                          bottom: grey4,
                        ),
                        children: [
                          // Header
                          pw.TableRow(
                            decoration: const pw.BoxDecoration(color: PdfColors.grey700),
                            children: [
                              for (final h in ['HSN/\nSAC', 'Taxable\nAmt', 'CGST\nRate%', 'CGST\nAmt', 'SGST\nRate%', 'SGST\nAmt', 'Total\nTax'])
                                taxCell(h, f: bold, a: pw.TextAlign.center),
                            ],
                          ),
                          // Data row
                          pw.TableRow(children: [
                            taxCell('—', a: pw.TextAlign.center),
                            taxCell('$currencySymbol${tx.subtotal.toStringAsFixed(2)}'),
                            taxCell('${halfRate}%', a: pw.TextAlign.center),
                            taxCell('$currencySymbol${cgst.toStringAsFixed(2)}'),
                            taxCell('${halfRate}%', a: pw.TextAlign.center),
                            taxCell('$currencySymbol${sgst.toStringAsFixed(2)}'),
                            taxCell('$currencySymbol${tx.taxAmount.toStringAsFixed(2)}'),
                          ]),
                          // Total row
                          pw.TableRow(
                            decoration: const pw.BoxDecoration(color: PdfColors.grey100),
                            children: [
                              taxCell('Total', f: bold, a: pw.TextAlign.left),
                              taxCell('$currencySymbol${tx.subtotal.toStringAsFixed(2)}', f: bold),
                              taxCell(''),
                              taxCell('$currencySymbol${cgst.toStringAsFixed(2)}', f: bold),
                              taxCell(''),
                              taxCell('$currencySymbol${sgst.toStringAsFixed(2)}', f: bold),
                              taxCell('$currencySymbol${tx.taxAmount.toStringAsFixed(2)}', f: bold),
                            ],
                          ),
                        ],
                      ),
                    ]),
                    // Totals
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(8),
                      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
                        _tiTotalRow('Sub Total', '$currencySymbol${tx.subtotal.toStringAsFixed(2)}', regular, fs - 0.5),
                        if (tx.discountAmount > 0)
                          _tiTotalRow('Discount', '-$currencySymbol${tx.discountAmount.toStringAsFixed(2)}', regular, fs - 0.5, valueColor: PdfColors.green800),
                        if (_handRoundOff(tx) > 0)
                          _tiTotalRow('Round off', '-$currencySymbol${_handRoundOff(tx).toStringAsFixed(2)}', regular, fs - 0.5),
                        _tiTotalRow('Tax ($taxRate%)', '$currencySymbol${tx.taxAmount.toStringAsFixed(2)}', regular, fs - 0.5),
                        pw.Divider(thickness: 0.5, color: PdfColors.grey400),
                        _tiTotalRow('Total', '$currencySymbol${tx.total.toStringAsFixed(2)}', bold, fs + 1),
                        pw.SizedBox(height: 4),
                        pw.Text('Invoice Amount In Words:',
                            style: pw.TextStyle(font: bold, fontSize: fs - 2.5, color: PdfColors.grey700)),
                        pw.SizedBox(height: 2),
                        pw.Text(_numberToWords(tx.total),
                            style: pw.TextStyle(font: regular, fontSize: fs - 2.5, color: PdfColors.grey700)),
                        pw.Divider(thickness: 0.5, color: PdfColors.grey400),
                        _tiTotalRow('Received', '$currencySymbol${tx.total.toStringAsFixed(2)}', regular, fs - 0.5),
                        _tiTotalRow('Balance', '${currencySymbol}0.00', regular, fs - 0.5),
                        if (tx.discountAmount > 0)
                          _tiTotalRow('You Saved', '$currencySymbol${tx.discountAmount.toStringAsFixed(2)}', regular, fs - 0.5, valueColor: PdfColors.green800),
                      ]),
                    ),
                  ]),
                ],
              ),

              // ─ Payment mode ───────────────────────────────────────────────
              pw.Container(
                decoration: const pw.BoxDecoration(border: pw.Border(bottom: grey4)),
                padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                child: pw.Row(children: [
                  t('Payment Mode:', f: bold, s: fs - 0.5),
                  pw.SizedBox(width: 6),
                  t(tx.paymentMethod.toUpperCase(), s: fs - 0.5),
                ]),
              ),

              // ─ Footer 3-column ────────────────────────────────────────────
              pw.Table(
                border: const pw.TableBorder(verticalInside: grey4),
                children: [
                  pw.TableRow(children: [
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(8),
                      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                        t('Description:', f: bold, s: fs - 1, c: PdfColors.grey700),
                        pw.SizedBox(height: 3),
                        t(receiptFooter.isNotEmpty ? receiptFooter : 'Sale Description',
                            s: fs - 1.5, c: PdfColors.grey600),
                        pw.SizedBox(height: 18),
                      ]),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(8),
                      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                        t('Terms & Conditions:', f: bold, s: fs - 1, c: PdfColors.grey700),
                        pw.SizedBox(height: 3),
                        t(storeTerms.isNotEmpty ? storeTerms : 'Thanks for doing business with us!',
                            s: fs - 1.5, c: PdfColors.grey600),
                        pw.SizedBox(height: 18),
                      ]),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(8),
                      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                        t('For: ${storeName.isNotEmpty ? storeName : "Company"}',
                            f: bold, s: fs - 1, c: PdfColors.grey700),
                        pw.SizedBox(height: 24),
                        pw.Center(child: t('Authorized Signatory', s: fs - 2, c: PdfColors.grey600)),
                      ]),
                    ),
                  ]),
                ],
              ),

            ]),
          );
        },
      ),
    );

    return doc.save();
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  static pw.Widget _taxDataRow({
    required String hsn, required String taxable,
    required String cgstRate, required String cgstAmt,
    required String sgstRate, required String sgstAmt,
    required String total,
    required pw.Font font, required double fs,
    required pw.BorderSide grey4, PdfColor? bg,
  }) {
    pw.Widget cell(String v, int flex, {bool last = false, bool center = false}) =>
        pw.Expanded(
          flex: flex,
          child: pw.Container(
            decoration: pw.BoxDecoration(
              color: bg,
              border: last ? null : pw.Border(right: grey4),
            ),
            padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 2),
            child: pw.Text(v,
                textAlign: center ? pw.TextAlign.center : pw.TextAlign.right,
                style: pw.TextStyle(font: font, fontSize: fs - 3)),
          ),
        );
    return pw.Container(
      decoration: pw.BoxDecoration(
        border: pw.Border(top: grey4),
        color: bg,
      ),
      child: pw.Row(children: [
        cell(hsn,      12, center: true),
        cell(taxable,  16),
        cell(cgstRate, 11, center: true),
        cell(cgstAmt,  13),
        cell(sgstRate, 11, center: true),
        cell(sgstAmt,  13),
        cell(total,    15, last: true),
      ]),
    );
  }

  static pw.Widget _tiTotalRow(String label, String value, pw.Font font, double fs,
      {PdfColor? valueColor}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
      child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        pw.Text(label,
            style: pw.TextStyle(font: font, fontSize: fs, color: PdfColors.grey700)),
        pw.Text(value,
            style: pw.TextStyle(font: font, fontSize: fs, color: valueColor)),
      ]),
    );
  }

  /// Splits a bill's tax by rate, mirroring how CartProvider charged it, so an
  /// invoice with mixed rates prints one line per rate instead of labelling
  /// everything with the store-wide rate. Items saved before per-line rates
  /// existed report 0 and fall back to [fallbackRate].
  /// How much a bill was rounded down by hand in the cart's ROUND OFF box
  /// (a positive figure, e.g. 7.00 for 1047 charged as 1040), or 0. The
  /// automatic nearest-rupee rounding is never ₹0.50 or more below
  /// subtotal - discount, so it does not count here and existing bills
  /// print exactly as before.
  static double _handRoundOff(TransactionRecord tx) {
    final gap = tx.total - (tx.subtotal - tx.discountAmount);
    return gap <= -0.5 ? -gap : 0;
  }

  static Map<double, double> _taxByRate(
      TransactionRecord tx, double fallbackRate) {
    final out = <double, double>{};
    final sub = tx.items.fold<double>(0, (s, i) => s + i.total);
    if (sub <= 0) return out;
    // Read against what was actually paid: the discount is spread across
    // the lines and reduces the tax with them. A bill rounded down by hand
    // (the total is ₹0.50 or more under subtotal - discount, which the
    // automatic rounding never is) is taxed on the rounded amount.
    final net = sub - tx.discountAmount;
    final factor = (tx.total - net <= -0.5 ? tx.total : net) / sub;
    // As billing charged it: on a bill with any rated line, a line at 0 is a
    // tax-free product. Only a bill with no rates at all uses the fallback.
    final anyRated = tx.items.any((i) => i.taxPercent > 0);
    for (final i in tx.items) {
      final rate = i.taxPercent > 0
          ? i.taxPercent
          : (anyRated ? 0.0 : fallbackRate);
      if (rate <= 0) continue;
      out[rate] = (out[rate] ?? 0) + i.total * factor * rate / 100;
    }
    return out;
  }

  static String _fmtRate(double r) =>
      r == r.truncateToDouble() ? r.toStringAsFixed(0) : r.toString();

  /// Tax line(s) for the totals block: a single row when every item shares a
  /// rate, otherwise one row per rate.
  static List<pw.Widget> _taxRows(TransactionRecord tx, String taxLabel,
      String taxRate, String currencySymbol, pw.Font font, double fs) {
    // A store with no tax rate and an untaxed bill gets no tax line at all
    // (mirrors the billing-screen summary).
    if ((double.tryParse(taxRate) ?? 0) <= 0 && tx.taxAmount <= 0) {
      return [];
    }
    final breakdown = _taxByRate(tx, double.tryParse(taxRate) ?? 0);
    if (breakdown.length <= 1) {
      final label = breakdown.isEmpty
          ? '$taxLabel ($taxRate%)'
          : '$taxLabel (${_fmtRate(breakdown.keys.first)}%)';
      return [
        _totalRow(label,
            '$currencySymbol${tx.taxAmount.toStringAsFixed(2)}', font, fs),
      ];
    }
    final rates = breakdown.keys.toList()..sort();
    return [
      for (final r in rates)
        _totalRow('$taxLabel (${_fmtRate(r)}%)',
            '$currencySymbol${breakdown[r]!.toStringAsFixed(2)}', font, fs),
    ];
  }

  static pw.Widget _totalRow(String label, String value, pw.Font font, double fs,
      {PdfColor? valueColor}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
      child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        pw.Text(label,
            style: pw.TextStyle(font: font, fontSize: fs, color: PdfColors.grey700)),
        pw.Text(value,
            style: pw.TextStyle(font: font, fontSize: fs, color: valueColor ?? PdfColors.grey700)),
      ]),
    );
  }

  static PdfPageFormat _pageFormat(String paperSize, int itemCount) {
    if (paperSize == 'A4') return PdfPageFormat.a4;
    if (paperSize == 'A5') return PdfPageFormat.a5;
    final double widthMm = paperSize == '2 inch' ? 48.0
        : paperSize == '4 inch' ? 104.0
        : 79.5; // 3 inch, Custom, or fallback
    final heightMm = 95.0 + (itemCount * 7.0);
    return PdfPageFormat(widthMm * PdfPageFormat.mm, heightMm * PdfPageFormat.mm, marginAll: 0);
  }

  static String _fmt(DateTime dt) {
    final d = dt.day.toString().padLeft(2, '0');
    final mo = dt.month.toString().padLeft(2, '0');
    final h = dt.hour.toString().padLeft(2, '0');
    final mi = dt.minute.toString().padLeft(2, '0');
    return '$d/$mo/${dt.year}  $h:$mi';
  }

  static String _fmtDate(DateTime dt) {
    final d = dt.day.toString().padLeft(2, '0');
    final mo = dt.month.toString().padLeft(2, '0');
    return '$d/$mo/${dt.year}';
  }

  // ── Vyapar-style Tax Invoice ──────────────────────────────────────────────
  static Future<Uint8List> _buildVyaparPdf(
    TransactionRecord tx, {
    required String storeName,
    required String storeAddress,
    String storePhone = '',
    String storeEmail = '',
    String storeGstin = '',
    required String receiptFooter,
    required String taxLabel,
    required String taxRate,
    required String currencySymbol,
    String storeTerms = '',
    String logoPath = '',
  }) async {
    await preWarm();
    final r = _regular!;
    final b = _bold!;

    pw.ImageProvider? logoImage;
    if (logoPath.isNotEmpty) {
      try {
        final bytes = await File(logoPath).readAsBytes();
        logoImage = pw.MemoryImage(bytes);
      } catch (_) {}
    }

    const fs = 8.5;
    final taxRateVal = double.tryParse(taxRate) ?? 0.0;
    final halfRate   = taxRateVal / 2;
    final cgst       = tx.taxAmount / 2;
    final sgst       = tx.taxAmount / 2;
    final totalQty   = tx.items.fold<int>(0, (s, i) => s + i.quantity);
    final invoiceNo = tx.displayInvoice;

    const border4   = pw.BorderSide(color: PdfColors.grey400, width: 0.5);
    const border6   = pw.BorderSide(color: PdfColors.grey600, width: 0.8);
    const outerBox  = pw.BoxDecoration(border: pw.Border(top: border6, bottom: border6, left: border6, right: border6));
    const divBottom = pw.BoxDecoration(border: pw.Border(bottom: border4));
    const greyBg    = pw.BoxDecoration(color: PdfColors.grey200, border: pw.Border(bottom: border4));

    // Helper: text widget
    pw.Widget t(String v, {pw.Font? f, double? s, PdfColor? c,
        pw.TextAlign a = pw.TextAlign.left, int? ml}) =>
        pw.Text(v, maxLines: ml, textAlign: a,
            style: pw.TextStyle(font: f ?? r, fontSize: s ?? fs, color: c));

    // Padded cell helper
    pw.Widget cell(pw.Widget w, [pw.EdgeInsets? pad]) =>
        pw.Padding(padding: pad ?? const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 3), child: w);

    // Right-panel totals row
    pw.Widget totRow(String lbl, String val, {bool bold = false, double? sz, PdfColor? vc}) =>
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
          child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
            t(lbl, f: bold ? b : r, s: sz ?? (fs - 0.5), c: bold ? null : PdfColors.grey700),
            pw.Row(children: [
              t(':', f: bold ? b : r, s: sz ?? (fs - 0.5), c: bold ? null : PdfColors.grey700),
              pw.SizedBox(width: 6),
              t(val, f: bold ? b : r, s: sz ?? (fs - 0.5), c: vc),
            ]),
          ]),
        );

    // Items table rows
    final itemRows = tx.items.asMap().entries.map((e) {
      final item = e.value;
      return pw.TableRow(children: [
        cell(t('${e.key + 1}', a: pw.TextAlign.center, s: fs - 1)),
        cell(t(item.displayName, f: b, s: fs - 1)),
        cell(t('—', a: pw.TextAlign.center, s: fs - 1)),
        cell(t('${item.quantity}', a: pw.TextAlign.center, s: fs - 1)),
        cell(t('—', a: pw.TextAlign.center, s: fs - 1)),
        cell(t('$currencySymbol ${item.price.toStringAsFixed(2)}', a: pw.TextAlign.right, s: fs - 1)),
        cell(t('$currencySymbol ${item.total.toStringAsFixed(2)}', f: b, a: pw.TextAlign.right, s: fs - 1)),
      ]);
    }).toList();

    // CGST/SGST tax summary rows
    pw.Widget taxRow({required String hsn, required String taxable,
        required String cgstR, required String cgstA,
        required String sgstR, required String sgstA,
        required String total, pw.Font? font, PdfColor? bg}) {
      final f2 = font ?? r;
      return pw.Container(
        color: bg,
        child: pw.Row(children: [
          pw.Expanded(flex: 12, child: pw.Container(
            decoration: const pw.BoxDecoration(border: pw.Border(right: border4)),
            padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 3),
            child: t(hsn, f: f2, s: fs - 3),
          )),
          pw.Expanded(flex: 16, child: pw.Container(
            decoration: const pw.BoxDecoration(border: pw.Border(right: border4)),
            padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 3),
            child: t(taxable, f: f2, s: fs - 3, a: pw.TextAlign.right),
          )),
          pw.Expanded(flex: 12, child: pw.Container(
            decoration: const pw.BoxDecoration(border: pw.Border(right: border4)),
            padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 3),
            child: t(cgstR, f: f2, s: fs - 3, a: pw.TextAlign.right),
          )),
          pw.Expanded(flex: 12, child: pw.Container(
            decoration: const pw.BoxDecoration(border: pw.Border(right: border4)),
            padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 3),
            child: t(cgstA, f: f2, s: fs - 3, a: pw.TextAlign.right),
          )),
          pw.Expanded(flex: 12, child: pw.Container(
            decoration: const pw.BoxDecoration(border: pw.Border(right: border4)),
            padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 3),
            child: t(sgstR, f: f2, s: fs - 3, a: pw.TextAlign.right),
          )),
          pw.Expanded(flex: 12, child: pw.Container(
            decoration: const pw.BoxDecoration(border: pw.Border(right: border4)),
            padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 3),
            child: t(sgstA, f: f2, s: fs - 3, a: pw.TextAlign.right),
          )),
          pw.Expanded(flex: 14, child: pw.Padding(
            padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 3),
            child: t(total, f: f2, s: fs - 3, a: pw.TextAlign.right),
          )),
        ]),
      );
    }

    final doc = pw.Document();
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(20),
      build: (_) => pw.Container(
        decoration: outerBox,
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [

          // ── Title ─────────────────────────────────────────────────────────
          pw.Container(
            decoration: divBottom,
            padding: const pw.EdgeInsets.symmetric(vertical: 7),
            child: pw.Center(child: t('Tax Invoice', f: b, s: fs + 2)),
          ),

          // ── Company info (full width) ──────────────────────────────────────
          pw.Container(
            decoration: divBottom,
            padding: const pw.EdgeInsets.all(10),
            child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              // Logo
              pw.Container(
                width: 62, height: 62,
                decoration: pw.BoxDecoration(
                  color: PdfColors.grey200,
                  border: pw.Border.all(color: PdfColors.grey400, width: 0.5),
                ),
                child: logoImage != null
                    ? pw.Image(logoImage, fit: pw.BoxFit.contain)
                    : pw.Center(child: t('IMG', s: 7, c: PdfColors.grey500)),
              ),
              pw.SizedBox(width: 12),
              // Company details
              pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                t(storeName.isNotEmpty ? storeName : 'Company', f: b, s: 18),
                pw.SizedBox(height: 3),
                if (storeAddress.isNotEmpty) t(storeAddress, s: fs - 1, c: PdfColors.grey700),
                if (storePhone.isNotEmpty || storeEmail.isNotEmpty) ...[
                  pw.SizedBox(height: 3),
                  pw.Row(children: [
                    if (storePhone.isNotEmpty) pw.RichText(text: pw.TextSpan(children: [
                      pw.TextSpan(text: 'Phone: ', style: pw.TextStyle(font: r, fontSize: fs - 1, color: PdfColors.grey700)),
                      pw.TextSpan(text: storePhone, style: pw.TextStyle(font: b, fontSize: fs - 1)),
                    ])),
                    if (storePhone.isNotEmpty && storeEmail.isNotEmpty) t('    ', s: fs - 1),
                    if (storeEmail.isNotEmpty) pw.RichText(text: pw.TextSpan(children: [
                      pw.TextSpan(text: 'Email: ', style: pw.TextStyle(font: r, fontSize: fs - 1, color: PdfColors.grey700)),
                      pw.TextSpan(text: storeEmail, style: pw.TextStyle(font: b, fontSize: fs - 1)),
                    ])),
                  ]),
                ],
                if (storeGstin.isNotEmpty) ...[
                  pw.SizedBox(height: 3),
                  pw.RichText(text: pw.TextSpan(children: [
                    pw.TextSpan(text: 'GSTIN: ', style: pw.TextStyle(font: r, fontSize: fs - 1, color: PdfColors.grey700)),
                    pw.TextSpan(text: storeGstin, style: pw.TextStyle(font: b, fontSize: fs - 1)),
                  ])),
                ],
              ])),
            ]),
          ),

          // ── Bill To (left) | Invoice Details (right) ──────────────────────
          pw.Table(
            border: const pw.TableBorder(bottom: border4, verticalInside: border4),
            columnWidths: const {0: pw.FlexColumnWidth(55), 1: pw.FlexColumnWidth(45)},
            children: [pw.TableRow(children: [
              pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
                pw.Container(decoration: greyBg,
                    padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                    child: t('Bill To:', f: b, s: fs - 0.5)),
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                    t(tx.customerName?.isNotEmpty == true ? tx.customerName! : 'Walk-In Customer', f: b, s: fs - 0.5),
                    if (tx.customerPhone != null && tx.customerPhone!.isNotEmpty) ...[
                      pw.SizedBox(height: 2),
                      t('Contact No: ${tx.customerPhone}', s: fs - 1.5, c: PdfColors.grey700),
                    ],
                  ]),
                ),
              ]),
              pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
                pw.Container(decoration: greyBg,
                    padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                    child: t('Invoice Details:', f: b, s: fs - 0.5)),
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                    pw.RichText(text: pw.TextSpan(children: [
                      pw.TextSpan(text: 'No: ', style: pw.TextStyle(font: r, fontSize: fs - 1, color: PdfColors.grey700)),
                      pw.TextSpan(text: invoiceNo, style: pw.TextStyle(font: b, fontSize: fs - 1)),
                    ])),
                    pw.SizedBox(height: 3),
                    pw.RichText(text: pw.TextSpan(children: [
                      pw.TextSpan(text: 'Date: ', style: pw.TextStyle(font: r, fontSize: fs - 1, color: PdfColors.grey700)),
                      pw.TextSpan(text: _fmtDate(tx.createdAt), style: pw.TextStyle(font: b, fontSize: fs - 1)),
                    ])),
                  ]),
                ),
              ]),
            ])],
          ),

          // ── Ship To (full width) ───────────────────────────────────────────
          pw.Container(
            decoration: divBottom,
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
              pw.Container(decoration: greyBg,
                  padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  child: t('Ship To:', f: b, s: fs - 0.5)),
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: t(tx.customerName?.isNotEmpty == true ? tx.customerName! : '—', s: fs - 1, c: PdfColors.grey700),
              ),
            ]),
          ),

          // ── Items table ────────────────────────────────────────────────────
          pw.Table(
            border: const pw.TableBorder(bottom: border4, horizontalInside: border4, verticalInside: border4),
            columnWidths: const {
              0: pw.FixedColumnWidth(14),
              1: pw.FlexColumnWidth(3.5),
              2: pw.FixedColumnWidth(44),
              3: pw.FixedColumnWidth(38),
              4: pw.FixedColumnWidth(30),
              5: pw.FixedColumnWidth(68),
              6: pw.FixedColumnWidth(60),
            },
            children: [
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                children: [
                  for (final h in [
                    ('#', pw.TextAlign.center),
                    ('Item name', pw.TextAlign.left),
                    ('HSN/ SAC', pw.TextAlign.center),
                    ('Quantity', pw.TextAlign.center),
                    ('Unit', pw.TextAlign.center),
                    ('Price/ Unit($currencySymbol)', pw.TextAlign.right),
                    ('Amount($currencySymbol)', pw.TextAlign.right),
                  ])
                    pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 5),
                      child: t(h.$1, f: b, s: fs - 2.5, a: h.$2),
                    ),
                ],
              ),
              ...itemRows,
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: PdfColors.grey100),
                children: [
                  pw.SizedBox(),
                  cell(t('Total', f: b, s: fs - 1)),
                  pw.SizedBox(),
                  cell(t('$totalQty', f: b, a: pw.TextAlign.center, s: fs - 1)),
                  pw.SizedBox(),
                  pw.SizedBox(),
                  cell(t('$currencySymbol ${tx.total.toStringAsFixed(2)}', f: b, a: pw.TextAlign.right, s: fs - 1)),
                ],
              ),
            ],
          ),

          // ── Payment Mode (left) | Totals (right) ──────────────────────────
          pw.Table(
            border: const pw.TableBorder(bottom: border4, verticalInside: border4),
            columnWidths: const {0: pw.FlexColumnWidth(55), 1: pw.FlexColumnWidth(45)},
            children: [pw.TableRow(children: [
              // Left: payment mode + tax summary
              pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
                // CGST/SGST header
                pw.Container(
                  color: PdfColors.grey100,
                  child: pw.Row(children: [
                    pw.Expanded(flex: 12, child: pw.Container(
                      decoration: const pw.BoxDecoration(border: pw.Border(right: border4, bottom: border4)),
                      padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 3),
                      child: t('HSN', f: b, s: fs - 3, a: pw.TextAlign.center),
                    )),
                    pw.Expanded(flex: 16, child: pw.Container(
                      decoration: const pw.BoxDecoration(border: pw.Border(right: border4, bottom: border4)),
                      padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 3),
                      child: t('Taxable', f: b, s: fs - 3, a: pw.TextAlign.center),
                    )),
                    pw.Expanded(flex: 24, child: pw.Container(
                      decoration: const pw.BoxDecoration(border: pw.Border(right: border4, bottom: border4)),
                      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
                        pw.Container(
                          decoration: const pw.BoxDecoration(border: pw.Border(bottom: border4)),
                          padding: const pw.EdgeInsets.symmetric(vertical: 2),
                          child: pw.Center(child: t('CGST', f: b, s: fs - 3)),
                        ),
                        pw.Row(children: [
                          pw.Expanded(flex: 1, child: pw.Container(
                            decoration: const pw.BoxDecoration(border: pw.Border(right: border4)),
                            padding: const pw.EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                            child: t('Rate(%)', f: b, s: fs - 3.5, a: pw.TextAlign.center),
                          )),
                          pw.Expanded(flex: 1, child: pw.Padding(
                            padding: const pw.EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                            child: t('Amt', f: b, s: fs - 3.5, a: pw.TextAlign.center),
                          )),
                        ]),
                      ]),
                    )),
                    pw.Expanded(flex: 24, child: pw.Container(
                      decoration: const pw.BoxDecoration(border: pw.Border(bottom: border4)),
                      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
                        pw.Container(
                          decoration: const pw.BoxDecoration(border: pw.Border(bottom: border4)),
                          padding: const pw.EdgeInsets.symmetric(vertical: 2),
                          child: pw.Center(child: t('SGST', f: b, s: fs - 3)),
                        ),
                        pw.Row(children: [
                          pw.Expanded(flex: 1, child: pw.Container(
                            decoration: const pw.BoxDecoration(border: pw.Border(right: border4)),
                            padding: const pw.EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                            child: t('Rate(%)', f: b, s: fs - 3.5, a: pw.TextAlign.center),
                          )),
                          pw.Expanded(flex: 1, child: pw.Padding(
                            padding: const pw.EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                            child: t('Amt', f: b, s: fs - 3.5, a: pw.TextAlign.center),
                          )),
                        ]),
                      ]),
                    )),
                  ]),
                ),
                taxRow(
                  hsn: '—', taxable: tx.subtotal.toStringAsFixed(2),
                  cgstR: '${halfRate.toStringAsFixed(1)}%', cgstA: cgst.toStringAsFixed(2),
                  sgstR: '${halfRate.toStringAsFixed(1)}%', sgstA: sgst.toStringAsFixed(2),
                  total: tx.taxAmount.toStringAsFixed(2),
                ),
                taxRow(
                  hsn: 'TOTAL', taxable: tx.subtotal.toStringAsFixed(2),
                  cgstR: '', cgstA: cgst.toStringAsFixed(2),
                  sgstR: '', sgstA: sgst.toStringAsFixed(2),
                  total: tx.taxAmount.toStringAsFixed(2),
                  font: b, bg: PdfColors.grey100,
                ),
                pw.Container(
                  decoration: const pw.BoxDecoration(border: pw.Border(top: border4)),
                  padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  child: pw.RichText(text: pw.TextSpan(children: [
                    pw.TextSpan(text: 'Payment Mode:\n', style: pw.TextStyle(font: r, fontSize: fs - 1, color: PdfColors.grey700)),
                    pw.TextSpan(text: tx.paymentMethod, style: pw.TextStyle(font: b, fontSize: fs - 1)),
                  ])),
                ),
              ]),
              // Right: totals
              pw.Padding(
                padding: const pw.EdgeInsets.all(8),
                child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
                  totRow('Sub Total', '$currencySymbol ${tx.subtotal.toStringAsFixed(2)}'),
                  if (tx.discountAmount > 0)
                    totRow('Discount', '- $currencySymbol ${tx.discountAmount.toStringAsFixed(2)}', vc: PdfColors.green800),
                  if (_handRoundOff(tx) > 0)
                    totRow('Round off', '- $currencySymbol ${_handRoundOff(tx).toStringAsFixed(2)}'),
                  totRow('Tax ($taxRate%)', '$currencySymbol ${tx.taxAmount.toStringAsFixed(2)}'),
                  pw.Divider(thickness: 0.5, color: PdfColors.grey400),
                  totRow('Total', '$currencySymbol ${tx.total.toStringAsFixed(2)}', bold: true, sz: fs + 1),
                  pw.SizedBox(height: 6),
                  t('Invoice Amount in Words :', f: b, s: fs - 1.5, c: PdfColors.grey600),
                  pw.SizedBox(height: 2),
                  t(_numberToWords(tx.total), s: fs - 2, c: PdfColors.grey600),
                  pw.SizedBox(height: 6),
                  totRow('Received', '$currencySymbol ${tx.total.toStringAsFixed(2)}'),
                  totRow('Balance', '$currencySymbol 0.00'),
                ]),
              ),
            ])],
          ),

          // ── Terms & Conditions (left) | Authorized Signatory (right) ──────
          pw.Table(
            border: const pw.TableBorder(verticalInside: border4),
            columnWidths: const {0: pw.FlexColumnWidth(55), 1: pw.FlexColumnWidth(45)},
            children: [pw.TableRow(children: [
              pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
                pw.Container(
                  decoration: const pw.BoxDecoration(border: pw.Border(top: border4)),
                  padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  child: t('Terms & Conditions:', f: b, s: fs - 0.5),
                ),
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: t(storeTerms.isNotEmpty ? storeTerms : 'Thanks for doing business with us!',
                      s: fs - 1.5, c: PdfColors.grey600),
                ),
              ]),
              pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
                pw.Container(
                  decoration: const pw.BoxDecoration(border: pw.Border(top: border4)),
                  padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  child: t('For ${storeName.isNotEmpty ? storeName : "Company"}:', f: b, s: fs - 0.5),
                ),
                pw.SizedBox(height: 40),
                pw.Center(child: t('Authorized Signatory', s: fs - 1.5, c: PdfColors.grey600)),
                pw.SizedBox(height: 8),
              ]),
            ])],
          ),

        ]),
      ),
    ));
    return doc.save();
  }

  static String _fmtTime(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final mi = dt.minute.toString().padLeft(2, '0');
    return '$h:$mi';
  }

  // ── Number to words (Indian format) ──────────────────────────────────────
  static String _numberToWords(double amount) {
    final n = amount.toInt();
    final paise = ((amount - n) * 100).round();
    var result = '${_toWords(n)} Rupees';
    if (paise > 0) result += ' and ${_toWords(paise)} Paise';
    return '$result Only';
  }

  static String _toWords(int n) {
    if (n == 0) return 'Zero';
    const ones = ['', 'One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight', 'Nine',
                   'Ten', 'Eleven', 'Twelve', 'Thirteen', 'Fourteen', 'Fifteen', 'Sixteen',
                   'Seventeen', 'Eighteen', 'Nineteen'];
    const tens = ['', '', 'Twenty', 'Thirty', 'Forty', 'Fifty', 'Sixty', 'Seventy', 'Eighty', 'Ninety'];

    final buf = StringBuffer();
    var rem = n;

    if (rem >= 10000000) {
      buf.write('${_toWords(rem ~/ 10000000)} Crore ');
      rem %= 10000000;
    }
    if (rem >= 100000) {
      buf.write('${_toWords(rem ~/ 100000)} Lakh ');
      rem %= 100000;
    }
    if (rem >= 1000) {
      buf.write('${_toWords(rem ~/ 1000)} Thousand ');
      rem %= 1000;
    }
    if (rem >= 100) {
      buf.write('${ones[rem ~/ 100]} Hundred ');
      rem %= 100;
    }
    if (rem >= 20) {
      buf.write('${tens[rem ~/ 10]} ');
      rem %= 10;
    }
    if (rem > 0) buf.write(ones[rem]);

    return buf.toString().trim();
  }

  // ── Modern 4 — exact replica of user's sample invoice ────────────────────
  static Future<Uint8List> _buildModern4Pdf(
    TransactionRecord tx, {
    required String storeName,
    required String storeAddress,
    String storePhone = '',
    String storeEmail = '',
    String storeGstin = '',
    required String receiptFooter,
    required String taxLabel,
    required String taxRate,
    required String currencySymbol,
    String storeTerms = '',
    String logoPath = '',
    QuotationDetails? quotation,
  }) async {
    final q = quotation;
    await preWarm();
    final r = _regular!;
    final b = _bold!;

    pw.ImageProvider? logoImage;
    if (logoPath.isNotEmpty) {
      try {
        final bytes = await File(logoPath).readAsBytes();
        logoImage = pw.MemoryImage(bytes);
      } catch (_) {}
    }

    const fs = 8.5;
    final totalQty  = tx.items.fold<int>(0, (s, i) => s + i.quantity);
    final invoiceNo = tx.displayInvoice;
    final dateStr   = () {
      final d = tx.createdAt;
      return '${d.day.toString().padLeft(2,'0')}-${d.month.toString().padLeft(2,'0')}-${d.year}';
    }();

    final amtWords  = _numberToWords(tx.total);

    const line4   = pw.BorderSide(color: PdfColors.grey400, width: 0.4);
    const line7   = pw.BorderSide(color: PdfColors.grey700, width: 0.7);
    const divB    = pw.BoxDecoration(border: pw.Border(bottom: line4));
    const divBold = pw.BoxDecoration(border: pw.Border(bottom: line7));

    // Helpers
    pw.Widget tx_(String v, {pw.Font? f, double? s, PdfColor? c,
        pw.TextAlign a = pw.TextAlign.left, int? ml}) =>
        pw.Text(v, maxLines: ml, textAlign: a,
            style: pw.TextStyle(font: f ?? r, fontSize: s ?? fs, color: c));

    pw.Widget pad(pw.Widget w, [pw.EdgeInsets? e]) =>
        pw.Padding(padding: e ?? const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4), child: w);

    // Format currency
    String fmt(double v) {
      final parts = v.toStringAsFixed(2).split('.');
      final intStr = parts[0];
      final buf2 = StringBuffer();
      for (int i = 0; i < intStr.length; i++) {
        if (i > 0 && (intStr.length - i) % 3 == 0) buf2.write(',');
        buf2.write(intStr[i]);
      }
      return '$currencySymbol $buf2.${parts[1]}';
    }

    // Totals right-panel row
    pw.Widget totRow(String lbl, String val, {bool bold = false}) =>
        pw.Container(
          decoration: divB,
          padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
            tx_(lbl, f: bold ? b : r, s: fs - 0.5, c: bold ? null : PdfColors.grey700),
            tx_(val, f: bold ? b : r, s: fs - 0.5),
          ]),
        );

    final doc = pw.Document();
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(22, 20, 22, 20),
      build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [

        // ── 1. Header: company left, logo right ──────────────────────────────
        pw.Container(
          decoration: divBold,
          padding: const pw.EdgeInsets.only(bottom: 8),
          child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              tx_(storeName.isNotEmpty ? storeName : 'Company', f: b, s: fs + 4),
              pw.SizedBox(height: 3),
              if (storeAddress.isNotEmpty) ...[
                tx_(storeAddress, s: fs - 1, c: PdfColors.grey700),
                pw.SizedBox(height: 2),
              ],
              if (storePhone.isNotEmpty) tx_('Phone no. : $storePhone', s: fs - 1, c: PdfColors.grey700),
              if (storeEmail.isNotEmpty) tx_('Email : $storeEmail', s: fs - 1, c: PdfColors.grey700),
              if (storeGstin.isNotEmpty) tx_('GSTIN : $storeGstin', s: fs - 1, c: PdfColors.grey700),
            ])),
            pw.SizedBox(width: 12),
            if (logoImage != null)
              pw.Container(
                width: 60, height: 60,
                child: pw.Image(logoImage, fit: pw.BoxFit.contain),
              )
            else
              pw.SizedBox(width: 60, height: 60),
          ]),
        ),

        pw.SizedBox(height: 6),

        // ── 2. "Tax Invoice" title ────────────────────────────────────────────
        pw.Center(child: tx_(q == null ? 'Tax Invoice' : 'Quotation', f: b, s: fs + 3.5, c: PdfColors.blue800)),

        pw.SizedBox(height: 6),

        // ── 3. Bill To | Ship To | Invoice Details ───────────────────────────
        pw.Container(
          decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey400, width: 0.4)),
          child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            // Bill To
            pw.Expanded(flex: q == null ? 40 : 70, child: pw.Container(
              decoration: const pw.BoxDecoration(border: pw.Border(right: line4)),
              padding: const pw.EdgeInsets.all(6),
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                tx_(q == null ? 'Bill To' : 'Quotation To', f: b, s: fs - 0.5),
                pw.SizedBox(height: 4),
                tx_(tx.customerName?.isNotEmpty == true ? tx.customerName! : 'Walk-in Customer', f: b, s: fs - 0.5),
                if (tx.customerPhone?.isNotEmpty == true) ...[
                  pw.SizedBox(height: 2),
                  tx_('Contact No. : ${tx.customerPhone}', s: fs - 1.5, c: PdfColors.grey700),
                ],
                if (q != null && q.customerGstin.isNotEmpty) ...[
                  pw.SizedBox(height: 2),
                  tx_('GSTIN : ${q.customerGstin}', s: fs - 1.5, c: PdfColors.grey700),
                ],
                if (q != null && q.customerAddress.isNotEmpty) ...[
                  pw.SizedBox(height: 2),
                  tx_(q.customerAddress, s: fs - 1.5, c: PdfColors.grey700),
                ],
              ]),
            )),
            // Ship To
            if (q == null) pw.Expanded(flex: 30, child: pw.Container(
              decoration: const pw.BoxDecoration(border: pw.Border(right: line4)),
              padding: const pw.EdgeInsets.all(6),
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                tx_('Ship To', f: b, s: fs - 0.5),
                pw.SizedBox(height: 4),
                tx_(tx.customerName?.isNotEmpty == true ? tx.customerName! : '—', s: fs - 1.5, c: PdfColors.grey700),
              ]),
            )),
            // Invoice Details
            pw.Expanded(flex: 30, child: pw.Padding(
              padding: const pw.EdgeInsets.all(6),
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
                tx_(q == null ? 'Invoice Details' : 'Quotation Details', f: b, s: fs - 0.5, a: pw.TextAlign.right),
                pw.SizedBox(height: 4),
                tx_('${q == null ? 'Invoice No.' : 'Quotation No.'} : $invoiceNo', s: fs - 1.5, c: PdfColors.grey700, a: pw.TextAlign.right),
                pw.SizedBox(height: 2),
                tx_('Date : $dateStr', s: fs - 1.5, c: PdfColors.grey700, a: pw.TextAlign.right),
                if (q != null) ...[
                  pw.SizedBox(height: 2),
                  tx_('Valid till : ${_fmtDate(q.validTill)}', s: fs - 1.5, c: PdfColors.grey700, a: pw.TextAlign.right),
                ],
              ]),
            )),
          ]),
        ),

        pw.SizedBox(height: 4),

        // ── 4. Items table ────────────────────────────────────────────────────
        pw.Table(
          border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.4),
          columnWidths: const {
            0: pw.FixedColumnWidth(14),
            1: pw.FlexColumnWidth(3.5),
            2: pw.FixedColumnWidth(42),
            3: pw.FixedColumnWidth(38),
            4: pw.FixedColumnWidth(28),
            5: pw.FixedColumnWidth(66),
            6: pw.FixedColumnWidth(60),
          },
          children: [
            // Header row — dark background, white text
            pw.TableRow(
              decoration: const pw.BoxDecoration(color: PdfColors.grey800),
              children: [
                for (final h in [
                  ('#',              pw.TextAlign.center),
                  ('Item name',      pw.TextAlign.left),
                  ('HSN/ SAC',       pw.TextAlign.center),
                  ('Quantity',       pw.TextAlign.center),
                  ('Unit',           pw.TextAlign.center),
                  ('Price/ Unit',    pw.TextAlign.right),
                  ('Amount',         pw.TextAlign.right),
                ])
                  pad(tx_(h.$1, f: b, s: fs - 2, c: PdfColors.white, a: h.$2),
                      const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 5)),
              ],
            ),
            // Item rows
            ...tx.items.asMap().entries.map((e) {
              final item = e.value;
              return pw.TableRow(children: [
                pad(tx_('${e.key + 1}', a: pw.TextAlign.center, s: fs - 1)),
                pad(tx_(item.displayName, f: b, s: fs - 1)),
                pad(tx_('—', a: pw.TextAlign.center, s: fs - 1, c: PdfColors.grey600)),
                pad(tx_('${item.quantity}', a: pw.TextAlign.center, s: fs - 1)),
                pad(tx_('—', a: pw.TextAlign.center, s: fs - 1, c: PdfColors.grey600)),
                pad(tx_(fmt(item.price), a: pw.TextAlign.right, s: fs - 1)),
                pad(tx_(fmt(item.total), f: b, a: pw.TextAlign.right, s: fs - 1)),
              ]);
            }),
            // Total row
            pw.TableRow(
              decoration: const pw.BoxDecoration(color: PdfColors.grey100),
              children: [
                pw.SizedBox(),
                pad(tx_('Total', f: b, s: fs - 1)),
                pw.SizedBox(),
                pad(tx_('$totalQty', f: b, a: pw.TextAlign.center, s: fs - 1)),
                pw.SizedBox(),
                pw.SizedBox(),
                pad(tx_(fmt(tx.total), f: b, a: pw.TextAlign.right, s: fs - 1)),
              ],
            ),
          ],
        ),

        pw.SizedBox(height: 4),

        // ── 5. Bottom: words+terms (left) | totals (right) ───────────────────
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          // Left
          pw.Expanded(flex: 55, child: pw.Padding(
            padding: const pw.EdgeInsets.only(right: 8),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.RichText(text: pw.TextSpan(children: [
                pw.TextSpan(text: q == null ? 'Invoice Amount in Words: ' : 'Amount in Words: ', style: pw.TextStyle(font: b, fontSize: fs - 1)),
                pw.TextSpan(text: '$amtWords Rupees only', style: pw.TextStyle(font: r, fontSize: fs - 1, color: PdfColors.grey700)),
              ])),
              if (q == null) ...[
                pw.SizedBox(height: 6),
                pw.RichText(text: pw.TextSpan(children: [
                  pw.TextSpan(text: 'Payment mode: ', style: pw.TextStyle(font: b, fontSize: fs - 1)),
                  pw.TextSpan(text: tx.paymentMethod.isNotEmpty ? '${tx.paymentMethod[0].toUpperCase()}${tx.paymentMethod.substring(1)}' : '', style: pw.TextStyle(font: r, fontSize: fs - 1, color: PdfColors.grey700)),
                ])),
              ],
              if (storeTerms.isNotEmpty) ...[
                pw.SizedBox(height: 6),
                pw.RichText(text: pw.TextSpan(children: [
                  pw.TextSpan(text: 'Terms and Conditions  ', style: pw.TextStyle(font: b, fontSize: fs - 1)),
                  pw.TextSpan(text: storeTerms, style: pw.TextStyle(font: r, fontSize: fs - 1.5, color: PdfColors.grey700)),
                ])),
              ],
            ]),
          )),
          // Right: totals
          pw.Expanded(flex: 45, child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
            totRow('Sub Total', fmt(tx.subtotal)),
            if (tx.discountAmount > 0) totRow('Discount', '- ${fmt(tx.discountAmount)}'),
            if (_handRoundOff(tx) > 0) totRow('Round off', '- ${fmt(_handRoundOff(tx))}'),
            if (tx.taxAmount > 0)      totRow(taxLabel.isNotEmpty ? taxLabel : 'Tax', fmt(tx.taxAmount)),
            totRow('Total',    fmt(tx.total),    bold: true),
            if (q == null) ...[
              totRow('Received', fmt(tx.total)),
              totRow('Balance',  fmt(0.0)),
            ],
          ])),
        ]),

        pw.Spacer(),

        // ── 6. Footer: authorized signatory (right) ───────────────────────────
        pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
            tx_('For : ${storeName.isNotEmpty ? storeName : 'Company'}', s: fs - 1, c: PdfColors.grey700),
            pw.SizedBox(height: 36),
            tx_('Authorized Signatory', f: b, s: fs - 0.5),
          ]),
        ),
      ]),
    ));

    return doc.save();
  }

  // ── Landscape Tax Invoice ─────────────────────────────────────────────────
  static Future<Uint8List> _buildLandscapePdf(
    TransactionRecord tx, {
    required String storeName,
    required String storeAddress,
    String storePhone = '',
    String storeEmail = '',
    String storeGstin = '',
    required String receiptFooter,
    required String taxLabel,
    required String taxRate,
    required String currencySymbol,
    String storeTerms = '',
    String logoPath = '',
    QuotationDetails? quotation,
  }) async {
    final q = quotation;
    await preWarm();
    final r = _regular!;
    final b = _bold!;

    pw.ImageProvider? logoImage;
    if (logoPath.isNotEmpty) {
      try {
        final bytes = await File(logoPath).readAsBytes();
        logoImage = pw.MemoryImage(bytes);
      } catch (_) {}
    }

    const double fs = 8.5;
    final invoiceNo = tx.displayInvoice;
    final totalQty  = tx.items.fold<int>(0, (s, i) => s + i.quantity);
    final dateStr   = '${tx.createdAt.day.toString().padLeft(2, '0')}/${tx.createdAt.month.toString().padLeft(2, '0')}/${tx.createdAt.year}';

    String fmtAmt(double v) {
      final parts = v.toStringAsFixed(2).split('.');
      final buf = StringBuffer();
      final s2 = parts[0];
      for (int i = 0; i < s2.length; i++) {
        if (i > 0 && (s2.length - i) % 3 == 0) buf.write(',');
        buf.write(s2[i]);
      }
      return '$currencySymbol$buf.${parts[1]}';
    }

    const border4  = pw.BorderSide(color: PdfColors.grey400, width: 0.5);
    const border6  = pw.BorderSide(color: PdfColors.grey600, width: 0.8);
    const outerBox = pw.BoxDecoration(border: pw.Border(top: border6, bottom: border6, left: border6, right: border6));
    const divB     = pw.BoxDecoration(border: pw.Border(bottom: border4));

    pw.Widget tx_(String v, {pw.Font? f, double? s, PdfColor? c,
        pw.TextAlign a = pw.TextAlign.left}) =>
        pw.Text(v, textAlign: a,
            style: pw.TextStyle(font: f ?? r, fontSize: s ?? fs, color: c));

    pw.Widget pad(pw.Widget w, [pw.EdgeInsets? e]) =>
        pw.Padding(padding: e ?? const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 3), child: w);

    // Items table rows
    final itemRows = tx.items.asMap().entries.map((e) {
      final item = e.value;
      return pw.TableRow(children: [
        pad(tx_('${e.key + 1}', a: pw.TextAlign.center, s: fs - 1)),
        pad(tx_(item.displayName, f: b, s: fs - 1)),
        pad(tx_('—', a: pw.TextAlign.center, s: fs - 1)),
        pad(tx_('${item.quantity}', a: pw.TextAlign.center, s: fs - 1)),
        pad(tx_('—', a: pw.TextAlign.center, s: fs - 1)),
        pad(tx_(fmtAmt(item.price), a: pw.TextAlign.right, s: fs - 1)),
        pad(tx_(fmtAmt(item.total), f: b, a: pw.TextAlign.right, s: fs - 1)),
      ]);
    }).toList();

    final doc = pw.Document();
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.all(20),
      build: (_) => pw.Container(
        decoration: outerBox,
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [

          // ── Title ──────────────────────────────────────────────────────
          pw.Container(
            decoration: divB,
            padding: const pw.EdgeInsets.symmetric(vertical: 6),
            child: pw.Center(child: tx_(q == null ? 'Tax Invoice' : 'Quotation', f: b, s: fs + 1)),
          ),

          // ── Company info (left) | Invoice details (right) ──────────────
          pw.Table(
            border: const pw.TableBorder(bottom: border4, verticalInside: border4),
            columnWidths: const {0: pw.FlexColumnWidth(60), 1: pw.FlexColumnWidth(40)},
            children: [pw.TableRow(children: [
              pw.Padding(
                padding: const pw.EdgeInsets.all(8),
                child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  pw.Container(
                    width: 56, height: 56,
                    decoration: pw.BoxDecoration(
                      color: PdfColors.grey200,
                      border: pw.Border.all(color: PdfColors.grey400, width: 0.5),
                    ),
                    child: logoImage != null
                        ? pw.Image(logoImage, fit: pw.BoxFit.contain)
                        : pw.Center(child: tx_('Image', s: 7, c: PdfColors.grey500)),
                  ),
                  pw.SizedBox(width: 10),
                  pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                    tx_(storeName.isNotEmpty ? storeName : 'Company', f: b, s: 16),
                    pw.SizedBox(height: 3),
                    if (storeAddress.isNotEmpty) tx_(storeAddress, s: fs - 1, c: PdfColors.grey700),
                    pw.SizedBox(height: 2),
                    pw.Row(children: [
                      if (storePhone.isNotEmpty) ...[
                        tx_('Phone: ', s: fs - 1, c: PdfColors.grey700),
                        tx_(storePhone, f: b, s: fs - 1),
                        pw.SizedBox(width: 8),
                      ],
                      if (storeEmail.isNotEmpty) ...[
                        tx_('Email: ', s: fs - 1, c: PdfColors.grey700),
                        tx_(storeEmail, f: b, s: fs - 1),
                      ],
                    ]),
                    pw.SizedBox(height: 2),
                    pw.Row(children: [
                      if (storeGstin.isNotEmpty) ...[
                        tx_('GSTIN: ', s: fs - 1, c: PdfColors.grey700),
                        tx_(storeGstin, f: b, s: fs - 1),
                        pw.SizedBox(width: 8),
                      ],
                    ]),
                  ])),
                ]),
              ),
              pw.Padding(
                padding: const pw.EdgeInsets.all(10),
                child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  pw.RichText(text: pw.TextSpan(children: [
                    pw.TextSpan(text: q == null ? 'Invoice No.: ' : 'Quotation No.: ', style: pw.TextStyle(font: r, fontSize: fs - 1, color: PdfColors.grey700)),
                    pw.TextSpan(text: invoiceNo, style: pw.TextStyle(font: b, fontSize: fs - 1)),
                  ])),
                  pw.SizedBox(height: 4),
                  pw.RichText(text: pw.TextSpan(children: [
                    pw.TextSpan(text: 'Date: ', style: pw.TextStyle(font: r, fontSize: fs - 1, color: PdfColors.grey700)),
                    pw.TextSpan(text: dateStr, style: pw.TextStyle(font: b, fontSize: fs - 1)),
                  ])),
                  if (q != null) ...[
                    pw.SizedBox(height: 4),
                    pw.RichText(text: pw.TextSpan(children: [
                      pw.TextSpan(text: 'Valid till: ', style: pw.TextStyle(font: r, fontSize: fs - 1, color: PdfColors.grey700)),
                      pw.TextSpan(text: _fmtDate(q.validTill), style: pw.TextStyle(font: b, fontSize: fs - 1)),
                    ])),
                  ],
                ]),
              ),
            ])],
          ),

          // ── Bill To (left) | Ship To (right) ──────────────────────────
          pw.Table(
            border: const pw.TableBorder(bottom: border4, verticalInside: border4),
            columnWidths: const {0: pw.FlexColumnWidth(50), 1: pw.FlexColumnWidth(50)},
            children: [pw.TableRow(children: [
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  tx_(q == null ? 'Bill To:' : 'Quotation To:', f: b, s: fs - 0.5),
                  pw.SizedBox(height: 3),
                  tx_(tx.customerName?.isNotEmpty == true ? tx.customerName! : 'Walk-In Customer', s: fs - 1),
                  if (tx.customerPhone != null && tx.customerPhone!.isNotEmpty) ...[
                    pw.SizedBox(height: 2),
                    tx_(tx.customerPhone!, s: fs - 1.5, c: PdfColors.grey700),
                  ],
                  if (q != null && q.customerGstin.isNotEmpty) ...[
                    pw.SizedBox(height: 2),
                    tx_('GSTIN: ${q.customerGstin}', s: fs - 1.5, c: PdfColors.grey700),
                  ],
                  if (q != null && q.customerAddress.isNotEmpty) ...[
                    pw.SizedBox(height: 2),
                    tx_(q.customerAddress, s: fs - 1.5, c: PdfColors.grey700),
                  ],
                ]),
              ),
              if (q == null) pw.Padding(
                padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  tx_('Ship To:', f: b, s: fs - 0.5),
                  pw.SizedBox(height: 3),
                  tx_(tx.customerName?.isNotEmpty == true ? tx.customerName! : '—', s: fs - 1, c: PdfColors.grey700),
                ]),
              ),
            ])],
          ),

          // ── Items table ────────────────────────────────────────────────
          pw.Table(
            border: const pw.TableBorder(bottom: border4, horizontalInside: border4, verticalInside: border4),
            columnWidths: const {
              0: pw.FixedColumnWidth(16),
              1: pw.FlexColumnWidth(3.5),
              2: pw.FixedColumnWidth(46),
              3: pw.FixedColumnWidth(38),
              4: pw.FixedColumnWidth(32),
              5: pw.FixedColumnWidth(74),
              6: pw.FixedColumnWidth(68),
            },
            children: [
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                children: [
                  for (final h in [
                    ('#',                         pw.TextAlign.center),
                    ('Item name',                 pw.TextAlign.left),
                    ('HSN/SAC',                   pw.TextAlign.center),
                    ('Qty',                       pw.TextAlign.center),
                    ('Unit',                      pw.TextAlign.center),
                    ('Price/Unit($currencySymbol)', pw.TextAlign.right),
                    ('Amount($currencySymbol)',    pw.TextAlign.right),
                  ])
                    pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 5),
                      child: tx_(h.$1, f: b, s: fs - 2.5, a: h.$2),
                    ),
                ],
              ),
              ...itemRows,
              // TOTAL row
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: PdfColors.grey100),
                children: [
                  pw.SizedBox(),
                  pad(tx_('Total', f: b, s: fs - 1)),
                  pw.SizedBox(),
                  pad(tx_('$totalQty', f: b, a: pw.TextAlign.center, s: fs - 1)),
                  pw.SizedBox(),
                  pw.SizedBox(),
                  pad(tx_(fmtAmt(tx.total), f: b, a: pw.TextAlign.right, s: fs - 1)),
                ],
              ),
            ],
          ),

          // ── Sub Total (left) | Total+words (right) ─────────────────────
          pw.Table(
            border: const pw.TableBorder(bottom: border4, verticalInside: border4),
            columnWidths: const {0: pw.FlexColumnWidth(50), 1: pw.FlexColumnWidth(50)},
            children: [pw.TableRow(children: [
              pw.Padding(
                padding: const pw.EdgeInsets.all(8),
                child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  pw.RichText(text: pw.TextSpan(children: [
                    pw.TextSpan(text: 'Sub Total: ', style: pw.TextStyle(font: r, fontSize: fs - 0.5, color: PdfColors.grey700)),
                    pw.TextSpan(text: fmtAmt(tx.subtotal), style: pw.TextStyle(font: b, fontSize: fs - 0.5)),
                  ])),
                  if (tx.discountAmount > 0) ...[
                    pw.SizedBox(height: 2),
                    pw.RichText(text: pw.TextSpan(children: [
                      pw.TextSpan(text: 'Discount: ', style: pw.TextStyle(font: r, fontSize: fs - 0.5, color: PdfColors.grey700)),
                      pw.TextSpan(text: '-${fmtAmt(tx.discountAmount)}', style: pw.TextStyle(font: b, fontSize: fs - 0.5, color: PdfColors.green800)),
                    ])),
                  ],
                  if (tx.taxAmount > 0) ...[
                    pw.SizedBox(height: 2),
                    pw.RichText(text: pw.TextSpan(children: [
                      pw.TextSpan(text: '$taxLabel ($taxRate%): ', style: pw.TextStyle(font: r, fontSize: fs - 0.5, color: PdfColors.grey700)),
                      pw.TextSpan(text: fmtAmt(tx.taxAmount), style: pw.TextStyle(font: b, fontSize: fs - 0.5)),
                    ])),
                  ],
                ]),
              ),
              pw.Padding(
                padding: const pw.EdgeInsets.all(8),
                child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  pw.RichText(text: pw.TextSpan(children: [
                    pw.TextSpan(text: 'Total: ', style: pw.TextStyle(font: r, fontSize: fs - 0.5, color: PdfColors.grey700)),
                    pw.TextSpan(text: fmtAmt(tx.total), style: pw.TextStyle(font: b, fontSize: fs - 0.5)),
                  ])),
                  pw.SizedBox(height: 2),
                  tx_('(${_numberToWords(tx.total)})', s: fs - 2, c: PdfColors.grey600),
                ]),
              ),
            ])],
          ),

          // ── Received | Balance ─────────────────────────────────────────
          if (q == null) pw.Container(
            decoration: divB,
            padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            child: pw.Row(children: [
              pw.RichText(text: pw.TextSpan(children: [
                pw.TextSpan(text: 'Received: ', style: pw.TextStyle(font: r, fontSize: fs - 0.5, color: PdfColors.grey700)),
                pw.TextSpan(text: fmtAmt(tx.total), style: pw.TextStyle(font: b, fontSize: fs - 0.5)),
              ])),
              pw.SizedBox(width: 24),
              pw.RichText(text: pw.TextSpan(children: [
                pw.TextSpan(text: 'Balance: ', style: pw.TextStyle(font: r, fontSize: fs - 0.5, color: PdfColors.grey700)),
                pw.TextSpan(text: fmtAmt(0.0), style: pw.TextStyle(font: b, fontSize: fs - 0.5)),
              ])),
            ]),
          ),

          // ── Payment Mode ───────────────────────────────────────────────
          if (q == null) pw.Container(
            decoration: divB,
            padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            child: pw.RichText(text: pw.TextSpan(children: [
              pw.TextSpan(text: 'Payment Mode: ', style: pw.TextStyle(font: r, fontSize: fs - 0.5, color: PdfColors.grey700)),
              pw.TextSpan(text: tx.paymentMethod, style: pw.TextStyle(font: b, fontSize: fs - 0.5)),
            ])),
          ),

          // ── Terms (left) | For: StoreName + Signatory (right) ─────────
          pw.Table(
            border: const pw.TableBorder(verticalInside: border4),
            columnWidths: const {0: pw.FlexColumnWidth(55), 1: pw.FlexColumnWidth(45)},
            children: [pw.TableRow(children: [
              pw.Padding(
                padding: const pw.EdgeInsets.all(8),
                child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  tx_('Terms & Conditions:', f: b, s: fs - 0.5),
                  pw.SizedBox(height: 3),
                  tx_(storeTerms.isNotEmpty ? storeTerms : receiptFooter.isNotEmpty ? receiptFooter : 'Thanks for doing business with us!',
                      s: fs - 1.5, c: PdfColors.grey600),
                ]),
              ),
              pw.Padding(
                padding: const pw.EdgeInsets.all(8),
                child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  tx_('For ${storeName.isNotEmpty ? storeName : "Company"}:', f: b, s: fs - 0.5),
                  pw.SizedBox(height: 36),
                  pw.Center(child: tx_('Authorized Signatory', s: fs - 1.5, c: PdfColors.grey600)),
                  pw.SizedBox(height: 8),
                ]),
              ),
            ])],
          ),

        ]),
      ),
    ));
    return doc.save();
  }

  // ── GST Tax Invoice (structured layout with amount-in-words section) ───────
  static Future<Uint8List> _buildGstPdf(
    TransactionRecord tx, {
    required String storeName,
    required String storeAddress,
    String storePhone = '',
    String storeEmail = '',
    String storeGstin = '',
    required String receiptFooter,
    required String taxLabel,
    required String taxRate,
    required String currencySymbol,
    String storeTerms = '',
    String logoPath = '',
    QuotationDetails? quotation,
  }) async {
    final q = quotation;
    await preWarm();
    final r = _regular!;
    final b = _bold!;

    pw.ImageProvider? logoImage;
    if (logoPath.isNotEmpty) {
      try {
        final bytes = await File(logoPath).readAsBytes();
        logoImage = pw.MemoryImage(bytes);
      } catch (_) {}
    }

    const double fs = 8.5;
    final invoiceNo = tx.displayInvoice;
    final totalQty  = tx.items.fold<int>(0, (s, i) => s + i.quantity);
    final dateStr   = '${tx.createdAt.day.toString().padLeft(2, '0')}-${tx.createdAt.month.toString().padLeft(2, '0')}-${tx.createdAt.year}';

    String fmtAmt(double v) {
      final parts = v.toStringAsFixed(2).split('.');
      final buf = StringBuffer();
      final s2 = parts[0];
      for (int i = 0; i < s2.length; i++) {
        if (i > 0 && (s2.length - i) % 3 == 0) buf.write(',');
        buf.write(s2[i]);
      }
      return '$currencySymbol$buf.${parts[1]}';
    }

    const border4  = pw.BorderSide(color: PdfColors.grey400, width: 0.5);
    const border6  = pw.BorderSide(color: PdfColors.grey600, width: 0.8);
    const outerBox = pw.BoxDecoration(border: pw.Border(top: border6, bottom: border6, left: border6, right: border6));
    const divB     = pw.BoxDecoration(border: pw.Border(bottom: border4));

    pw.Widget tx_(String v, {pw.Font? f, double? s, PdfColor? c,
        pw.TextAlign a = pw.TextAlign.left}) =>
        pw.Text(v, textAlign: a,
            style: pw.TextStyle(font: f ?? r, fontSize: s ?? fs, color: c));

    pw.Widget pad(pw.Widget w, [pw.EdgeInsets? e]) =>
        pw.Padding(padding: e ?? const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 3), child: w);

    pw.Widget amtRow(String lbl, String val, {bool bold = false, PdfColor? vc}) =>
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
          child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
            tx_(lbl, f: bold ? b : r, s: fs - 0.5, c: bold ? null : PdfColors.grey700),
            tx_(val, f: bold ? b : r, s: fs - 0.5, c: vc),
          ]),
        );

    // Items table rows
    final itemRows = tx.items.asMap().entries.map((e) {
      final item = e.value;
      return pw.TableRow(children: [
        pad(tx_('${e.key + 1}', a: pw.TextAlign.center, s: fs - 1)),
        pad(tx_(item.displayName, f: b, s: fs - 1)),
        pad(tx_('—', a: pw.TextAlign.center, s: fs - 1)),
        pad(tx_('${item.quantity}', a: pw.TextAlign.center, s: fs - 1)),
        pad(tx_('—', a: pw.TextAlign.center, s: fs - 1)),
        pad(tx_(fmtAmt(item.price), a: pw.TextAlign.right, s: fs - 1)),
        pad(tx_(fmtAmt(item.total), f: b, a: pw.TextAlign.right, s: fs - 1)),
      ]);
    }).toList();

    final doc = pw.Document();
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(20),
      build: (_) => pw.Container(
        decoration: outerBox,
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [

          // ── Title ──────────────────────────────────────────────────────
          pw.Container(
            decoration: divB,
            padding: const pw.EdgeInsets.symmetric(vertical: 6),
            child: pw.Center(child: tx_(q == null ? 'Tax Invoice' : 'Quotation', f: b, s: fs + 2)),
          ),

          // ── Company info (left) | Invoice No. (mid) | Date (right) ────
          pw.Table(
            border: const pw.TableBorder(bottom: border4, verticalInside: border4),
            columnWidths: const {
              0: pw.FlexColumnWidth(58),
              1: pw.FlexColumnWidth(21),
              2: pw.FlexColumnWidth(21),
            },
            children: [pw.TableRow(children: [
              pw.Padding(
                padding: const pw.EdgeInsets.all(8),
                child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  pw.Container(
                    width: 52, height: 52,
                    decoration: pw.BoxDecoration(
                      color: PdfColors.grey200,
                      border: pw.Border.all(color: PdfColors.grey400, width: 0.5),
                    ),
                    child: logoImage != null
                        ? pw.Image(logoImage, fit: pw.BoxFit.contain)
                        : pw.Center(child: tx_('IMG', s: 7, c: PdfColors.grey500)),
                  ),
                  pw.SizedBox(width: 10),
                  pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                    tx_(storeName.isNotEmpty ? storeName : 'Company', f: b, s: 13),
                    pw.SizedBox(height: 3),
                    if (storeAddress.isNotEmpty) tx_(storeAddress, s: fs - 1.5, c: PdfColors.grey700),
                    if (storePhone.isNotEmpty) ...[
                      pw.SizedBox(height: 2),
                      tx_('Phone no.: $storePhone', s: fs - 1.5, c: PdfColors.grey700),
                    ],
                    if (storeEmail.isNotEmpty) ...[
                      pw.SizedBox(height: 2),
                      tx_('Email: $storeEmail', s: fs - 1.5, c: PdfColors.grey700),
                    ],
                    if (storeGstin.isNotEmpty) ...[
                      pw.SizedBox(height: 2),
                      tx_('GSTIN: $storeGstin', f: b, s: fs - 1.5),
                    ],
                  ])),
                ]),
              ),
              pw.Padding(
                padding: const pw.EdgeInsets.all(8),
                child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
                  tx_(q == null ? 'Invoice No.' : 'Quotation No.', f: b, s: fs - 1, a: pw.TextAlign.center),
                  pw.SizedBox(height: 6),
                  tx_(invoiceNo, s: fs - 1, a: pw.TextAlign.center),
                ]),
              ),
              pw.Padding(
                padding: const pw.EdgeInsets.all(8),
                child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
                  tx_('Date', f: b, s: fs - 1, a: pw.TextAlign.center),
                  pw.SizedBox(height: 6),
                  tx_(dateStr, s: fs - 1, a: pw.TextAlign.center),
                  if (q != null) ...[
                    pw.SizedBox(height: 8),
                    tx_('Valid till', f: b, s: fs - 1, a: pw.TextAlign.center),
                    pw.SizedBox(height: 6),
                    tx_(_fmtDate(q.validTill), s: fs - 1, a: pw.TextAlign.center),
                  ],
                ]),
              ),
            ])],
          ),

          // ── Bill To (left) | Ship To (right) ──────────────────────────
          pw.Table(
            border: const pw.TableBorder(bottom: border4, verticalInside: border4),
            columnWidths: const {0: pw.FlexColumnWidth(50), 1: pw.FlexColumnWidth(50)},
            children: [pw.TableRow(children: [
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  tx_(q == null ? 'Bill To' : 'Quotation To', f: b, s: fs - 0.5),
                  pw.SizedBox(height: 3),
                  tx_(tx.customerName?.isNotEmpty == true ? tx.customerName! : 'Walk-In Customer', f: b, s: fs - 0.5),
                  if (tx.customerPhone != null && tx.customerPhone!.isNotEmpty) ...[
                    pw.SizedBox(height: 2),
                    tx_(tx.customerPhone!, s: fs - 1.5, c: PdfColors.grey700),
                  ],
                  if (q != null && q.customerGstin.isNotEmpty) ...[
                    pw.SizedBox(height: 2),
                    tx_('GSTIN: ${q.customerGstin}', s: fs - 1.5, c: PdfColors.grey700),
                  ],
                  if (q != null && q.customerAddress.isNotEmpty) ...[
                    pw.SizedBox(height: 2),
                    tx_(q.customerAddress, s: fs - 1.5, c: PdfColors.grey700),
                  ],
                ]),
              ),
              if (q == null) pw.Padding(
                padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  tx_('Ship To', f: b, s: fs - 0.5),
                  pw.SizedBox(height: 3),
                  tx_(tx.customerName?.isNotEmpty == true ? tx.customerName! : '—', s: fs - 1.5, c: PdfColors.grey700),
                ]),
              ),
            ])],
          ),

          // ── Items table ────────────────────────────────────────────────
          pw.Table(
            border: const pw.TableBorder(bottom: border4, horizontalInside: border4, verticalInside: border4),
            columnWidths: const {
              0: pw.FixedColumnWidth(16),
              1: pw.FlexColumnWidth(3.5),
              2: pw.FixedColumnWidth(44),
              3: pw.FixedColumnWidth(36),
              4: pw.FixedColumnWidth(28),
              5: pw.FixedColumnWidth(64),
              6: pw.FixedColumnWidth(60),
            },
            children: [
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                children: [
                  for (final h in [
                    ('#',             pw.TextAlign.center),
                    ('Item name',     pw.TextAlign.left),
                    ('HSN/SAC',       pw.TextAlign.center),
                    ('Qty',           pw.TextAlign.center),
                    ('Unit',          pw.TextAlign.center),
                    ('Price/Unit',    pw.TextAlign.right),
                    ('Amount',        pw.TextAlign.right),
                  ])
                    pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 5),
                      child: tx_(h.$1, f: b, s: fs - 2.5, a: h.$2),
                    ),
                ],
              ),
              ...itemRows,
              // TOTAL row
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: PdfColors.grey100),
                children: [
                  pw.SizedBox(),
                  pad(tx_('Total', f: b, s: fs - 1)),
                  pw.SizedBox(),
                  pad(tx_('$totalQty', f: b, a: pw.TextAlign.center, s: fs - 1)),
                  pw.SizedBox(),
                  pw.SizedBox(),
                  pad(tx_(fmtAmt(tx.total), f: b, a: pw.TextAlign.right, s: fs - 1)),
                ],
              ),
            ],
          ),

          // ── Invoice in Words + payment (left) | Amounts (right) ────────
          pw.Table(
            border: const pw.TableBorder(bottom: border4, verticalInside: border4),
            columnWidths: const {0: pw.FlexColumnWidth(55), 1: pw.FlexColumnWidth(45)},
            children: [pw.TableRow(children: [
              pw.Padding(
                padding: const pw.EdgeInsets.all(8),
                child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  tx_(q == null ? 'Invoice Amount in Words' : 'Amount in Words', f: b, s: fs - 0.5),
                  pw.SizedBox(height: 4),
                  tx_(_numberToWords(tx.total), s: fs - 1.5, c: PdfColors.grey700),
                  if (q == null) ...[
                    pw.SizedBox(height: 8),
                    tx_('Payment mode', f: b, s: fs - 0.5),
                    pw.SizedBox(height: 3),
                    tx_(tx.paymentMethod.isNotEmpty
                        ? '${tx.paymentMethod[0].toUpperCase()}${tx.paymentMethod.substring(1)}'
                        : '—',
                        s: fs - 1, c: PdfColors.grey700),
                  ],
                ]),
              ),
              pw.Padding(
                padding: const pw.EdgeInsets.all(8),
                child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
                  amtRow('Sub Total', fmtAmt(tx.subtotal)),
                  if (tx.discountAmount > 0)
                    amtRow('Discount', '-${fmtAmt(tx.discountAmount)}', vc: PdfColors.green800),
                  if (_handRoundOff(tx) > 0)
                    amtRow('Round off', '-${fmtAmt(_handRoundOff(tx))}'),
                  if (tx.taxAmount > 0)
                    amtRow('$taxLabel ($taxRate%)', fmtAmt(tx.taxAmount)),
                  pw.Divider(thickness: 0.5, color: PdfColors.grey400),
                  amtRow('Total', fmtAmt(tx.total), bold: true),
                  if (q == null) ...[
                    pw.Divider(thickness: 0.5, color: PdfColors.grey400),
                    amtRow('Received', fmtAmt(tx.total)),
                    amtRow('Balance', fmtAmt(0.0)),
                  ],
                ]),
              ),
            ])],
          ),

          // ── Terms & Conditions ─────────────────────────────────────────
          pw.Container(
            decoration: divB,
            padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              tx_('Terms and conditions', f: b, s: fs - 0.5),
              pw.SizedBox(height: 3),
              tx_(storeTerms.isNotEmpty ? storeTerms : receiptFooter.isNotEmpty ? receiptFooter : 'Thanks for doing business with us!',
                  s: fs - 1.5, c: PdfColors.grey600),
            ]),
          ),

          // ── For: StoreName (left) | Authorized Signatory (right) ───────
          pw.Table(
            border: const pw.TableBorder(verticalInside: border4),
            columnWidths: const {0: pw.FlexColumnWidth(55), 1: pw.FlexColumnWidth(45)},
            children: [pw.TableRow(children: [
              pw.Padding(
                padding: const pw.EdgeInsets.all(8),
                child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  tx_('For : ${storeName.isNotEmpty ? storeName : "Company"}', f: b, s: fs - 0.5),
                  pw.SizedBox(height: 32),
                ]),
              ),
              pw.Padding(
                padding: const pw.EdgeInsets.all(8),
                child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
                  pw.SizedBox(height: 28),
                  pw.Center(child: tx_('Authorized Signatory', f: b, s: fs - 0.5, c: PdfColors.grey700)),
                  pw.SizedBox(height: 8),
                ]),
              ),
            ])],
          ),

        ]),
      ),
    ));
    return doc.save();
  }

  // ── Simple / Jhon-Company style modern invoice ────────────────────────────
  static Future<Uint8List> _buildSimplePdf(
    TransactionRecord tx, {
    required String storeName,
    required String storeAddress,
    String storePhone = '',
    String storeEmail = '',
    String storeGstin = '',
    required String receiptFooter,
    required String taxLabel,
    required String taxRate,
    required String currencySymbol,
    String storeTerms = '',
    String logoPath = '',
    QuotationDetails? quotation,
  }) async {
    final q = quotation;
    await preWarm();
    final r = _regular!;
    final b = _bold!;

    pw.ImageProvider? logoImage;
    if (logoPath.isNotEmpty) {
      try {
        final bytes = await File(logoPath).readAsBytes();
        logoImage = pw.MemoryImage(bytes);
      } catch (_) {}
    }

    const double fs = 8.5;
    final invoiceNo = tx.displayInvoice;
    final dateStr   = '${tx.createdAt.day.toString().padLeft(2, '0')}/${tx.createdAt.month.toString().padLeft(2, '0')}/${tx.createdAt.year}';

    // Long date: DD MMMM YYYY
    const monthNames = ['January','February','March','April','May','June','July','August','September','October','November','December'];
    final longDate = '${tx.createdAt.day.toString().padLeft(2,'0')} ${monthNames[tx.createdAt.month - 1]} ${tx.createdAt.year}';

    String fmtAmt(double v) {
      final parts = v.toStringAsFixed(2).split('.');
      final buf = StringBuffer();
      final s2 = parts[0];
      for (int i = 0; i < s2.length; i++) {
        if (i > 0 && (s2.length - i) % 3 == 0) buf.write(',');
        buf.write(s2[i]);
      }
      return '$currencySymbol$buf.${parts[1]}';
    }

    const darkColor = PdfColor.fromInt(0xFF1A1A2E);

    pw.Widget tx_(String v, {pw.Font? f, double? s, PdfColor? c,
        pw.TextAlign a = pw.TextAlign.left}) =>
        pw.Text(v, textAlign: a,
            style: pw.TextStyle(font: f ?? r, fontSize: s ?? fs, color: c));

    pw.Widget pad(pw.Widget w, [pw.EdgeInsets? e]) =>
        pw.Padding(padding: e ?? const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4), child: w);

    pw.Widget summaryRow(String lbl, String val, {bool bold = false}) =>
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 2),
          child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
            tx_(lbl, f: bold ? b : r, s: fs - 0.5, c: bold ? darkColor : PdfColors.grey700),
            tx_(val, f: bold ? b : r, s: fs - 0.5, c: bold ? darkColor : null),
          ]),
        );

    // Items rows
    final itemRows = tx.items.asMap().entries.map((e) {
      final item = e.value;
      return pw.TableRow(children: [
        pad(tx_('${e.key + 1}', a: pw.TextAlign.center, s: fs - 1)),
        pad(tx_(item.displayName, s: fs - 1)),
        pad(tx_(fmtAmt(item.price), a: pw.TextAlign.right, s: fs - 1)),
        pad(tx_('${item.quantity}', a: pw.TextAlign.center, s: fs - 1)),
        pad(tx_(fmtAmt(item.total), f: b, a: pw.TextAlign.right, s: fs - 1)),
      ]);
    }).toList();

    final doc = pw.Document();
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(28),
      build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [

        // ── 1. Top header: logo + company | INVOICE label ──────────────
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          // Logo box
          pw.Container(
            width: 48, height: 48,
            decoration: pw.BoxDecoration(
              color: PdfColors.grey200,
              border: pw.Border.all(color: PdfColors.grey400, width: 0.5),
            ),
            child: logoImage != null
                ? pw.Image(logoImage, fit: pw.BoxFit.contain)
                : pw.Center(child: tx_('IMG', s: 7, c: PdfColors.grey500)),
          ),
          pw.SizedBox(width: 10),
          // Company details
          pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            tx_(storeName.isNotEmpty ? storeName : 'Company', f: b, s: fs + 5),
            pw.SizedBox(height: 3),
            if (storeAddress.isNotEmpty) tx_(storeAddress, s: fs - 1.5, c: PdfColors.grey600),
            pw.Row(children: [
              if (storePhone.isNotEmpty) ...[
                tx_(storePhone, s: fs - 1.5, c: PdfColors.grey600),
                if (storeEmail.isNotEmpty) tx_('  |  ', s: fs - 1.5, c: PdfColors.grey500),
              ],
              if (storeEmail.isNotEmpty) tx_(storeEmail, s: fs - 1.5, c: PdfColors.grey600),
            ]),
          ])),
          // INVOICE label + date
          pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
            tx_(q == null ? 'INVOICE' : 'QUOTATION', f: b, s: fs + 12, c: darkColor),
            pw.SizedBox(height: 4),
            tx_('DATE. $dateStr', s: fs - 1, c: PdfColors.grey600),
          ]),
        ]),

        pw.SizedBox(height: 12),
        pw.Divider(color: darkColor, thickness: 1.0),
        pw.SizedBox(height: 8),

        // ── 2. INVOICE TO | SHIP TO ───────────────────────────────────
        pw.Table(
          border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.4),
          columnWidths: const {0: pw.FlexColumnWidth(1), 1: pw.FlexColumnWidth(1)},
          children: [pw.TableRow(children: [
            pw.Padding(
              padding: const pw.EdgeInsets.all(8),
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                tx_(q == null ? 'INVOICE TO' : 'QUOTATION TO', f: b, s: fs - 2, c: PdfColors.grey600),
                pw.SizedBox(height: 4),
                tx_(tx.customerName?.isNotEmpty == true ? tx.customerName! : 'Walk-In Customer',
                    f: b, s: fs + 0.5),
                // A quotation carries the customer's own address; a bill
                // shows the shop's here, as it always has.
                if (q == null && storeAddress.isNotEmpty) ...[
                  pw.SizedBox(height: 2),
                  tx_(storeAddress, s: fs - 1.5, c: PdfColors.grey600),
                ],
                if (q != null && q.customerAddress.isNotEmpty) ...[
                  pw.SizedBox(height: 2),
                  tx_(q.customerAddress, s: fs - 1.5, c: PdfColors.grey600),
                ],
                if (tx.customerPhone?.isNotEmpty == true) ...[
                  pw.SizedBox(height: 2),
                  tx_(tx.customerPhone!, s: fs - 1.5, c: PdfColors.grey600),
                ],
                if (q != null && q.customerGstin.isNotEmpty) ...[
                  pw.SizedBox(height: 2),
                  tx_('GSTIN: ${q.customerGstin}', s: fs - 1.5, c: PdfColors.grey600),
                ],
              ]),
            ),
            if (q == null) pw.Padding(
              padding: const pw.EdgeInsets.all(8),
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                tx_('SHIP TO', f: b, s: fs - 2, c: PdfColors.grey600),
                pw.SizedBox(height: 4),
                tx_(tx.customerName?.isNotEmpty == true ? tx.customerName! : 'Walk-In Customer',
                    f: b, s: fs + 0.5),
                if (storeAddress.isNotEmpty) ...[
                  pw.SizedBox(height: 2),
                  tx_(storeAddress, s: fs - 1.5, c: PdfColors.grey600),
                ],
                if (tx.customerPhone?.isNotEmpty == true) ...[
                  pw.SizedBox(height: 2),
                  tx_(tx.customerPhone!, s: fs - 1.5, c: PdfColors.grey600),
                ],
              ]),
            ),
          ])],
        ),

        pw.SizedBox(height: 10),

        // ── 3. DATE left | INVOICE NO right ───────────────────────────
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          tx_('DATE: $longDate', s: fs - 0.5, c: PdfColors.grey700),
          if (q != null)
            tx_('VALID TILL: ${q.validTill.day.toString().padLeft(2, '0')} ${monthNames[q.validTill.month - 1]} ${q.validTill.year}',
                s: fs - 0.5, c: PdfColors.grey700),
          pw.RichText(text: pw.TextSpan(children: [
            pw.TextSpan(text: q == null ? 'INVOICE NO: ' : 'QUOTATION NO: ', style: pw.TextStyle(font: r, fontSize: fs - 0.5, color: PdfColors.grey700)),
            pw.TextSpan(text: invoiceNo, style: pw.TextStyle(font: b, fontSize: fs - 0.5)),
          ])),
        ]),

        pw.SizedBox(height: 4),
        pw.Divider(color: darkColor, thickness: 1.0),

        // ── 4. Items table header ──────────────────────────────────────
        pw.Table(
          columnWidths: const {
            0: pw.FixedColumnWidth(20),
            1: pw.FlexColumnWidth(4),
            2: pw.FixedColumnWidth(70),
            3: pw.FixedColumnWidth(56),
            4: pw.FixedColumnWidth(66),
          },
          children: [
            pw.TableRow(children: [
              for (final h in [
                ('NO',       pw.TextAlign.center),
                ('ITEM DESCRIPTION', pw.TextAlign.left),
                ('PRICE',    pw.TextAlign.right),
                ('QUANTITY', pw.TextAlign.center),
                ('TOTAL',    pw.TextAlign.right),
              ])
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 5),
                  child: tx_(h.$1, f: b, s: fs - 1.5, a: h.$2),
                ),
            ]),
          ],
        ),

        pw.Divider(color: darkColor, thickness: 0.8),

        // Items
        pw.Table(
          border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: PdfColors.grey300, width: 0.3)),
          columnWidths: const {
            0: pw.FixedColumnWidth(20),
            1: pw.FlexColumnWidth(4),
            2: pw.FixedColumnWidth(70),
            3: pw.FixedColumnWidth(56),
            4: pw.FixedColumnWidth(66),
          },
          children: itemRows,
        ),

        pw.Divider(color: darkColor, thickness: 0.8),

        pw.SizedBox(height: 6),

        // ── 5. TOTAL DUE (left) | Summary (right) ─────────────────────
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            tx_(q == null ? 'TOTAL DUE' : 'TOTAL', f: b, s: fs - 0.5, c: PdfColors.grey600),
            pw.SizedBox(height: 3),
            tx_(fmtAmt(tx.total), f: b, s: fs + 7, c: darkColor),
          ])),
          pw.SizedBox(width: 16),
          pw.SizedBox(
            width: 180,
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
              summaryRow('SUBTOTAL:', fmtAmt(tx.subtotal)),
              if (tx.discountAmount > 0)
                summaryRow('DISCOUNT:', '-${fmtAmt(tx.discountAmount)}'),
              if (_handRoundOff(tx) > 0)
                summaryRow('ROUND OFF:', '-${fmtAmt(_handRoundOff(tx))}'),
              if (tx.taxAmount > 0)
                summaryRow('TAX ($taxRate%):', fmtAmt(tx.taxAmount)),
              pw.Divider(thickness: 0.5, color: PdfColors.grey400),
              summaryRow('GRAND TOTAL:', fmtAmt(tx.total), bold: true),
            ]),
          ),
        ]),

        pw.SizedBox(height: 12),
        pw.Divider(color: darkColor, thickness: 1.0),
        pw.SizedBox(height: 8),

        // ── 6. Payment Info | Terms | For: StoreName ──────────────────
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            tx_(q == null ? 'Payment Info:' : 'Contact:', f: b, s: fs - 0.5),
            pw.SizedBox(height: 4),
            if (storeName.isNotEmpty) tx_(storeName, s: fs - 1, c: PdfColors.grey700),
            if (storePhone.isNotEmpty) tx_(storePhone, s: fs - 1, c: PdfColors.grey700),
            if (storeEmail.isNotEmpty) tx_(storeEmail, s: fs - 1, c: PdfColors.grey700),
          ])),
          pw.SizedBox(width: 8),
          pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            tx_('Terms & Conditions:', f: b, s: fs - 0.5),
            pw.SizedBox(height: 4),
            tx_(storeTerms.isNotEmpty ? storeTerms : receiptFooter.isNotEmpty ? receiptFooter : 'Thanks for doing business with us!',
                s: fs - 1.5, c: PdfColors.grey600),
          ])),
          pw.SizedBox(width: 8),
          pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            tx_('For: ${storeName.isNotEmpty ? storeName : "Company"}', f: b, s: fs - 0.5),
            pw.SizedBox(height: 36),
            pw.Center(child: tx_('Authorized Signatory', s: fs - 1.5, c: PdfColors.grey600)),
          ])),
        ]),

        pw.SizedBox(height: 8),
        pw.Divider(color: darkColor, thickness: 1.0),
        pw.SizedBox(height: 6),

        // ── 7. Bottom bar: address | phone | email ────────────────────
        pw.Center(
          child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.center, children: [
            if (storeAddress.isNotEmpty) tx_(storeAddress, s: fs - 2, c: PdfColors.grey600),
            if (storeAddress.isNotEmpty && (storePhone.isNotEmpty || storeEmail.isNotEmpty))
              tx_('   |   ', s: fs - 2, c: PdfColors.grey500),
            if (storePhone.isNotEmpty) tx_(storePhone, s: fs - 2, c: PdfColors.grey600),
            if (storePhone.isNotEmpty && storeEmail.isNotEmpty)
              tx_('   |   ', s: fs - 2, c: PdfColors.grey500),
            if (storeEmail.isNotEmpty) tx_(storeEmail, s: fs - 2, c: PdfColors.grey600),
          ]),
        ),

      ]),
    ));
    return doc.save();
  }

  // ── The ten Regular templates ────────────────────────────────────────────
  // Professional, Modern, Simple, Enterprise, Minimal, Letter head, Classic,
  // Business, Print Friendly and Crisp. One builder draws all ten: each
  // prints the same figures off the bill — its lines, discount, tax,
  // round-off and total — and only the design differs.

  /// The Regular templates, by the name Settings saves, in picker order.
  static const templateLayouts = [
    'Professional',
    'Modern',
    'Simple',
    'Enterprise',
    'Minimal',
    'Letter head',
    'Classic',
    'Business',
    'Print Friendly',
    'Crisp',
  ];

  static Future<Uint8List> _buildTemplatePdf(
    TransactionRecord tx, {
    required String style,
    required String storeName,
    required String storeAddress,
    String storePhone = '',
    String storeEmail = '',
    String storeGstin = '',
    String storeState = '',
    double? amountTendered,
    required String receiptFooter,
    required String taxLabel,
    required String taxRate,
    required String currencySymbol,
    String storeTerms = '',
    String logoPath = '',
    String storeUpiId = '',
    String docType = 'Invoice',
  }) async {
    await preWarm();
    final sans = _regular!;
    final sansBold = _bold!;
    // Letter head is set in a serif face. Times has no ₹, so that one sign
    // falls back to the bundled font.
    final serif = style == 'Letter head';
    final r = serif ? pw.Font.times() : sans;
    final b = serif ? pw.Font.timesBold() : sansBold;
    pw.ImageProvider? loaded;
    if (logoPath.isNotEmpty) {
      try {
        loaded = pw.MemoryImage(await File(logoPath).readAsBytes());
      } catch (_) {}
    }
    final logo = loaded;

    // ── The look ──
    final grid = style == 'Classic' || style == 'Business';
    final bleed = style == 'Minimal' || style == 'Print Friendly';
    const m = 22.0; // page margin
    final cw = PdfPageFormat.a4.width - 2 * m; // width inside the margins
    // The most one block may take and still sit on a page of its own.
    final pageH = PdfPageFormat.a4.height - 2 * m - 46;
    final fs = grid ? 8.0 : (style == 'Enterprise' ? 7.5 : 8.5);
    const white = PdfColors.white;
    final ink = PdfColor.fromHex('#1F2933');
    final grey = PdfColor.fromHex('#6B7280');
    final hair = PdfColor.fromHex('#E5E7EB');
    final signFill = PdfColor.fromHex('#F3F5F9');
    final accent = PdfColor.fromHex(const {
          'Modern': '#373C45',
          'Simple': '#42A148',
          'Enterprise': '#15AAE0',
          'Minimal': '#0E9B4B',
          'Letter head': '#0A7DC6',
          'Print Friendly': '#2E81F7',
          'Crisp': '#7D3CDF',
        }[style] ??
        '#000000');
    // Headings over the sections, in each template's own colour.
    final headInkColor = switch (style) {
      'Modern' => grey,
      'Simple' => PdfColor.fromHex('#3A9342'),
      'Enterprise' => PdfColor.fromHex('#1899C2'),
      'Minimal' => PdfColor.fromHex('#128A45'),
      'Print Friendly' => PdfColor.fromHex('#2A74E0'),
      'Crisp' => accent,
      _ => ink,
    };
    final headingBold = style == 'Professional' ||
        style == 'Enterprise' ||
        style == 'Letter head' ||
        style == 'Print Friendly' ||
        grid;
    final line = grid || style == 'Professional'
        ? PdfColors.black
        : ink; // rule colour of the boxed templates
    final lineW = grid ? 0.8 : 0.7;

    pw.TextStyle ts({bool bold = false, double? s, PdfColor? c}) =>
        pw.TextStyle(
          font: bold ? b : r,
          fontSize: s ?? fs,
          color: c ?? ink,
          fontFallback: serif ? [bold ? sansBold : sans] : const [],
        );
    // Letter head only. The ₹ is drawn in the sans font, which stands taller
    // than Times and so pushes its line down beside the figures next to it.
    // This is how far, per point of type, to lift such a line back.
    var dropR = 0.0, dropB = 0.0;
    if (serif) {
      final probe = pw.Context(document: PdfDocument());
      dropR = sans.getFont(probe).ascent - r.getFont(probe).ascent;
      dropB = sansBold.getFont(probe).ascent - b.getFont(probe).ascent;
    }
    pw.Widget t(
      String v, {
      bool bold = false,
      double? s,
      PdfColor? c,
      pw.TextAlign a = pw.TextAlign.left,
      int? maxLines,
    }) {
      final w = pw.Text(v,
          textAlign: a,
          maxLines: maxLines,
          style: ts(bold: bold, s: s, c: c));
      final drop = (bold ? dropB : dropR) * (s ?? fs);
      // Figures and other one-line values; a paragraph is left as it falls.
      if (drop <= 0 ||
          v.length > 48 ||
          v.contains('\n') ||
          !v.runes.any((ch) => ch > 0xFF)) {
        return w;
      }
      return pw.Transform.translate(offset: PdfPoint(0, drop), child: w);
    }

    pw.Widget gap(double h) => pw.SizedBox(height: h);
    pw.Widget pad(double p, pw.Widget child) =>
        pw.Padding(padding: pw.EdgeInsets.all(p), child: child);
    // Kept inside the margins on a template whose colour bands run to the
    // paper's edge.
    pw.Widget inset(pw.Widget child) => bleed
        ? pw.Padding(
            padding: const pw.EdgeInsets.symmetric(horizontal: m),
            child: child)
        : child;

    // ── What the bill says ──
    final isQuote = docType == 'Quotation';
    final gst = taxLabel.trim().toUpperCase() == 'GST';
    final fallbackRate = double.tryParse(taxRate) ?? 0;
    final anyRated = tx.items.any((i) => i.taxPercent > 0);
    final tax = tx.taxAmount;
    // As [_taxRows]: a store with no rate and an untaxed bill shows no tax.
    final showTax = tax.abs() > 0.004 || fallbackRate > 0;
    final sub = tx.items.fold<double>(0, (s, i) => s + i.total);
    final net = sub - tx.discountAmount;
    // As [_taxByRate]: the discount is spread across the lines and lowers
    // their tax with it, and a bill rounded down by hand is taxed on what
    // was charged.
    final factor = sub.abs() < 0.005
        ? 1.0
        : (tx.total - net <= -0.5 ? tx.total : net) / sub;
    double rateOf(TransactionItem i) => i.taxPercent > 0
        ? i.taxPercent
        : (anyRated ? 0.0 : fallbackRate);
    double taxOf(TransactionItem i) => i.total * factor * rateOf(i) / 100;
    double discOf(TransactionItem i) =>
        sub.abs() < 0.005 ? 0 : i.total * tx.discountAmount / sub;
    // A bill taken before prices carried their tax has it added on top.
    final onTop = !tx.priceIncludesTax;
    double lineTotal(TransactionItem i) =>
        i.total - discOf(i) + (onTop ? taxOf(i) : 0);
    final lineTax = tx.items.fold<double>(0, (s, i) => s + taxOf(i));
    final taxable = onTop ? net : tx.total - tax;
    final roundOff = _handRoundOff(tx);
    final totalQty = tx.items.fold<int>(0, (s, i) => s + i.quantity);

    String grouped(double v) {
      final s = v.abs().toStringAsFixed(2);
      var whole = s.substring(0, s.length - 3);
      final frac = s.substring(s.length - 3);
      if (currencySymbol == '₹') {
        // The Indian way: 12,34,567.
        if (whole.length > 3) {
          final tail = whole.substring(whole.length - 3);
          final head = whole
              .substring(0, whole.length - 3)
              .replaceAllMapped(RegExp(r'\B(?=(\d{2})+(?!\d))'), (_) => ',');
          whole = '$head,$tail';
        }
      } else {
        whole = whole.replaceAllMapped(
            RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
      }
      return '$whole$frac';
    }

    String money(double v) =>
        '${v < -0.004 ? '-' : ''}$currencySymbol${grouped(v)}';

    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final date =
        '${tx.createdAt.day} ${months[tx.createdAt.month - 1]} ${tx.createdAt.year}';

    final title = isQuote
        ? 'Quotation'
        : tx.isReturn
            ? (tx.isExchange ? 'Exchange' : 'Return')
            : (gst && tx.gstBilled && tax.abs() > 0.004)
                ? 'Tax Invoice'
                : 'Invoice';
    final docWord = isQuote || tx.isReturn ? title : 'Invoice';
    // Paid, part paid or unpaid — sales only.
    final status = isQuote || tx.isReturn
        ? null
        : !tx.isCredit
            ? 'Paid'
            : tx.amountPaid > 0.005
                ? 'Partially Paid'
                : 'Unpaid';
    final statusColor = PdfColor.fromHex(status == 'Paid'
        ? '#12B859'
        : status == 'Unpaid'
            ? '#FBA321'
            : '#1B91EB');
    final payLabel = tx.hybridCash > 0.005 || tx.hybridUpi > 0.005
        ? 'Cash ${money(tx.hybridCash)} + UPI ${money(tx.hybridUpi)}'
        : const {
              'cash': 'Cash',
              'card': 'Card',
              'upi': 'UPI',
              'hybrid': 'Cash + UPI',
            }[tx.paymentMethod] ??
            tx.paymentMethod;
    final details = <(String, String)>[
      ('$docWord #', tx.displayInvoice),
      ('$docWord Date', date),
      ('Time', _fmtTime(tx.createdAt)),
      // Minimal says how the bill was paid under Payment Record instead.
      if (!isQuote && style != 'Minimal') ('Payment', payLabel),
      if (tx.salesperson.isNotEmpty) ('Salesperson', tx.salesperson),
    ];
    // These four carry the shop's phone and email as a line under the title.
    final subtitled = style == 'Simple' ||
        style == 'Minimal' ||
        style == 'Letter head' ||
        style == 'Crisp';
    final contact = [
      if (storePhone.isNotEmpty) 'Phone: $storePhone',
      if (storeEmail.isNotEmpty) storeEmail,
    ];
    final storeRows = <(String, String)>[
      if (style == 'Enterprise') ...[
        if (storeEmail.isNotEmpty) ('Email', storeEmail),
        if (storePhone.isNotEmpty) ('Phone', storePhone),
      ],
      if (storeGstin.isNotEmpty) ('GSTIN', storeGstin),
      // Enterprise gives the state as Place of Supply, beside the number.
      if (storeState.isNotEmpty && style != 'Enterprise')
        ('State', storeState),
      if (!subtitled && style != 'Enterprise') ...[
        if (storePhone.isNotEmpty) ('Phone', storePhone),
        if (storeEmail.isNotEmpty) ('Email', storeEmail),
      ],
    ];
    final customer = tx.customerName?.trim().isNotEmpty == true
        ? tx.customerName!.trim()
        : 'Walk-in Customer';
    final custRows = <(String, String)>[
      if (tx.customerPhone?.trim().isNotEmpty == true)
        ('Phone', tx.customerPhone!.trim()),
    ];
    final words = _numberToWords(tx.total.abs());
    final notes = <(String, String)>[
      if (storeTerms.trim().isNotEmpty)
        ('Terms and Conditions', storeTerms.trim()),
      if (receiptFooter.trim().isNotEmpty)
        ('Additional Notes', receiptFooter.trim()),
    ];

    // The totals: every row above the Total, then what follows it.
    final discPct = tx.subtotal.abs() > 0.005
        ? ' (${_fmtRate(double.parse((tx.discountAmount / tx.subtotal * 100).toStringAsFixed(2)))}%)'
        : '';
    final sums = <(String, String)>[
      ('Sub Total', money(tx.subtotal)),
      if (tx.discountAmount.abs() > 0.004)
        ('Discount$discPct', money(-tx.discountAmount)),
      if (showTax) ('Taxable Amount', money(taxable)),
      if (showTax && gst) ...[
        ('CGST', money(tax / 2)),
        ('SGST', money(tax / 2)),
      ],
      if (showTax && !gst) (taxLabel, money(tax)),
      if (roundOff > 0) ('Round Off', money(-roundOff)),
    ];
    final totalLabel = currencySymbol == '₹' ? 'Total (INR)' : 'Total';
    final after = <(String, String)>[
      if (!isQuote && tx.isCredit) ...[
        ('Paid', money(tx.amountPaid)),
        ('Balance Due', money(tx.balanceDue)),
      ] else if (!isQuote &&
          amountTendered != null &&
          amountTendered - tx.total > 0.005) ...[
        ('Received', money(amountTendered)),
        ('Change', money(amountTendered - tx.total)),
      ],
    ];

    // UPI: the same code the thermal receipt carries. On a split payment
    // only the UPI share is to be scanned.
    final showUpi = storeUpiId.isNotEmpty && !tx.isReturn;
    final qrAmount = tx.hybridUpi > 0 ? tx.hybridUpi : tx.total;
    final upiUrl = 'upi://pay?pa=${Uri.encodeComponent(storeUpiId)}'
        '&pn=${Uri.encodeComponent(storeName)}'
        '&am=${qrAmount.toStringAsFixed(2)}&cu=INR'
        '&tn=${Uri.encodeComponent(tx.displayInvoice)}';

    // ── Pieces ──
    pw.Widget kv(
      String k,
      String v, {
      double kw = 70,
      bool kb = false,
      bool vb = false,
      PdfColor? kc,
      PdfColor? vc,
      double? vs,
      bool spread = false,
    }) =>
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 3.5),
          child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.SizedBox(width: kw, child: t(k, bold: kb, c: kc)),
                pw.Expanded(
                    child: t(v,
                        bold: vb,
                        c: vc,
                        s: vs,
                        a: spread ? pw.TextAlign.right : pw.TextAlign.left)),
              ]),
        );

    // The shop's logo, or its name where it has none.
    pw.Widget brand({double h = 42, double w = 190, PdfColor? c}) =>
        logo != null
            ? pw.Image(logo, width: w, height: h, fit: pw.BoxFit.contain)
            : pw.ConstrainedBox(
                constraints: pw.BoxConstraints(maxWidth: w + 40),
                child: t(storeName, bold: true, s: 15, c: c));

    pw.Widget badge({bool pill = false, PdfColor? color}) => status == null
        ? pw.SizedBox()
        : pw.Container(
            margin: const pw.EdgeInsets.only(left: 7),
            padding: pw.EdgeInsets.symmetric(
                horizontal: pill ? 7.5 : 5.5, vertical: 2.5),
            decoration: pw.BoxDecoration(
                color: color ?? statusColor,
                borderRadius: pw.BorderRadius.circular(pill ? 9 : 3)),
            child: pw.Text(status,
                style: pw.TextStyle(
                    font: sansBold, fontSize: 7.5, color: white)),
          );
    pw.Widget titleRow({
      double s = 15,
      bool bold = true,
      bool pill = false,
      PdfColor? badgeColor,
      PdfColor? c,
    }) =>
        pw.Row(
            mainAxisSize: pw.MainAxisSize.min,
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              t(title, bold: bold, s: s, c: c),
              badge(pill: pill, color: badgeColor),
            ]);

    // Enterprise colours only the headings over the two parties.
    pw.Widget heading(String v, {double? s}) => t(v,
        bold: headingBold,
        c: style == 'Enterprise' ? ink : headInkColor,
        s: s ?? (grid ? 9 : fs + 0.5));

    // Who the bill is from, or to: a heading, the name, the address, then
    // rows such as GSTIN and Phone.
    pw.Widget party(
      String head,
      String name,
      String address,
      List<(String, String)> rows, {
      double ns = 9.5,
      double kw = 38,
      bool kb = false,
      bool vb = false,
      bool colon = false,
      PdfColor? kc,
      PdfColor? c,
      PdfColor? hc,
      bool? hb,
      double? hs,
    }) =>
        pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              t(head,
                  bold: hb ?? headingBold, c: hc ?? headInkColor, s: hs),
              gap(5),
              t(name, bold: true, s: ns, c: c),
              if (address.isNotEmpty) ...[gap(3), t(address, c: c)],
              if (rows.isNotEmpty) gap(4),
              for (final (k, v) in rows)
                kv(colon ? '$k:' : k, v,
                    kw: kw, kb: kb, vb: vb, kc: kc ?? c, vc: c),
            ]);

    pw.Widget qr(double size) => pw.BarcodeWidget(
        barcode: pw.Barcode.qrCode(),
        data: upiUrl,
        width: size,
        height: size,
        drawText: false);
    pw.Widget upiBlock(
            {String head = 'Scan to pay via UPI',
            double size = 62,
            bool styled = false}) =>
        pw.Column(
            // Never taller than what it holds, wherever it is put.
            mainAxisSize: pw.MainAxisSize.min,
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              styled
                  ? heading(head)
                  : t(head, bold: grid, a: pw.TextAlign.center),
              gap(5),
              qr(size),
              gap(4),
              t(storeUpiId,
                  bold: true, s: fs - 1, a: pw.TextAlign.center),
            ]);
    pw.Widget upiRow() => pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                  child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                    heading('UPI Details'),
                    gap(5),
                    kv('UPI', storeUpiId, kw: 30, kc: grey),
                  ])),
              pw.SizedBox(width: 10),
              upiBlock(),
            ]);

    // Terms, or notes: a heading and its text. [loose] cuts the text into
    // pieces, so a block that has to run over a page can break between
    // them (a single piece of text never breaks).
    pw.Widget note((String, String) n, {bool loose = false}) {
      final lines = <String>[];
      if (loose) {
        for (var l in n.$2.split('\n')) {
          while (l.length > 700) {
            var cut = l.lastIndexOf(' ', 700);
            if (cut < 1) cut = 700;
            lines.add(l.substring(0, cut));
            l = l.substring(cut).trimLeft();
          }
          lines.add(l);
        }
      } else {
        lines.add(n.$2);
      }
      return pw.Column(
          mainAxisSize: pw.MainAxisSize.min,
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            heading(n.$1),
            gap(4),
            for (final l in lines) t(l),
          ]);
    }

    pw.Widget signature({double h = 36, bool forBold = false}) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              t('For $storeName', bold: forBold, a: pw.TextAlign.center),
              gap(4),
              pw.Container(height: h, color: signFill),
              gap(4),
              t('Authorised Signatory', a: pw.TextAlign.center),
            ]);

    pw.Widget sumRow(String k, String v, {PdfColor? kc, double v2 = 4.5}) =>
        pw.Padding(
          padding: pw.EdgeInsets.symmetric(vertical: v2),
          child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(child: t(k, c: kc)),
                t(v, bold: true),
              ]),
        );
    // Total between two rules (Modern, Simple, Minimal, Crisp).
    pw.Widget ruledTotal() => pw.Container(
          margin: const pw.EdgeInsets.only(top: 6, bottom: 2),
          padding: const pw.EdgeInsets.symmetric(vertical: 8),
          decoration: pw.BoxDecoration(
              border: pw.Border.symmetric(
                  horizontal: pw.BorderSide(
                      color: PdfColor.fromHex('#27282F'), width: 0.9))),
          child: pw.Row(children: [
            pw.Expanded(child: t(totalLabel, bold: true, s: 12.5)),
            t(money(tx.total), bold: true, s: 12.5),
          ]),
        );
    // Total on a band of the template's colour (Letter head, Print Friendly).
    pw.Widget bandTotal(String label) => pw.Container(
          margin: const pw.EdgeInsets.only(top: 5),
          color: accent,
          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(child: t(label, c: white, s: 11)),
                t(money(tx.total), bold: true, c: white, s: 11),
              ]),
        );
    pw.Widget wordsBlock({PdfColor? hc, bool hb = false, bool caps = false}) =>
        pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              t('$docWord total in words', c: hc, bold: hb),
              gap(4),
              t(caps ? words.toUpperCase() : words, bold: !caps && !hb),
            ]);

    // A full-width box with the grid's rule round it.
    pw.Widget box(pw.Widget child, {double p = 6}) => pw.Container(
        width: double.infinity,
        padding: pw.EdgeInsets.all(p),
        decoration: pw.BoxDecoration(
            border: pw.Border.all(color: line, width: lineW)),
        child: child);

    // ── The items ──
    // R: rate first (Professional, Modern, Simple, Print Friendly, Crisp).
    // G: tax split into CGST and SGST (Enterprise, Minimal, Letter head).
    // C: the full grid with discount and line total (Classic, Business).
    final family = switch (style) {
      'Enterprise' || 'Minimal' || 'Letter head' => 'G',
      'Classic' || 'Business' => 'C',
      _ => 'R',
    };
    final keys = <String>[
      '#',
      'item',
      if (family == 'R') ...[
        'rate',
        'qty',
        if (showTax) ...['pct', 'tax'],
        'amount',
      ] else if (family == 'G') ...[
        if (showTax) 'pct',
        'rate',
        'qty',
        if (showTax) ...(gst ? ['cgst', 'sgst'] : ['tax']),
        'amount',
      ] else ...[
        'rate',
        'qty',
        'amount',
        'disc',
        if (showTax) ...['pct', 'tax'],
        'total',
      ],
    ];
    String head(String k) => switch (style) {
          'Professional' => const {
                '#': '',
                'item': 'ITEM NAME AND DESCRIPTION',
                'rate': 'RATE',
                'qty': 'QTY',
                'amount': 'AMOUNT',
              }[k] ??
              (k == 'pct'
                  ? '${taxLabel.toUpperCase()} RATE'
                  : taxLabel.toUpperCase()),
          'Modern' || 'Simple' || 'Crisp' => const {
                '#': '#',
                'item': 'Item Name & Description',
                'rate': 'Rate',
                'qty': 'QTY',
                'amount': 'AMOUNT',
              }[k] ??
              (k == 'pct' ? '$taxLabel Rate' : taxLabel),
          'Enterprise' || 'Letter head' => const {
                '#': '#',
                'item': 'ITEM NAME & DESCRIPTION',
                'rate': 'RATE',
                'qty': 'Qty',
                'cgst': 'CGST',
                'sgst': 'SGST',
                'amount': 'AMOUNT',
              }[k] ??
              (k == 'pct' ? '$taxLabel %' : taxLabel),
          'Minimal' => const {
                '#': '#',
                'item': 'Item Name & Description',
                'rate': 'Rate',
                'qty': 'Quantity',
                'cgst': 'CGST',
                'sgst': 'SGST',
                'amount': 'AMOUNT',
              }[k] ??
              (k == 'pct' ? '$taxLabel Rate' : taxLabel),
          'Print Friendly' => const {
                '#': '',
                'item': 'Item name/Item description',
                'rate': 'Rate',
                'qty': 'Qty.',
                'amount': 'Amount',
              }[k] ??
              (k == 'pct' ? '$taxLabel Rate' : taxLabel),
          _ => const {
                '#': '#',
                'item': 'ITEM',
                'rate': 'Rate',
                'qty': 'Qty',
                'amount': 'Amount',
                'disc': 'Discount',
                'total': 'Total',
              }[k] ??
              (k == 'pct' ? '$taxLabel %' : taxLabel),
        };
    String cell(String k, int n, TransactionItem i) => switch (k) {
          '#' => '${n + 1}'.padLeft(2, '0'),
          'rate' => money(i.price),
          'qty' => '${i.quantity}',
          'pct' => '${_fmtRate(rateOf(i))}%',
          'tax' => money(taxOf(i)),
          'cgst' || 'sgst' => money(taxOf(i) / 2),
          'amount' => money(i.total),
          'disc' => discOf(i).abs() > 0.004 ? money(discOf(i)) : '—',
          _ => money(lineTotal(i)),
        };
    // The Total row under the lines (Modern, Classic, Business).
    String foot(String k) => switch (k) {
          'item' => 'Total',
          'qty' => '$totalQty',
          'tax' => money(lineTax),
          'cgst' || 'sgst' => money(lineTax / 2),
          'amount' => money(sub),
          'disc' =>
            tx.discountAmount.abs() > 0.004 ? money(tx.discountAmount) : '',
          'total' => money(net + (onTop ? lineTax : 0)),
          _ => '',
        };
    pw.TableColumnWidth width(String k) => switch (k) {
          '#' => pw.FixedColumnWidth(family == 'C' ? 20 : 24),
          'item' => const pw.FlexColumnWidth(),
          'rate' => pw.FixedColumnWidth(family == 'C' ? 56 : 62),
          'qty' => pw.FixedColumnWidth(
              family == 'C' ? 28 : (style == 'Minimal' ? 50 : 36)),
          'pct' => pw.FixedColumnWidth(family == 'C'
              ? 36
              : (family == 'G' && style != 'Minimal' ? 44 : 54)),
          'tax' => pw.FixedColumnWidth(family == 'C' ? 54 : 60),
          'cgst' || 'sgst' => const pw.FixedColumnWidth(56),
          'amount' => pw.FixedColumnWidth(family == 'C' ? 62 : 74),
          'disc' => const pw.FixedColumnWidth(48),
          _ => const pw.FixedColumnWidth(66),
        };
    // Banded header and hairline rows, or a ruled grid.
    final soft = !(grid || style == 'Professional' || style == 'Enterprise');
    pw.TextAlign align(String k) => k == 'item'
        ? pw.TextAlign.left
        : k == '#'
            ? (soft ? pw.TextAlign.left : pw.TextAlign.center)
            : (k == 'amount' || k == 'total') &&
                    (style == 'Enterprise' ||
                        style == 'Minimal' ||
                        style == 'Business')
                ? pw.TextAlign.right
                : pw.TextAlign.center;
    pw.EdgeInsets cellPad(String k) => soft
        ? pw.EdgeInsets.fromLTRB(k == '#' ? 9 : 5, 7, 5, 7)
        : pw.EdgeInsets.symmetric(horizontal: 4, vertical: grid ? 3.5 : 6);
    final headFill = switch (style) {
      'Professional' => PdfColor.fromHex('#E9E9E9'),
      'Enterprise' => PdfColor.fromHex('#E5F8FF'),
      'Letter head' => PdfColor.fromHex('#F0F0F0'),
      'Print Friendly' => PdfColor.fromHex('#E9F2FF'),
      'Classic' || 'Business' => null,
      _ => accent,
    };
    final headInk = style == 'Modern' ||
            style == 'Simple' ||
            style == 'Minimal' ||
            style == 'Crisp'
        ? white
        : ink;
    final headBold = style == 'Professional' ||
        style == 'Letter head' ||
        style == 'Classic';
    final nameBold = !(style == 'Professional' ||
        style == 'Letter head' ||
        style == 'Classic');
    final valueBold =
        style == 'Modern' || style == 'Simple' || style == 'Crisp';
    final descColor =
        style == 'Letter head' || style == 'Print Friendly' ? grey : ink;
    final rounded = soft && style != 'Letter head';
    final hasFoot = style == 'Modern' || grid;

    final table = pw.Table(
      columnWidths: {for (final (n, k) in keys.indexed) n: width(k)},
      border: soft
          ? pw.TableBorder(
              horizontalInside: pw.BorderSide(color: hair, width: 0.6))
          : pw.TableBorder.all(color: line, width: lineW),
      children: [
        pw.TableRow(
          // Printed again at the top of every page a long bill runs on to.
          repeat: true,
          verticalAlignment: pw.TableCellVerticalAlignment.middle,
          decoration: headFill == null
              ? null
              : pw.BoxDecoration(
                  color: headFill,
                  borderRadius: rounded
                      ? const pw.BorderRadius.only(
                          topLeft: pw.Radius.circular(4),
                          topRight: pw.Radius.circular(4))
                      : null),
          children: [
            for (final k in keys)
              pw.Padding(
                padding: soft
                    ? pw.EdgeInsets.fromLTRB(k == '#' ? 9 : 5, 8, 5, 8)
                    : cellPad(k),
                child: t(head(k),
                    bold: headBold,
                    c: headInk,
                    a: align(k),
                    s: style == 'Professional' ? 8 : null),
              ),
          ],
        ),
        for (final (n, i) in tx.items.indexed)
          pw.TableRow(children: [
            for (final k in keys)
              pw.Padding(
                padding: cellPad(k),
                child: k == 'item'
                    ? pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                            // Capped, so no line can grow taller than a
                            // page.
                            t(i.displayName,
                                bold: nameBold,
                                maxLines: 5,
                                s: style == 'Professional' ? 9 : null),
                            if (i.description.trim().isNotEmpty) ...[
                              gap(2.5),
                              t(i.description.trim(),
                                  c: descColor,
                                  maxLines: 8,
                                  s: style == 'Professional' ? 7.5 : null),
                            ],
                          ])
                    : t(cell(k, n, i),
                        bold: valueBold && k != '#', a: align(k)),
              ),
          ]),
        if (hasFoot)
          pw.TableRow(children: [
            for (final k in keys)
              pw.Padding(
                padding: cellPad(k),
                child: t(foot(k), bold: grid, a: align(k)),
              ),
          ]),
      ],
    );
    final items = soft
        ? pw.Container(
            decoration: pw.BoxDecoration(
                border: pw.Border.all(
                    color: style == 'Print Friendly' ? accent : hair,
                    width: 0.6),
                borderRadius: rounded ? pw.BorderRadius.circular(4) : null),
            child: table)
        : table;

    // The block under the items: a left column beside the totals. Terms
    // and notes sit in that column while the block fits one page; when it
    // would not (very long terms), they run on below it instead, free to
    // break across pages.
    List<pw.Widget> under(
      pw.Context ctx,
      List<pw.Widget> Function(bool withNotes) left,
      pw.Widget Function() right,
      double rw, {
      double between = 22,
      List<(String, String)>? texts,
    }) {
      pw.Widget row(bool withNotes) => pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                    child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: left(withNotes))),
                pw.SizedBox(width: between),
                pw.SizedBox(width: rw, child: right()),
              ]);
      final whole = row(true);
      whole.layout(ctx, pw.BoxConstraints(maxWidth: cw));
      if (whole.box!.height <= pageH) return [inset(whole)];
      return [
        inset(row(false)),
        for (final n in texts ?? notes) ...[
          gap(10),
          inset(note(n, loose: true)),
        ],
      ];
    }

    // Rows that sit apart from one another in a left column.
    List<pw.Widget> spaced(List<pw.Widget> blocks, [double by = 12]) => [
          for (final (n, w) in blocks.indexed) ...[if (n > 0) gap(by), w],
        ];

    // Tax by rate, as a GST invoice sets it out (Classic, Business).
    List<pw.Widget> taxTable() {
      if (!(gst && showTax)) return const [];
      final byRate = <double, double>{};
      for (final i in tx.items) {
        final rt = rateOf(i);
        if (rt <= 0) continue;
        byRate[rt] = (byRate[rt] ?? 0) + taxOf(i);
      }
      if (byRate.isEmpty) return const [];
      final rates = byRate.keys.toList()..sort();
      pw.Widget c(String v, {bool bold = false, bool left = false}) =>
          pw.Padding(
              padding:
                  const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: t(v,
                  bold: bold,
                  s: 7.5,
                  a: left ? pw.TextAlign.left : pw.TextAlign.center));
      final border = pw.TableBorder.all(color: line, width: lineW);
      return [
        pw.Table(
          border: border,
          columnWidths: const {
            0: pw.FlexColumnWidth(12),
            1: pw.FlexColumnWidth(28),
            2: pw.FlexColumnWidth(28),
            3: pw.FlexColumnWidth(32),
          },
          children: [
            pw.TableRow(children: [
              c('Tax Rate', bold: true, left: true),
              c('CGST', bold: true),
              c('SGST', bold: true),
              c('Total', bold: true),
            ]),
          ],
        ),
        pw.Table(
          border: border,
          columnWidths: const {
            0: pw.FlexColumnWidth(12),
            1: pw.FlexColumnWidth(14),
            2: pw.FlexColumnWidth(14),
            3: pw.FlexColumnWidth(14),
            4: pw.FlexColumnWidth(14),
            5: pw.FlexColumnWidth(32),
          },
          children: [
            pw.TableRow(children: [
              c(''),
              c('Rate', bold: true),
              c('Amount', bold: true),
              c('Rate', bold: true),
              c('Amount', bold: true),
              c(''),
            ]),
            for (final rt in rates)
              pw.TableRow(children: [
                c('${_fmtRate(rt)}%', left: true),
                c('${_fmtRate(rt / 2)}%'),
                c(money(byRate[rt]! / 2)),
                c('${_fmtRate(rt / 2)}%'),
                c(money(byRate[rt]! / 2)),
                c(money(byRate[rt]!)),
              ]),
            pw.TableRow(children: [
              c('Total', bold: true, left: true),
              c(''),
              c(money(lineTax / 2)),
              c(''),
              c(money(lineTax / 2)),
              c(money(lineTax)),
            ]),
          ],
        ),
      ];
    }

    // Minimal: whether its band of terms and UPI closes the last page, and
    // the band's colour, which then runs on down to the paper's edge.
    var bandAtFoot = false;
    final footTint = PdfColor.fromHex('#EDF9F0');

    // ── The page, one per template ──
    List<pw.Widget> body(pw.Context ctx) {
      switch (style) {
        case 'Professional':
          return [
            pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                children: [
                  brand(h: 40, w: 200),
                  pw.Spacer(),
                  titleRow(s: 21, bold: false, pill: true),
                ]),
            gap(26),
            pw.Table(
              border: pw.TableBorder.all(color: line, width: lineW),
              columnWidths: const {
                0: pw.FlexColumnWidth(34),
                1: pw.FlexColumnWidth(34),
                2: pw.FlexColumnWidth(32),
              },
              children: [
                pw.TableRow(children: [
                  pad(
                      12,
                      pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            t('$docWord Details', bold: true),
                            gap(6),
                            for (final (k, v) in details)
                              kv(k, v, kw: 68, kb: true),
                            if (tx.isCredit)
                              kv('Due Amount', money(tx.balanceDue),
                                  kw: 68, kb: true, vb: true, vs: 10),
                          ])),
                  pad(
                      12,
                      party('Billed by', storeName, storeAddress, storeRows,
                          ns: 10, kb: true, colon: true, kw: 40)),
                  pad(
                      12,
                      party('Billed to', customer, '', custRows,
                          ns: 10, kb: true, colon: true, kw: 40)),
                ]),
              ],
            ),
            items,
            pw.Table(
              border: pw.TableBorder.all(color: line, width: lineW),
              columnWidths: const {
                0: pw.FlexColumnWidth(),
                1: pw.FixedColumnWidth(114),
                2: pw.FixedColumnWidth(74),
              },
              children: [
                for (final (k, v) in [
                  ...sums,
                  (totalLabel, money(tx.total)),
                  ...after,
                ])
                  pw.TableRow(children: [
                    pw.SizedBox(),
                    pad(6, t(k, bold: true, a: pw.TextAlign.center)),
                    pad(
                        6,
                        t(v,
                            bold: k == totalLabel,
                            a: pw.TextAlign.center)),
                  ]),
              ],
            ),
            pw.Container(
              width: double.infinity,
              padding:
                  const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: line, width: lineW)),
              child: pw.RichText(
                  text: pw.TextSpan(children: [
                pw.TextSpan(
                    text: '$docWord total in words   ',
                    style: ts(bold: true)),
                pw.TextSpan(text: words, style: ts()),
              ])),
            ),
            gap(16),
            ...under(
              ctx,
              (withNotes) => spaced([
                if (withNotes)
                  for (final n in notes) note(n),
              ]),
              () => pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    if (showUpi) upiBlock(),
                    pw.Spacer(),
                    pw.SizedBox(width: 170, child: signature()),
                  ]),
              showUpi ? 300 : 170,
            ),
          ];

        case 'Modern':
        case 'Simple':
        case 'Crisp':
          final cards = style != 'Modern';
          pw.Widget card(pw.Widget child) => pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.all(12),
                decoration: pw.BoxDecoration(
                    color: PdfColor.fromHex(
                        style == 'Simple' ? '#F4F9F5' : '#FAFCFE'),
                    border: style == 'Crisp'
                        ? pw.Border.all(color: hair, width: 0.7)
                        : null,
                    borderRadius: pw.BorderRadius.circular(3)),
                child: child,
              );
          final by = party('Billed by', storeName, storeAddress, storeRows,
              ns: cards ? 12.5 : 9.5,
              kc: grey,
              hs: style == 'Modern' ? 11.5 : null);
          final to = party('Billed to', customer, '', custRows,
              ns: cards ? 12.5 : 9.5,
              kc: grey,
              hs: style == 'Modern' ? 11.5 : null);
          final detailRows = pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                for (final (k, v) in details) kv(k, v, kw: 78, kc: grey),
              ]);
          return [
            if (style == 'Simple') ...[
              pw.SizedBox(
                  width: double.infinity,
                  child: t(title, bold: true, s: 15, a: pw.TextAlign.center)),
              if (contact.isNotEmpty) ...[
                gap(4),
                pw.SizedBox(
                    width: double.infinity,
                    child: t(contact.join('   |   '),
                        c: grey, s: 9.5, a: pw.TextAlign.center)),
              ],
              gap(14),
              pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    brand(h: 38),
                    pw.Spacer(),
                    pw.SizedBox(width: 178, child: detailRows),
                  ]),
            ] else
              pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Expanded(
                        child: pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                          titleRow(
                              badgeColor: style == 'Modern'
                                  ? PdfColor.fromHex('#9AA2AB')
                                  : null),
                          if (style == 'Crisp' && contact.isNotEmpty) ...[
                            gap(5),
                            t(contact.join('   |   '), s: 9),
                          ],
                          gap(9),
                          detailRows,
                        ])),
                    brand(h: style == 'Modern' ? 44 : 30),
                  ]),
            gap(14),
            if (cards)
              // A table, so the two cards come out the same height.
              pw.Table(
                columnWidths: const {
                  0: pw.FlexColumnWidth(),
                  1: pw.FixedColumnWidth(12),
                  2: pw.FlexColumnWidth(),
                },
                defaultVerticalAlignment: pw.TableCellVerticalAlignment.full,
                children: [
                  pw.TableRow(children: [card(by), pw.SizedBox(), card(to)]),
                ],
              )
            else
              pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Expanded(child: by),
                    pw.SizedBox(width: 16),
                    pw.Expanded(child: to),
                  ]),
            gap(18),
            items,
            gap(20),
            ...under(
              ctx,
              (withNotes) => spaced([
                if (style != 'Crisp')
                  wordsBlock(
                      hc: headInkColor, caps: style == 'Simple'),
                if (showUpi) style == 'Crisp' ? card(upiRow()) : upiRow(),
                if (withNotes)
                  for (final n in notes)
                    style == 'Crisp' ? card(note(n)) : note(n),
              ], style == 'Crisp' ? 10 : 14),
              () => pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                  children: [
                    for (final (k, v) in sums) sumRow(k, v, kc: grey),
                    ruledTotal(),
                    for (final (k, v) in after) sumRow(k, v, kc: grey),
                    if (style == 'Crisp') ...[
                      gap(10),
                      wordsBlock(hc: grey),
                    ],
                    gap(18),
                    signature(),
                  ]),
              195,
            ),
          ];

        case 'Enterprise':
          return [
            pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  brand(h: 46),
                  pw.Spacer(),
                  titleRow(s: 13),
                ]),
            gap(14),
            pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                      child: party(
                          'Billed by', storeName, storeAddress, storeRows,
                          hb: false, ns: 8.5)),
                  pw.SizedBox(width: 12),
                  pw.Expanded(
                      child: party('Billed to', customer, '', custRows,
                          hb: false, ns: 8.5)),
                  pw.SizedBox(width: 12),
                  pw.Expanded(
                      child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                        for (final (k, v) in [
                          ...details,
                          if (storeState.isNotEmpty)
                            ('Place of Supply', storeState),
                        ])
                          kv(k, v, kw: 72, spread: true),
                      ])),
                ]),
            gap(14),
            items,
            gap(12),
            ...under(
              ctx,
              (withNotes) => spaced([
                if (showUpi)
                  pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        heading('UPI ID'),
                        gap(4),
                        t(storeUpiId),
                      ]),
                if (withNotes)
                  for (final n in notes) note(n),
              ]),
              () => pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    if (showUpi) ...[
                      pw.Expanded(
                          child: upiBlock(
                              head: 'UPI - Scan to pay', styled: true)),
                      pw.SizedBox(width: 10),
                    ],
                    pw.SizedBox(
                        width: 160,
                        child: pw.Column(
                            crossAxisAlignment:
                                pw.CrossAxisAlignment.stretch,
                            children: [
                              pw.Table(
                                border: pw.TableBorder.all(
                                    color: line, width: lineW),
                                columnWidths: const {
                                  0: pw.FlexColumnWidth(),
                                  1: pw.FlexColumnWidth(),
                                },
                                children: [
                                  for (final (k, v) in sums)
                                    pw.TableRow(children: [
                                      pad(5, t(k)),
                                      pad(5, t(v, a: pw.TextAlign.right)),
                                    ]),
                                  pw.TableRow(
                                      decoration:
                                          pw.BoxDecoration(color: accent),
                                      children: [
                                        pad(
                                            5,
                                            t(totalLabel,
                                                bold: true,
                                                c: white,
                                                s: 9)),
                                        pad(
                                            5,
                                            t(money(tx.total),
                                                bold: true,
                                                c: white,
                                                s: 9,
                                                a: pw.TextAlign.right)),
                                      ]),
                                  for (final (k, v) in after)
                                    pw.TableRow(children: [
                                      pad(5, t(k)),
                                      pad(5, t(v, a: pw.TextAlign.right)),
                                    ]),
                                ],
                              ),
                              box(wordsBlock(hb: true), p: 5),
                              gap(12),
                              signature(forBold: true),
                            ])),
                  ]),
              showUpi ? 290 : 160,
              between: 12,
            ),
          ];

        case 'Minimal':
          final band = footTint;
          pw.Widget tab(String v, List<pw.Widget> rows) => pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                          horizontal: 9, vertical: 5),
                      decoration: pw.BoxDecoration(
                          color: PdfColor.fromHex('#E6F6EB'),
                          border: pw.Border(
                              left: pw.BorderSide(
                                  color: PdfColor.fromHex('#17824A'),
                                  width: 1.6))),
                      child: t(v, c: headInkColor, s: 9.5),
                    ),
                    gap(7),
                    ...rows,
                  ]);
          pw.Widget footBand(bool loose) => pw.Container(
                width: double.infinity,
                color: band,
                padding: const pw.EdgeInsets.fromLTRB(m, 14, m, 14),
                child: pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Expanded(
                          child: storeTerms.trim().isEmpty || loose
                              ? pw.SizedBox()
                              : note(notes.first)),
                      if (showUpi) ...[
                        pw.SizedBox(width: 16),
                        upiBlock(head: 'UPI - Scan to pay', styled: true),
                      ],
                    ]),
              );
          final hasTerms = storeTerms.trim().isNotEmpty;
          final extra = [
            for (final n in notes)
              if (n.$1 != 'Terms and Conditions') n,
          ];
          // Terms go in the band at the foot unless they are too long for
          // it to stay on one page.
          var looseTerms = false;
          if (hasTerms) {
            final probe = footBand(false);
            probe.layout(
                ctx, pw.BoxConstraints(maxWidth: PdfPageFormat.a4.width));
            looseTerms = probe.box!.height > pageH;
          }
          bandAtFoot = (hasTerms && !looseTerms) || showUpi;
          return [
            pw.Container(
              width: double.infinity,
              color: band,
              padding: const pw.EdgeInsets.fromLTRB(m, 16, m, 16),
              child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    pw.Expanded(
                        flex: 42,
                        child: pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              titleRow(),
                              if (contact.isNotEmpty) ...[
                                gap(4),
                                t(contact.join('   |   '), c: grey, s: 8),
                              ],
                            ])),
                    pw.Expanded(
                        flex: 36,
                        child: pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              t(storeName, bold: true, s: 9.5),
                              if (storeAddress.isNotEmpty) ...[
                                gap(3),
                                t(storeAddress),
                              ],
                              if (storeGstin.isNotEmpty) ...[
                                gap(2),
                                t('GSTIN: $storeGstin'),
                              ],
                              if (storeState.isNotEmpty) ...[
                                gap(2),
                                t('State: $storeState'),
                              ],
                            ])),
                    if (logo != null) ...[
                      pw.SizedBox(width: 10),
                      pw.Container(
                        padding: const pw.EdgeInsets.all(7),
                        decoration: pw.BoxDecoration(
                            color: white,
                            borderRadius: pw.BorderRadius.circular(4)),
                        child: brand(h: 28, w: 96),
                      ),
                    ],
                  ]),
            ),
            gap(12),
            inset(pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                      child: tab('$docWord Details', [
                    for (final (k, v) in details) kv(k, v, kw: 74, kc: grey),
                  ])),
                  pw.SizedBox(width: 12),
                  pw.Expanded(
                      child: tab('Billed To', [
                    t(customer, bold: true, s: 9.5),
                    gap(4),
                    for (final (k, v) in custRows) kv(k, v, kw: 74, kc: grey),
                  ])),
                  pw.SizedBox(width: 12),
                  pw.Expanded(
                      child: tab(isQuote ? 'Amount' : 'Payment Record', [
                    kv(isQuote ? 'Quoted Amount' : 'Invoiced Amount',
                        money(tx.total),
                        kw: 78, kc: grey),
                    if (!isQuote) ...[
                      kv('Due Amount', money(tx.balanceDue),
                          kw: 78, kc: grey),
                      kv('Payment', payLabel, kw: 78, kc: grey),
                    ],
                  ])),
                ])),
            gap(12),
            inset(items),
            gap(16),
            ...under(
              ctx,
              (withNotes) => spaced([
                wordsBlock(hc: headInkColor),
                if (withNotes)
                  for (final n in extra) note(n),
              ], 14),
              () => pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                  children: [
                    for (final (k, v) in sums) sumRow(k, v, kc: grey, v2: 3),
                    ruledTotal(),
                    for (final (k, v) in after) sumRow(k, v, kc: grey, v2: 3),
                    gap(16),
                    signature(),
                  ]),
              200,
              texts: extra,
            ),
            if (looseTerms) ...[
              gap(12),
              inset(note(notes.first, loose: true)),
            ],
            if (bandAtFoot) ...[
              gap(16),
              // Takes what is left of its page and sits at the foot of it.
              pw.Expanded(
                  child: pw.Align(
                      alignment: pw.Alignment.bottomCenter,
                      child: footBand(looseTerms))),
            ],
          ];

        case 'Letter head':
          return [
            pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  brand(h: 46),
                  pw.Spacer(),
                  pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        titleRow(s: 17, bold: false),
                        for (final c in contact) ...[gap(3), t(c)],
                      ]),
                ]),
            gap(16),
            pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                      child: party(
                          'Billed by', storeName, storeAddress, storeRows,
                          kc: grey, hb: false)),
                  pw.SizedBox(width: 14),
                  pw.Expanded(
                      child: party('Billed to', customer, '', custRows,
                          kc: grey, hb: false)),
                  pw.SizedBox(width: 14),
                  pw.Expanded(
                      child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                        t('$docWord Details'),
                        gap(5),
                        for (final (k, v) in details)
                          kv(k, v, kw: 72, kc: grey),
                        if (tx.isCredit)
                          kv('Due Amount', money(tx.balanceDue),
                              kw: 72, kc: grey, vb: true),
                      ])),
                ]),
            gap(16),
            items,
            gap(16),
            ...under(
              ctx,
              (withNotes) => spaced([
                if (withNotes)
                  for (final n in notes) note(n),
                if (showUpi)
                  pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        heading('UPI details'),
                        gap(5),
                        pw.Row(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              pw.Expanded(
                                  child: kv('UPI', storeUpiId,
                                      kw: 30, kc: grey)),
                              pw.SizedBox(width: 10),
                              upiBlock(),
                            ]),
                      ]),
              ], 14),
              () => pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                  children: [
                    for (final (k, v) in sums) sumRow(k, v, kc: grey, v2: 3),
                    bandTotal('Total Amount'),
                    for (final (k, v) in after) sumRow(k, v, kc: grey, v2: 3),
                    gap(8),
                    wordsBlock(hb: true),
                    gap(14),
                    signature(h: 54),
                  ]),
              180,
            ),
          ];

        case 'Print Friendly':
          final fields = <(String, String)>[
            ...details,
            if (tx.isCredit) ('Due Amount', money(tx.balanceDue)),
          ];
          return [
            pw.Container(
              width: double.infinity,
              color: accent,
              padding: const pw.EdgeInsets.fromLTRB(m, 20, m, 18),
              child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                  children: [
                    t(title, c: white, s: 17),
                    gap(14),
                    pw.Row(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          if (logo != null) ...[
                            pw.Container(
                              padding: const pw.EdgeInsets.all(8),
                              decoration: pw.BoxDecoration(
                                  color: white,
                                  borderRadius: pw.BorderRadius.circular(4)),
                              child: brand(h: 30, w: 100),
                            ),
                            pw.SizedBox(width: 30),
                          ],
                          pw.Expanded(
                              child: pw.Column(
                                  crossAxisAlignment:
                                      pw.CrossAxisAlignment.start,
                                  children: [
                                t(storeName, bold: true, c: white, s: 12),
                                if (storeAddress.isNotEmpty) ...[
                                  gap(3),
                                  t(storeAddress, c: white),
                                ],
                                if (storeRows.isNotEmpty) gap(4),
                                for (final (k, v) in storeRows)
                                  kv(k, v,
                                      kw: 40, kc: white, vc: white, vb: true),
                              ])),
                          pw.SizedBox(width: 16),
                          pw.Expanded(
                              child: pw.Column(
                                  crossAxisAlignment:
                                      pw.CrossAxisAlignment.start,
                                  children: [
                                t('Billed to', c: white, s: 7.5),
                                gap(4),
                                t(customer, bold: true, c: white, s: 10),
                                if (custRows.isNotEmpty) gap(4),
                                for (final (k, v) in custRows)
                                  kv(k, v,
                                      kw: 40, kc: white, vc: white, vb: true),
                              ])),
                        ]),
                    gap(12),
                    pw.Divider(color: white, thickness: 0.7, height: 1),
                    gap(8),
                    pw.Row(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          for (final (k, v) in fields)
                            pw.Expanded(
                                child: pw.Padding(
                              padding: const pw.EdgeInsets.only(right: 6),
                              child: pw.Column(
                                  crossAxisAlignment:
                                      pw.CrossAxisAlignment.start,
                                  children: [
                                    t(k, c: white, s: 7.5),
                                    gap(3),
                                    t(v, bold: true, c: white, s: 8),
                                  ]),
                            )),
                        ]),
                    gap(8),
                    pw.Divider(color: white, thickness: 0.7, height: 1),
                  ]),
            ),
            gap(14),
            inset(items),
            gap(18),
            ...under(
              ctx,
              (withNotes) => spaced([
                if (showUpi) upiRow(),
                if (withNotes)
                  for (final n in notes) note(n),
              ], 14),
              () => pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                  children: [
                    for (final (k, v) in sums) sumRow(k, v, v2: 3),
                    bandTotal('Total Amount'),
                    for (final (k, v) in after) sumRow(k, v, v2: 3),
                    gap(10),
                    wordsBlock(hb: true),
                    gap(12),
                    pw.Container(height: 36, color: signFill),
                    gap(4),
                    t('Authorised Signatory', a: pw.TextAlign.center),
                  ]),
              190,
            ),
            if (contact.isNotEmpty) ...[
              gap(14),
              inset(pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.all(8),
                decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: hair, width: 0.7)),
                child: pw.RichText(
                    textAlign: pw.TextAlign.center,
                    text: pw.TextSpan(children: [
                      pw.TextSpan(
                          text: 'For any enquiry, reach out ',
                          style: ts()),
                      if (storeEmail.isNotEmpty) ...[
                        pw.TextSpan(text: 'via email at ', style: ts()),
                        pw.TextSpan(text: storeEmail, style: ts(bold: true)),
                      ],
                      if (storeEmail.isNotEmpty && storePhone.isNotEmpty)
                        pw.TextSpan(text: ', ', style: ts()),
                      if (storePhone.isNotEmpty) ...[
                        pw.TextSpan(text: 'call on ', style: ts()),
                        pw.TextSpan(text: storePhone, style: ts(bold: true)),
                      ],
                    ])),
              )),
            ],
          ];

        default: // Classic, Business
          final business = style == 'Business';
          final tableBorder = pw.TableBorder.all(color: line, width: lineW);
          final detailRows = pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                for (final (k, v) in details) kv(k, v, kw: 66, vb: true),
                if (tx.isCredit)
                  kv('Due Amount', money(tx.balanceDue), kw: 66, vb: true),
              ]);
          final to = party(business ? 'Buyer' : 'Billed To', customer, '',
              custRows,
              ns: 9, colon: true, vb: true, hb: false, kw: 40);
          // Terms beside the UPI code when both fit a page side by side.
          pw.Widget? pair;
          final terms = storeTerms.trim().isEmpty ? null : notes.first;
          if (terms != null && showUpi) {
            final probe = pw.Table(
              border: tableBorder,
              columnWidths: const {
                0: pw.FlexColumnWidth(50),
                1: pw.FlexColumnWidth(50),
              },
              children: [
                pw.TableRow(children: [
                  pad(6, note(terms)),
                  pad(
                      6,
                      pw.Row(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Expanded(
                                child: pw.Column(
                                    crossAxisAlignment:
                                        pw.CrossAxisAlignment.start,
                                    children: [
                                  heading('UPI ID'),
                                  gap(4),
                                  t(storeUpiId),
                                ])),
                            upiBlock(head: 'Scan To Pay'),
                          ])),
                ]),
              ],
            );
            probe.layout(ctx, pw.BoxConstraints(maxWidth: cw));
            if (probe.box!.height <= pageH) pair = probe;
          }
          return [
            if (business) ...[
              box(
                  pw.Row(
                      crossAxisAlignment: pw.CrossAxisAlignment.center,
                      children: [
                        brand(h: 44),
                        pw.Spacer(),
                        t(title, bold: true, s: 12.5),
                      ]),
                  p: 9),
              pw.Table(
                border: tableBorder,
                columnWidths: const {
                  0: pw.FlexColumnWidth(),
                  1: pw.FlexColumnWidth(),
                  2: pw.FlexColumnWidth(),
                },
                children: [
                  pw.TableRow(children: [
                    pad(6, detailRows),
                    pad(
                        6,
                        party('Billed by', storeName, storeAddress,
                            storeRows,
                            ns: 9, colon: true, vb: true, hb: false, kw: 40)),
                    pad(6, to),
                  ]),
                ],
              ),
            ] else ...[
              box(
                  pw.Row(
                      crossAxisAlignment: pw.CrossAxisAlignment.center,
                      children: [
                        if (logo != null) brand(h: 46, w: 90),
                        pw.SizedBox(width: 10),
                        pw.Expanded(
                            child: pw.Column(
                                crossAxisAlignment:
                                    pw.CrossAxisAlignment.center,
                                children: [
                              t(storeName,
                                  bold: true,
                                  s: 11,
                                  a: pw.TextAlign.center),
                              if (storeAddress.isNotEmpty) ...[
                                gap(3),
                                t(storeAddress, a: pw.TextAlign.center),
                              ],
                              gap(5),
                              pw.Wrap(
                                  alignment: pw.WrapAlignment.center,
                                  spacing: 18,
                                  runSpacing: 3,
                                  children: [
                                    for (final (k, v) in storeRows)
                                      pw.RichText(
                                          text: pw.TextSpan(children: [
                                        pw.TextSpan(
                                            text: '$k:  ',
                                            style: ts(bold: true)),
                                        pw.TextSpan(
                                            text: v, style: ts(bold: true)),
                                      ])),
                                  ]),
                            ])),
                        // Keeps the name centred when a logo sits on the
                        // left.
                        pw.SizedBox(width: logo != null ? 100 : 10),
                      ]),
                  p: 9),
              box(t(title, bold: true, s: 12)),
              pw.Table(
                border: tableBorder,
                columnWidths: const {
                  0: pw.FlexColumnWidth(56),
                  1: pw.FlexColumnWidth(44),
                },
                children: [
                  pw.TableRow(children: [pad(6, to), pad(6, detailRows)]),
                ],
              ),
            ],
            items,
            pw.Table(
              border: tableBorder,
              columnWidths: const {
                0: pw.FlexColumnWidth(),
                1: pw.FixedColumnWidth(86),
              },
              children: [
                for (final (k, v) in [
                  if (showTax) ('Taxable Amount', money(taxable)),
                  if (showTax && gst) ...[
                    ('CGST', money(tax / 2)),
                    ('SGST', money(tax / 2)),
                  ],
                  if (showTax && !gst) (taxLabel, money(tax)),
                  if (roundOff > 0) ('Round Off', money(-roundOff)),
                  (totalLabel, money(tx.total)),
                  ...after,
                ])
                  pw.TableRow(children: [
                    pw.Padding(
                        padding: const pw.EdgeInsets.symmetric(
                            horizontal: 5, vertical: 2.5),
                        child: t(k,
                            bold: business || k == totalLabel,
                            s: k == totalLabel ? 10 : null,
                            a: pw.TextAlign.right)),
                    pw.Padding(
                        padding: const pw.EdgeInsets.symmetric(
                            horizontal: 5, vertical: 2.5),
                        child: t(v,
                            bold: business || k == totalLabel,
                            s: k == totalLabel ? 10 : null,
                            a: pw.TextAlign.right)),
                  ]),
              ],
            ),
            box(
                pw.RichText(
                    text: pw.TextSpan(children: [
                  pw.TextSpan(
                      text: '$docWord Total (in words):  ', style: ts()),
                  pw.TextSpan(text: words, style: ts(bold: true)),
                ])),
                p: 5),
            if (pair != null)
              pair
            else ...[
              if (terms != null) box(note(terms, loose: true)),
              if (showUpi)
                box(pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Expanded(
                          child: pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                            heading('UPI ID'),
                            gap(4),
                            t(storeUpiId),
                          ])),
                      upiBlock(head: 'Scan To Pay'),
                    ])),
            ],
            for (final n in notes)
              if (n.$1 != 'Terms and Conditions') box(note(n, loose: true)),
            ...taxTable(),
            box(pw.Row(children: [
              pw.Spacer(),
              pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    t('For $storeName', s: 7.5),
                    gap(30),
                    t('Authorised Signatory', bold: true, s: 7.5),
                  ]),
            ])),
            if (business) ...[
              gap(10),
              pw.SizedBox(
                  width: double.infinity,
                  child: t(
                      'This is an electronically generated document, no '
                      'signature is required.',
                      s: 7,
                      a: pw.TextAlign.center)),
            ],
          ];
      }
    }

    final doc = pw.Document();
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      // Templates with bands to the paper's edge take no page margin; their
      // content is inset instead, and the header and footer below stand in
      // for the top and bottom margin.
      margin: bleed ? pw.EdgeInsets.zero : const pw.EdgeInsets.all(m),
      header: bleed
          ? (ctx) => pw.SizedBox(height: ctx.pageNumber == 1 ? 0 : m)
          : null,
      footer: style == 'Professional'
          ? (ctx) => pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                  children: [
                    gap(10),
                    pw.Container(
                        height: 1,
                        decoration: pw.BoxDecoration(
                            border: pw.Border(
                                top: pw.BorderSide(
                                    color: PdfColor.fromHex('#C9CDD3'),
                                    width: 0.8,
                                    style: pw.BorderStyle.dashed)))),
                    gap(7),
                    pw.Row(
                        crossAxisAlignment: pw.CrossAxisAlignment.end,
                        children: [
                          pw.Column(
                              crossAxisAlignment:
                                  pw.CrossAxisAlignment.start,
                              children: [
                                t('$docWord #'),
                                gap(3),
                                t(tx.displayInvoice, bold: true),
                              ]),
                          pw.SizedBox(width: 40),
                          pw.Column(
                              crossAxisAlignment:
                                  pw.CrossAxisAlignment.start,
                              children: [
                                t('$docWord Date'),
                                gap(3),
                                t(date, bold: true),
                              ]),
                          pw.Spacer(),
                          t('Page ${ctx.pageNumber} of ${ctx.pagesCount}'),
                        ]),
                  ])
          : bleed
              ? (ctx) => pw.Container(
                  height: m,
                  color: bandAtFoot && ctx.pageNumber == ctx.pagesCount
                      ? footTint
                      : null)
              : null,
      build: body,
    ));
    return doc.save();
  }

  // ── Thermal templates with a print style of their own ────────────────────
  // (ThermalPrinter.styledLayouts.) The page is drawn from the very bytes the
  // thermal printer is sent, in a fixed-pitch font, so the preview and a
  // WhatsApp bill carry the same lines and figures as the paper, and no
  // figure is worked out a second time here.
  static Future<Uint8List> _buildThermalStyledPdf(
    TransactionRecord tx, {
    required String layout,
    required String storeName,
    required String storeAddress,
    required String storePhone,
    required String storeGstin,
    required String receiptFooter,
    required String taxLabel,
    required String taxRate,
    required String currencySymbol,
    required String paperSize,
    required String storeUpiId,
    required String logoPath,
  }) async {
    final bytes = ThermalPrinter.buildReceipt(
      tx,
      storeName: storeName,
      storeAddress: storeAddress,
      storePhone: storePhone,
      storeGstin: storeGstin,
      receiptFooter: receiptFooter,
      taxLabel: taxLabel,
      taxRate: taxRate,
      currencySymbol: currencySymbol,
      storeUpiId: storeUpiId,
      logo: await decodeReceiptLogo(logoPath),
      layout: layout,
    );

    // On A4 or A5 the receipt is a 3 inch strip down the middle of the page.
    final sheet = paperSize == 'A4' || paperSize == 'A5';
    final stripW =
        sheet ? 79.5 * PdfPageFormat.mm : _pageFormat(paperSize, 0).width;
    final contentW = stripW - 20;
    // The printer's own measures: 12 dots to a character, 30 to a line.
    final dot = contentW / (ThermalPrinter.width * 12);
    final cellW = 12 * dot;
    final lineH = 30 * dot;
    // Courier: every character is 0.6 of the font size wide, and stands
    // 0.91 of it above the baseline and 0.22 below.
    final fz = cellW / 0.6;
    const descent = 0.22;
    final textH = (0.91 + descent) * fz;
    final regular = pw.Font.courier();
    final bold = pw.Font.courierBold();

    final rows = <pw.Widget>[];
    var height = 0.0;
    // The printer's state, as the commands leave it.
    var isBold = false, wMul = 1, hMul = 1, justify = 0;
    var qrModule = 6;
    var qrData = '';
    // The line being built: runs of characters sharing a size and weight.
    final segs = <({String text, bool bold, int w, int h})>[];
    final run = StringBuffer();

    void endRun() {
      if (run.isEmpty) return;
      segs.add((text: run.toString(), bold: isBold, w: wMul, h: hMul));
      run.clear();
    }

    pw.MainAxisAlignment across() => justify == 1
        ? pw.MainAxisAlignment.center
        : (justify == 2
            ? pw.MainAxisAlignment.end
            : pw.MainAxisAlignment.start);

    pw.Widget glyphs(String text, bool heavy, double size) => pw.Text(text,
        softWrap: false,
        style: pw.TextStyle(font: heavy ? bold : regular, fontSize: size));

    void endLine() {
      endRun();
      if (segs.isEmpty) {
        rows.add(pw.SizedBox(height: lineH));
        height += lineH;
        return;
      }
      final hMax = segs.fold<int>(1, (m, s) => s.h > m ? s.h : m);
      rows.add(pw.SizedBox(
        height: lineH * hMax,
        child: pw.Row(
          mainAxisAlignment: across(),
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            for (final s in segs)
              pw.Padding(
                // Smaller characters sit on the tallest one's baseline.
                padding: pw.EdgeInsets.only(
                    bottom: descent * fz * (hMax - s.h)),
                child: pw.SizedBox(
                  width: s.text.length * cellW * s.w,
                  height: textH * s.h,
                  child: s.w == s.h
                      ? glyphs(s.text, s.bold, fz * s.h)
                      // Wider than tall, or taller than wide: stretched.
                      : pw.FittedBox(
                          fit: pw.BoxFit.fill,
                          child: pw.SizedBox(
                            width: s.text.length * cellW,
                            height: textH,
                            child: glyphs(s.text, s.bold, fz),
                          ),
                        ),
                ),
              ),
          ],
        ),
      ));
      height += lineH * hMax;
      segs.clear();
    }

    // A picture (the logo, the UPI code), placed as a line would be.
    void picture(pw.Widget child, double h) {
      rows.add(pw.SizedBox(
        height: h,
        child: pw.Row(mainAxisAlignment: across(), children: [child]),
      ));
      height += h;
    }

    int at(int k) => k < bytes.length ? bytes[k] : 0;
    var i = 0;
    while (i < bytes.length) {
      final c = bytes[i];
      if (c == 0x0A) {
        endLine();
        i++;
      } else if (c == 0x1B) {
        final op = at(i + 1);
        if (op == 0x40) {
          // ESC @: everything back to plain.
          endRun();
          isBold = false;
          wMul = 1;
          hMul = 1;
          justify = 0;
          i += 2;
        } else if (op == 0x21) {
          // ESC !: bold, double height, double width.
          endRun();
          final m = at(i + 2);
          isBold = m & 0x08 != 0;
          hMul = m & 0x10 != 0 ? 2 : 1;
          wMul = m & 0x20 != 0 ? 2 : 1;
          i += 3;
        } else if (op == 0x61) {
          // ESC a: left, centre, right.
          justify = at(i + 2);
          i += 3;
        } else {
          // ESC d, the feed past the tear bar: no paper to clear here.
          i += 3;
        }
      } else if (c == 0x1D) {
        final op = at(i + 1);
        if (op == 0x21) {
          // GS !: characters so many times as wide and as tall.
          endRun();
          final m = at(i + 2);
          wMul = (m >> 4) + 1;
          hMul = (m & 0x0F) + 1;
          i += 3;
        } else if (op == 0x76) {
          // GS v 0: the logo, one bit to a dot.
          final wb = at(i + 4) | (at(i + 5) << 8);
          final h = at(i + 6) | (at(i + 7) << 8);
          final w = wb * 8;
          final px = Uint8List(w * h * 4);
          for (var y = 0; y < h; y++) {
            for (var x = 0; x < w; x++) {
              final on =
                  at(i + 8 + y * wb + (x >> 3)) & (0x80 >> (x & 7)) != 0;
              final o = (y * w + x) * 4;
              px[o] = px[o + 1] = px[o + 2] = on ? 0 : 255;
              px[o + 3] = 255;
            }
          }
          if (w > 0 && h > 0) {
            picture(
              pw.Image(pw.RawImage(bytes: px, width: w, height: h),
                  width: w * dot, height: h * dot, fit: pw.BoxFit.fill),
              h * dot,
            );
          }
          i += 8 + wb * h;
        } else if (op == 0x28) {
          // GS ( k: the UPI code, in steps (dot size, the text, print).
          final len = at(i + 3) | (at(i + 4) << 8);
          final fn = at(i + 6);
          if (fn == 67) qrModule = at(i + 7);
          if (fn == 80) {
            qrData = String.fromCharCodes(bytes.sublist(i + 8, i + 5 + len));
          }
          if (fn == 81 && qrData.isNotEmpty) {
            // The printer picks the smallest code that holds the text: so
            // many characters at version 1, 2, 3 and up, 17 + 4 x version
            // dots to a side.
            const holds = [
              14, 26, 42, 62, 84, 106, 122, 152, 180, 213, //
              251, 287, 331, 362, 412, 450, 504, 560, 624, 666,
            ];
            var version = holds.indexWhere((n) => qrData.length <= n) + 1;
            if (version == 0) version = holds.length;
            final side = (17 + 4 * version) * qrModule * dot;
            picture(
              pw.BarcodeWidget(
                  barcode: pw.Barcode.qrCode(
                      errorCorrectLevel: pw.BarcodeQRCorrectionLevel.medium),
                  data: qrData,
                  width: side,
                  height: side,
                  drawText: false),
              side,
            );
          }
          i += 5 + len;
        } else {
          // GS V: the cut. The receipt ends here.
          break;
        }
      } else {
        run.writeCharCode(c);
        i++;
      }
    }
    endRun();
    if (segs.isNotEmpty) endLine();

    final doc = pw.Document();
    if (sheet) {
      doc.addPage(pw.MultiPage(
        pageFormat: paperSize == 'A5' ? PdfPageFormat.a5 : PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        build: (_) =>
            [for (final r in rows) pw.SizedBox(width: contentW, child: r)],
      ));
    } else {
      // A roll: one page, as long as the receipt.
      doc.addPage(pw.Page(
        pageFormat: PdfPageFormat(stripW, height + 24, marginAll: 0),
        margin: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        build: (_) => pw.Column(children: rows),
      ));
    }
    return doc.save();
  }
}
