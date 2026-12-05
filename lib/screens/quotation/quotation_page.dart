import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:math' show max;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';
import 'package:win32/win32.dart' as win32;

import '../../constants/app_colors.dart';
import '../../models/customer.dart';
import '../../models/product.dart';
import '../../models/product_variant.dart';
import '../../models/quotation.dart';
import '../../services/connectivity_service.dart';
import '../../services/local_db_service.dart';
import '../../services/quotation_pdf.dart';

// The page's own light palette, from the quotation design.
const _page = Color(0xFFF8FAFC);
const _muted = Color(0xFF64748B);
const _soft = Color(0xFF334155);
const _line = Color(0xFFCBD5E1);
const _strip = Color(0xFFEFF3FA);
const _chip = Color(0xFFE8EEFB);

/// GST rates offered for a typed item, as in Bulk Add.
const _rates = <double>[0, 5, 12, 18, 28, 40];

TextStyle _inter(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color color = AppColors.textDark,
}) => GoogleFonts.inter(fontSize: size, fontWeight: weight, color: color);

TextStyle _mono(
  double size, {
  FontWeight weight = FontWeight.w500,
  Color color = AppColors.textDark,
}) => GoogleFonts.jetBrainsMono(
  fontSize: size,
  fontWeight: weight,
  color: color,
).copyWith(fontFamilyFallback: const ['Consolas', 'Courier New']);

OutlineInputBorder _outline(Color color, [double width = 1]) =>
    OutlineInputBorder(
      borderRadius: BorderRadius.circular(9),
      borderSide: BorderSide(color: color, width: width),
    );

InputDecoration _boxDecoration({String hint = ''}) => InputDecoration(
  hintText: hint.isEmpty ? null : hint,
  hintStyle: _inter(13.5, color: const Color(0xFF94A3B8)),
  isDense: true,
  filled: true,
  fillColor: Colors.white,
  // White under the mouse too, as in the design (no grey hover tint).
  hoverColor: Colors.transparent,
  contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
  border: _outline(AppColors.border),
  enabledBorder: _outline(AppColors.border),
  focusedBorder: _outline(AppColors.primary, 1.4),
);

DateTime _today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

String _two(int n) => n.toString().padLeft(2, '0');
String _iso(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';
String _dmy(DateTime d) => '${_two(d.day)}/${_two(d.month)}/${d.year}';
String _qty(double q) =>
    q == q.roundToDouble() ? q.toInt().toString() : q.toStringAsFixed(2);
String _plain(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toString();

/// What the Quotation page needs from the shop's settings. The billing
/// screen builds it from its own fields each time the page is built.
class QuotationShop {
  const QuotationShop({
    required this.name,
    required this.phone,
    required this.gstin,
    required this.address,
    required this.email,
    required this.logoPath,
    required this.terms,
    required this.taxLabel,
    required this.taxRate,
    required this.currencyCode,
    required this.currencySymbol,
    required this.money,
    required this.state,
    required this.footer,
    required this.dialCode,
  });

  final String name;
  final String phone;
  final String gstin;
  final String address;
  final String email;
  final String logoPath;
  final String terms;

  /// The shop's state and receipt footer, which some bill layouts print.
  final String state;
  final String footer;

  /// The shop's country code ('+91'), for customers' WhatsApp numbers.
  final String dialCode;

  /// What the shop calls its tax ('GST').
  final String taxLabel;

  /// The shop's rate, for products without their own and for typed items.
  final double taxRate;
  final String currencyCode;
  final String currencySymbol;

  /// Money the way the rest of the app writes it, e.g. ₹18,450.00.
  final String Function(double) money;
}

/// The quotation on screen, kept by the billing screen so it survives a
/// switch to another tab and back. Nothing is saved until Draft or Print.
class QuotationEditor extends ChangeNotifier {
  QuotationEditor() {
    for (final c in _fields) {
      // Only a change of text counts: clicking into a box moves its
      // selection, which notifies too.
      var last = c.text;
      c.addListener(() {
        if (c.text == last) return;
        last = c.text;
        dirty = true;
      });
    }
  }

  /// Set at the first save; null for a quotation never saved.
  String? id;

  /// Shown in the chip. For an unsaved quotation it is the number the next
  /// one will take; the first save fixes it.
  String number = '';
  String status = Quotation.draft;
  DateTime? createdAt;
  DateTime validTill = _today().add(const Duration(days: 15));
  final fromName = TextEditingController();
  final fromPhone = TextEditingController();
  final fromGstin = TextEditingController();
  final fromAddress = TextEditingController();
  final toName = TextEditingController();
  final toPhone = TextEditingController();
  final toGstin = TextEditingController();
  final toAddress = TextEditingController();
  String listTitle = 'List';
  List<QuotationItem> items = [];
  bool gstOn = true;

  /// True once a quotation has been started or opened on the page.
  bool started = false;

  /// Changed since it was started, opened or last saved.
  bool dirty = false;

  /// A save, print or share is under way. Kept here rather than on the page
  /// so a page built again meanwhile (back from Settings, say) still keeps
  /// its buttons off until it ends.
  bool busy = false;

  /// The shop details of the page last built, for starting a new one from
  /// outside the page (the Drafted / History lists).
  QuotationShop? shop;

  List<TextEditingController> get _fields => [
    fromName,
    fromPhone,
    fromGstin,
    fromAddress,
    toName,
    toPhone,
    toGstin,
    toAddress,
  ];

  bool get isIssued => status == Quotation.issued;

  /// The lines worth keeping: a line left empty (no name, no rate), as Add
  /// item makes one, is not saved or printed.
  List<QuotationItem> get filledItems => [
    for (final i in items)
      if (!isEmptyLine(i)) i,
  ];

  static bool isEmptyLine(QuotationItem i) =>
      i.name.trim().isEmpty && i.rate == 0;

  /// Nothing worth keeping on screen: no lines and no customer.
  bool get isBlank =>
      filledItems.isEmpty &&
      toName.text.trim().isEmpty &&
      toPhone.text.trim().isEmpty;

  /// Applies [change] and redraws the page.
  void update(VoidCallback change) {
    change();
    dirty = true;
    notifyListeners();
  }

  void setBusy(bool value) {
    busy = value;
    notifyListeners();
  }

  /// A fresh quotation from the shop's details, showing the next number.
  Future<void> startNew(QuotationShop shop) async {
    this.shop = shop;
    started = true;
    id = null;
    status = Quotation.draft;
    createdAt = null;
    validTill = _today().add(const Duration(days: 15));
    fromName.text = shop.name;
    fromPhone.text = shop.phone;
    fromGstin.text = shop.gstin;
    fromAddress.text = shop.address;
    for (final c in [toName, toPhone, toGstin, toAddress]) {
      c.clear();
    }
    listTitle = 'List';
    items = [];
    gstOn = true;
    number = '';
    dirty = false;
    final next = await LocalDbService.nextQuotationNumber();
    // A save made while the number was being worked out has fixed its own.
    if (id == null) number = next;
    notifyListeners();
  }

  /// Puts a saved quotation on screen to edit, print again or finish.
  void load(Quotation q) {
    started = true;
    id = q.id;
    number = q.number;
    status = q.status;
    createdAt = q.createdAt;
    validTill =
        DateTime.tryParse(q.validTill) ??
        _today().add(const Duration(days: 15));
    fromName.text = q.from['name'] ?? '';
    fromPhone.text = q.from['phone'] ?? '';
    fromGstin.text = q.from['gstin'] ?? '';
    fromAddress.text = q.from['address'] ?? '';
    toName.text = q.to['name'] ?? '';
    toPhone.text = q.to['phone'] ?? '';
    toGstin.text = q.to['gstin'] ?? '';
    toAddress.text = q.to['address'] ?? '';
    listTitle = q.listTitle.trim().isEmpty ? 'List' : q.listTitle;
    items = [...q.items];
    gstOn = q.gstOn;
    dirty = false;
    notifyListeners();
  }

  Quotation toQuotation(String status) {
    final now = DateTime.now();
    return Quotation(
      id: id!,
      number: number,
      status: status,
      validTill: _iso(validTill),
      from: {
        'name': fromName.text.trim(),
        'phone': fromPhone.text.trim(),
        'gstin': fromGstin.text.trim().toUpperCase(),
        'address': fromAddress.text.trim(),
      },
      to: {
        'name': toName.text.trim(),
        'phone': toPhone.text.trim(),
        'gstin': toGstin.text.trim().toUpperCase(),
        'address': toAddress.text.trim(),
      },
      listTitle: listTitle,
      items: filledItems,
      gstOn: gstOn,
      createdAt: createdAt ?? now,
      updatedAt: now,
    );
  }

  void saved(Quotation q) {
    status = q.status;
    dirty = false;
    notifyListeners();
  }

  /// The quotation on screen went out (printed, saved as a PDF or shared)
  /// and now belongs to the history. Edits made meanwhile stay unsaved.
  void markIssued() {
    status = Quotation.issued;
    notifyListeners();
  }

  /// Saves the customer typed under Quotation to among the shop's customers:
  /// name, phone and address (customers keep no GSTIN). Null once saved;
  /// when a saved customer already has that name or phone (as Billing tells
  /// them apart), that customer's name, and nothing is saved.
  Future<String?> saveCustomer({required String dialCode}) async {
    final name = toName.text.trim();
    final phone = _customerPhone(toPhone.text, dialCode);
    final address = toAddress.text.trim();
    for (final c in await LocalDbService.getCustomers()) {
      if (c.name.trim().toLowerCase() == name.toLowerCase() ||
          (phone.isNotEmpty &&
              _customerPhone(c.phone ?? '', dialCode) == phone)) {
        return c.name;
      }
    }
    await LocalDbService.upsertCustomerByPhone(
      name: name,
      phone: phone.isEmpty ? null : phone,
      address: address.isEmpty ? null : address,
    );
    return null;
  }

  @override
  void dispose() {
    for (final c in _fields) {
      c.dispose();
    }
    super.dispose();
  }
}

/// Utilities → Quotation: a price quotation for a customer, written here,
/// kept as a draft or printed (Windows print dialog, or saved as a PDF).
/// Prices include GST, as on bills.
class QuotationPage extends StatefulWidget {
  const QuotationPage({
    super.key,
    required this.editor,
    required this.shop,
    required this.products,
    required this.variantsByProduct,
    required this.gstinProblem,
    required this.toast,
  });

  final QuotationEditor editor;
  final QuotationShop shop;
  final List<Product> products;
  final Map<String, List<ProductVariant>> variantsByProduct;

  /// What's wrong with a GSTIN typed here, or null when it checks out.
  final String? Function(String gstin) gstinProblem;
  final void Function(String message, {bool isError}) toast;

  @override
  State<QuotationPage> createState() => _QuotationPageState();
}

class _QuotationPageState extends State<QuotationPage> {
  static const double _wQty = 150;
  static const double _wRate = 140;
  static const double _wAmount = 150;
  static const double _wDelete = 56;

  QuotationEditor get e => widget.editor;
  QuotationShop get shop => widget.shop;

  bool get _busy => e.busy;
  bool _renaming = false;

  /// The line Add item last put the cursor in, and a counter that changes
  /// each time, so that line takes the focus once.
  int _focusLine = -1;
  int _focusTick = 0;

  // What can be quoted (each product, or each of its variants), worked out
  // again only when the products change.
  List<(Product, ProductVariant?)>? _catalog;
  List<Product>? _catalogProducts;
  Map<String, List<ProductVariant>>? _catalogVariants;
  final _titleCtrl = TextEditingController();
  final _titleFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    e.shop = shop;
    if (!e.started) e.startNew(shop);
    e.addListener(_refresh);
    _titleFocus.addListener(() {
      if (!_titleFocus.hasFocus && _renaming) _finishRename();
    });
  }

  @override
  void didUpdateWidget(QuotationPage old) {
    super.didUpdateWidget(old);
    if (old.editor != widget.editor) {
      old.editor.removeListener(_refresh);
      widget.editor.addListener(_refresh);
    }
    e.shop = shop;
  }

  @override
  void dispose() {
    e.removeListener(_refresh);
    _titleCtrl.dispose();
    _titleFocus.dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  // ── Saving and printing ────────────────────────────────────────────────

  /// Saves the quotation on screen as [status]. The first save gives it its
  /// id and number. Null when there was nothing to save or it failed.
  Future<Quotation?> _save(String status) async {
    if (e.isBlank) {
      widget.toast('Add an item or a customer first', isError: true);
      return null;
    }
    if (e.items.any((i) => i.name.trim().isEmpty && i.rate != 0)) {
      widget.toast('Give every item in the list a name', isError: true);
      return null;
    }
    final fresh = e.id == null;
    if (fresh) {
      final id = const Uuid().v4();
      final created = DateTime.now();
      e.id = id;
      e.createdAt = created;
      // Other tills' quotations arrive only with a pull, so take one first:
      // a number another till has issued since isn't issued again here.
      // Offline, or when the cloud is slow, this till's own list decides.
      if (ConnectivityService.instance.isOnline) {
        try {
          await ConnectivityService.instance.pullQuotations().timeout(
            const Duration(seconds: 3),
            onTimeout: () {},
          );
        } catch (_) {}
      }
      final number = await LocalDbService.nextQuotationNumber(created);
      // Another quotation was opened meanwhile (its prompt said this one
      // would be lost): nothing left to save.
      if (e.id != id) return null;
      e.number = number;
    }
    final q = e.toQuotation(status);
    try {
      await LocalDbService.saveQuotation(q);
    } catch (err) {
      // Only if it is still the one on screen: another may have been opened
      // from the lists while this was being written.
      if (fresh && e.id == q.id) {
        e.id = null;
        e.createdAt = null;
      }
      widget.toast('Could not save the quotation: $err', isError: true);
      return null;
    }
    ConnectivityService.instance.syncNow();
    if (e.id == q.id) e.saved(q);
    return q;
  }

  Future<void> _saveDraft() async {
    if (_busy) return;
    e.setBusy(true);
    try {
      // A printed quotation stays in the history when its edits are saved.
      final q = await _save(e.isIssued ? Quotation.issued : Quotation.draft);
      if (q != null) {
        widget.toast(
          q.isDraft ? 'Draft saved · ${q.number}' : 'Saved · ${q.number}',
        );
      }
    } finally {
      e.setBusy(false);
    }
  }

  /// Print, Save as PDF and Share all start here. The quotation is saved
  /// first (so it is never lost, and has its number for the previews), the
  /// template picker opens with the last template used highlighted, and the
  /// chosen one is printed (Windows print dialog), saved or shared. Once
  /// that is done it moves from the drafts to the history.
  Future<void> _output(_Out action) async {
    if (_busy) return;
    if (e.filledItems.isEmpty) {
      widget.toast('Add an item to the list first', isError: true);
      return;
    }
    e.setBusy(true);
    try {
      final q = await _save(e.status);
      // Nothing saved, or another quotation was opened from the lists while
      // this one was being saved: nothing to print for it.
      if (q == null || e.id != q.id) return;
      final last = await _rememberedTemplate();
      if (!mounted) return;
      final template = await showDialog<String>(
        context: context,
        builder: (_) => _TemplatePicker(
          action: action,
          initial: last,
          render: (t) async => _render(
            q,
            t,
            logoPath: await QuotationPdf.previewLogo(shop.logoPath),
          ),
        ),
      );
      if (template == null) return;
      await _rememberTemplate(template);
      final bytes = await _render(q, template);
      final done = switch (action) {
        _Out.print => await Printing.layoutPdf(
          onLayout: (_) async => bytes,
          name: 'Quotation ${q.number}',
        ),
        _Out.pdf => await _savePdf(q, bytes),
        _Out.share => await _share(q, bytes),
      };
      // What went out moves to the history: only its status changes, so a
      // deletion made meanwhile from the lists stands (BillCat stays usable
      // while the print dialog is open).
      if (done && q.isDraft) {
        if (await LocalDbService.markQuotationIssued(q.id)) {
          ConnectivityService.instance.syncNow();
          if (e.id == q.id) e.markIssued();
        }
      }
    } catch (err) {
      widget.toast('Could not finish the quotation: $err', isError: true);
    } finally {
      e.setBusy(false);
    }
  }

  /// [logoPath] stands in for the shop's logo (the previews' small copy).
  Future<Uint8List> _render(
    Quotation q,
    String template, {
    String? logoPath,
  }) => QuotationPdf.build(
    q,
    template: template,
    logoPath: logoPath ?? shop.logoPath,
    email: shop.email,
    terms: shop.terms,
    taxLabel: shop.taxLabel,
    currencyCode: shop.currencyCode,
    currencySymbol: shop.currencySymbol,
    state: shop.state,
    footer: shop.footer,
    shopRate: shop.taxRate,
  );

  /// Share on WhatsApp through its web link (wa.me), from the shop's own
  /// WhatsApp, as bills' e-bill link mode does: the PDF is kept in
  /// Documents\BillCat Quotations and put on the clipboard as a file, and a
  /// chat opens to the customer's number with the message typed, so Ctrl+V
  /// attaches the PDF before sending (the link itself can only carry text).
  Future<bool> _share(Quotation q, Uint8List bytes) async {
    final docs = await getApplicationDocumentsDirectory();
    final sep = Platform.pathSeparator;
    final dir = Directory('${docs.path}${sep}BillCat Quotations');
    await dir.create(recursive: true);
    final safe = q.number.replaceAll(RegExp(r'[\\/:*?"<>|]'), '-');
    final file = File('${dir.path}${sep}Quotation $safe.pdf');
    await file.writeAsBytes(bytes);
    final copied = _copyFileToClipboard(file.path);

    final name = (q.to['name'] ?? '').trim();
    final store = (q.from['name'] ?? '').trim();
    final till = DateTime.tryParse(q.validTill);
    final message = [
      'Hi ${name.isEmpty ? 'there' : name},',
      'Thank you for your interest in ${store.isEmpty ? 'our shop' : store}!',
      'Here is our Quotation #${q.number} for ${shop.money(q.total)}'
          '${till == null ? '' : ', valid till ${_dmy(till)}'}.',
    ].join('\n');
    final number = _waNumber(q.to['phone'] ?? '', shop.dialCode);
    var opened = false;
    try {
      // With no number, wa.me lets WhatsApp ask which chat to open.
      opened = await launchUrl(
        Uri(
          scheme: 'https',
          host: 'wa.me',
          path: '/$number',
          queryParameters: {'text': message},
        ),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      opened = false;
    }
    if (!opened) {
      widget.toast('Could not open WhatsApp', isError: true);
      return false;
    }
    widget.toast(
      copied
          ? number.isEmpty
                ? 'Choose the chat, then press Ctrl+V to attach the PDF'
                : 'PDF copied — press Ctrl+V in the chat to attach it'
          : 'PDF saved to ${file.path} — attach it in the chat',
    );
    return true;
  }

  /// This PC's last template, kept beside BillCat's databases.
  static Future<File> _templateFile() async {
    final base = await getApplicationSupportDirectory();
    final sep = Platform.pathSeparator;
    return File('${base.path}${sep}BillCat${sep}quotation_template.txt');
  }

  static Future<String> _rememberedTemplate() async {
    try {
      final f = await _templateFile();
      if (await f.exists()) {
        final t = (await f.readAsString()).trim();
        if (QuotationPdf.templates.contains(t)) return t;
      }
    } catch (_) {}
    return QuotationPdf.templates.first;
  }

  static Future<void> _rememberTemplate(String template) async {
    try {
      final f = await _templateFile();
      await f.parent.create(recursive: true);
      await f.writeAsString(template);
    } catch (_) {}
  }

  Future<bool> _savePdf(Quotation q, Uint8List bytes) async {
    final safe = q.number.replaceAll(RegExp(r'[\\/:*?"<>|]'), '-');
    final path = await FilePicker.platform.saveFile(
      dialogTitle: 'Save quotation as PDF',
      fileName: 'Quotation $safe.pdf',
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
      lockParentWindow: true,
    );
    if (path == null) return false;
    final file = path.toLowerCase().endsWith('.pdf') ? path : '$path.pdf';
    await File(file).writeAsBytes(bytes);
    widget.toast('Saved $file');
    return true;
  }

  Future<void> _clear() async {
    if (e.dirty && !e.isBlank) {
      final ok = await _confirm(
        context,
        title: 'Clear this quotation?',
        body: 'Changes not saved as a draft will be lost.',
        action: 'Clear',
        danger: true,
      );
      if (!ok) return;
    }
    await e.startNew(shop);
  }

  Future<void> _pickValidTill() async {
    final today = _today();
    final picked = await showDatePicker(
      context: context,
      initialDate: e.validTill.isBefore(today) ? today : e.validTill,
      firstDate: today,
      lastDate: today.add(const Duration(days: 730)),
      helpText: 'Valid till',
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: Theme.of(ctx).colorScheme.copyWith(
            primary: AppColors.primary,
            onPrimary: Colors.white,
          ),
          datePickerTheme: const DatePickerThemeData(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) e.update(() => e.validTill = picked);
  }

  // ── Items ──────────────────────────────────────────────────────────────

  List<(Product, ProductVariant?)> get _sellables {
    if (_catalog == null ||
        !identical(_catalogProducts, widget.products) ||
        !identical(_catalogVariants, widget.variantsByProduct)) {
      _catalogProducts = widget.products;
      _catalogVariants = widget.variantsByProduct;
      _catalog = _sellableList(widget.products, widget.variantsByProduct);
    }
    return _catalog!;
  }

  QuotationItem _emptyLine() =>
      QuotationItem(quantity: 1, taxPercent: shop.taxRate);

  /// Add item: an empty line at the bottom of the list with the cursor in
  /// its name, or the empty line already there.
  void _addLine() {
    if (e.items.isEmpty || !QuotationEditor.isEmptyLine(e.items.last)) {
      e.update(() => e.items = [...e.items, _emptyLine()]);
    }
    setState(() {
      _focusLine = e.items.length - 1;
      _focusTick++;
    });
    // Once that line has taken the focus, a later rebuild (lines removed
    // above it) mustn't hand it to whichever line is in that place then.
    WidgetsBinding.instance.addPostFrameCallback((_) => _focusLine = -1);
  }

  void _updateLine(int i, QuotationItem item) => e.update(() {
    e.items = [...e.items];
    e.items[i] = item;
  });

  void _removeLine(int i) => e.update(() {
    e.items = [...e.items]..removeAt(i);
  });

  /// A product picked in line [i], from its suggestions or by its code. A
  /// scanned code already on another line raises that line's quantity
  /// instead, and the cursor moves on to an empty line for the next scan.
  void _pickIntoLine(
    int i,
    Product p,
    ProductVariant? v, {
    required bool scanned,
  }) {
    final key = v?.id ?? p.id;
    final other = e.items.indexWhere((x) => x.productId == key);
    if (scanned && other >= 0 && other != i) {
      e.update(() {
        e.items = [...e.items];
        e.items[other] = e.items[other].copyWith(
          quantity: e.items[other].quantity + 1,
        );
        e.items[i] = _emptyLine();
      });
      return;
    }
    e.update(() {
      e.items = [...e.items];
      e.items[i] = e.items[i].copyWith(
        productId: key,
        name: v == null ? p.name : '${p.name} (${v.label})',
        sku: v != null && v.sku.isNotEmpty ? v.sku : p.sku,
        rate: v?.price ?? p.price,
        taxPercent: p.rateWith(shop.taxRate),
      );
    });
    if (scanned) _addLine();
  }

  /// Enter in a line's rate: the last line goes on to a new one; any other
  /// just takes what was typed.
  void _nextAfter(int i) {
    if (i == e.items.length - 1 && !QuotationEditor.isEmptyLine(e.items[i])) {
      _addLine();
    } else {
      FocusManager.instance.primaryFocus?.unfocus();
    }
  }

  Future<void> _pickProducts() async {
    if (widget.products.isEmpty) {
      widget.toast('No products in Inventory yet', isError: true);
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (_) => _ProductPicker(
        products: widget.products,
        variantsByProduct: widget.variantsByProduct,
        money: shop.money,
        onPick: _addProduct,
      ),
    );
  }

  /// A product, or one of its variants, onto the list; picking it again
  /// raises its quantity instead. An empty line left by Add item takes it,
  /// rather than staying above it.
  void _addProduct(Product p, ProductVariant? v) {
    final key = v?.id ?? p.id;
    e.update(() {
      e.items = [...e.items];
      final at = e.items.indexWhere((i) => i.productId == key);
      if (at >= 0) {
        e.items[at] = e.items[at].copyWith(
          quantity: e.items[at].quantity + 1,
        );
        return;
      }
      final line = QuotationItem(
        productId: key,
        name: v == null ? p.name : '${p.name} (${v.label})',
        sku: v != null && v.sku.isNotEmpty ? v.sku : p.sku,
        quantity: 1,
        rate: v?.price ?? p.price,
        taxPercent: p.rateWith(shop.taxRate),
      );
      final free = e.items.indexWhere(QuotationEditor.isEmptyLine);
      if (free >= 0) {
        e.items[free] = line;
      } else {
        e.items.add(line);
      }
    });
  }

  /// Add customer: the customer typed under Quotation to goes into the
  /// shop's customers, as Billing's add-customer button saves one. With no
  /// name typed yet it lists the saved customers to pick from instead.
  Future<void> _addCustomer() async {
    if (e.toName.text.trim().isEmpty) return _pickCustomer();
    try {
      final already = await e.saveCustomer(dialCode: shop.dialCode);
      if (already != null) {
        widget.toast('$already is already in your customers');
        return;
      }
    } catch (err) {
      widget.toast('Could not save the customer: $err', isError: true);
      return;
    }
    if (ConnectivityService.instance.isOnline) {
      ConnectivityService.instance.syncNow();
    }
    widget.toast('Customer saved!');
  }

  Future<void> _pickCustomer() async {
    final c = await showDialog<Customer>(
      context: context,
      builder: (_) => const _CustomerPicker(),
    );
    if (c == null) return;
    // The picked customer replaces the whole party; saved customers have
    // no GSTIN, so the previous one's goes.
    e.update(() {
      e.toName.text = c.name;
      e.toPhone.text = c.phone ?? '';
      e.toGstin.clear();
      e.toAddress.text = c.address ?? '';
    });
  }

  // ── List title ─────────────────────────────────────────────────────────

  void _startRename() {
    _titleCtrl.text = e.listTitle;
    setState(() => _renaming = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _titleFocus.requestFocus();
      _titleCtrl.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _titleCtrl.text.length,
      );
    });
  }

  void _finishRename({bool cancel = false}) {
    if (!_renaming) return;
    final title = _titleCtrl.text.trim();
    setState(() => _renaming = false);
    if (!cancel && title.isNotEmpty && title != e.listTitle) {
      e.update(() => e.listTitle = title);
    }
  }

  // ── Build ──────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: _page,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(28, 24, 28, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _header(),
                  const SizedBox(height: 22),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: _fromCard()),
                        const SizedBox(width: 22),
                        Expanded(child: _toCard()),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  _listCard(),
                ],
              ),
            ),
          ),
          _summaryBar(),
        ],
      ),
    );
  }

  Widget _header() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Quotation',
              style: GoogleFonts.manrope(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: AppColors.textDark,
                height: 1.15,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: _chip,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    e.number.isEmpty ? '#QT-…' : '#${e.number}',
                    style: _mono(12.5, color: _soft),
                  ),
                ),
                const SizedBox(width: 10),
                _validTillPill(),
              ],
            ),
          ],
        ),
        const Spacer(),
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Row(
            children: [
              OutlinedButton.icon(
                onPressed: _busy ? null : _saveDraft,
                icon: const Icon(
                  Icons.edit_note_rounded,
                  size: 18,
                  color: AppColors.accentBlue,
                ),
                label: Text(
                  'Draft',
                  style: _inter(13, weight: FontWeight.w600),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.textDark,
                  backgroundColor: Colors.white,
                  side: const BorderSide(color: AppColors.border),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9,
                  ),
                  minimumSize: Size.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(9),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              TextButton.icon(
                onPressed: _busy ? null : _clear,
                icon: const Icon(Icons.delete_outline_rounded, size: 16),
                label: Text(
                  'Clear',
                  style: _inter(13, weight: FontWeight.w500, color: _muted),
                ),
                style: TextButton.styleFrom(
                  foregroundColor: _muted,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  minimumSize: Size.zero,
                ),
              ),
              const SizedBox(width: 10),
              _printButton(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _validTillPill() => Material(
    color: Colors.white,
    shape: const StadiumBorder(side: BorderSide(color: _line)),
    child: InkWell(
      customBorder: const StadiumBorder(),
      onTap: _pickValidTill,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Valid till', style: _inter(12.5, color: _muted)),
            const SizedBox(width: 8),
            Text(_dmy(e.validTill), style: _mono(12.5, weight: FontWeight.w700)),
            const SizedBox(width: 10),
            const Icon(
              Icons.calendar_today_outlined,
              size: 15,
              color: AppColors.textDark,
            ),
          ],
        ),
      ),
    ),
  );

  /// Print Quotation, with Print / Save as PDF behind the chevron.
  Widget _printButton() => Material(
    color: AppColors.primary,
    borderRadius: BorderRadius.circular(9),
    clipBehavior: Clip.antiAlias,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: _busy ? null : () => _output(_Out.print),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(15, 9, 14, 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(
                        Icons.print_outlined,
                        size: 16,
                        color: Colors.white,
                      ),
                const SizedBox(width: 8),
                Text(
                  'Print Quotation',
                  style: _inter(
                    13,
                    weight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
        Container(width: 1, height: 20, color: Colors.white24),
        PopupMenuButton<String>(
          tooltip: '',
          enabled: !_busy,
          offset: const Offset(0, 38),
          color: Colors.white,
          elevation: 4,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          onSelected: (v) => _output(switch (v) {
            'pdf' => _Out.pdf,
            'share' => _Out.share,
            _ => _Out.print,
          }),
          itemBuilder: (_) => [
            for (final (value, icon, label) in const [
              ('print', Icons.print_outlined, 'Print'),
              ('pdf', Icons.picture_as_pdf_outlined, 'Save as PDF'),
              ('share', Icons.share_outlined, 'Share on WhatsApp'),
            ])
              PopupMenuItem<String>(
                value: value,
                height: 40,
                child: Row(
                  children: [
                    Icon(icon, size: 16, color: _muted),
                    const SizedBox(width: 10),
                    Text(label, style: _inter(13, weight: FontWeight.w500)),
                  ],
                ),
              ),
          ],
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 9, vertical: 8),
            child: Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 18,
              color: Colors.white,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _card({
    required String title,
    required Widget trailing,
    required List<Widget> children,
  }) => Container(
    padding: const EdgeInsets.fromLTRB(22, 14, 22, 22),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: AppColors.border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 44,
          child: Row(
            children: [
              Text(title, style: _inter(15, weight: FontWeight.w700)),
              const Spacer(),
              trailing,
            ],
          ),
        ),
        const SizedBox(height: 10),
        const Divider(height: 1, color: AppColors.border),
        const SizedBox(height: 16),
        ...children,
      ],
    ),
  );

  Widget _fromCard() => _card(
    title: 'Quotation from',
    trailing: Text('Your business', style: _inter(12, color: _muted)),
    children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: _field('Business name', e.fromName)),
          const SizedBox(width: 16),
          Expanded(child: _field('Phone', e.fromPhone, phone: true)),
        ],
      ),
      const SizedBox(height: 14),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 4, child: _field('GSTIN', e.fromGstin, gstin: true)),
          const SizedBox(width: 16),
          Expanded(flex: 5, child: _field('Address', e.fromAddress)),
        ],
      ),
    ],
  );

  Widget _toCard() => _card(
    title: 'Quotation to',
    trailing: _pill(
      'Add customer',
      Icons.person_add_alt_1_outlined,
      _busy ? null : _addCustomer,
    ),
    children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: _field('Customer name', e.toName)),
          const SizedBox(width: 16),
          Expanded(child: _field('Phone', e.toPhone, phone: true)),
        ],
      ),
      const SizedBox(height: 14),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 4, child: _field('GSTIN', e.toGstin, gstin: true)),
          const SizedBox(width: 16),
          Expanded(flex: 5, child: _field('Address', e.toAddress)),
        ],
      ),
    ],
  );

  /// A labelled box. A GSTIN takes capitals and digits only, and says under
  /// itself what is wrong with it, as Settings does.
  Widget _field(
    String label,
    TextEditingController ctrl, {
    bool gstin = false,
    bool phone = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: _inter(12, weight: FontWeight.w600)),
        const SizedBox(height: 6),
        TextField(
          controller: ctrl,
          style: gstin ? _mono(12.5) : _inter(13.5),
          keyboardType: phone ? TextInputType.phone : TextInputType.text,
          inputFormatters: gstin
              ? [
                  FilteringTextInputFormatter.allow(RegExp('[0-9A-Za-z]')),
                  LengthLimitingTextInputFormatter(15),
                  _UpperCase(),
                ]
              : null,
          decoration: _boxDecoration(),
        ),
        if (gstin)
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: ctrl,
            builder: (_, v, _) {
              final problem = widget.gstinProblem(v.text);
              if (problem == null) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Text(
                  problem,
                  style: _inter(11.5, color: AppColors.error),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _pill(String label, IconData icon, VoidCallback? onTap) =>
      OutlinedButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 17, color: AppColors.textDark),
        label: Text(label, style: _inter(13, weight: FontWeight.w600)),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.textDark,
          backgroundColor: Colors.white,
          side: const BorderSide(color: _line),
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        ),
      );

  TextStyle get _head => _inter(12.5, weight: FontWeight.w600, color: _soft);

  Widget _listCard() {
    final n = e.items.length;
    final filled = e.filledItems.length;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 12, 22, 12),
            child: SizedBox(
              height: 34,
              child: Row(
                children: [
                  if (_renaming)
                    SizedBox(width: 240, child: _titleEditor())
                  else ...[
                    Text(e.listTitle, style: _inter(15, weight: FontWeight.w700)),
                    const SizedBox(width: 6),
                    Tooltip(
                      message: 'Rename the list',
                      child: InkWell(
                        borderRadius: BorderRadius.circular(6),
                        onTap: _startRename,
                        child: const Padding(
                          padding: EdgeInsets.all(5),
                          child: Icon(
                            Icons.edit_outlined,
                            size: 15,
                            color: _muted,
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: _strip,
                      borderRadius: BorderRadius.circular(100),
                    ),
                    child: Text(
                      '$filled item${filled == 1 ? '' : 's'}',
                      style: _inter(11.5, weight: FontWeight.w600, color: _soft),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    'Prices in ${shop.currencyCode} (${shop.currencySymbol})',
                    style: _inter(12, color: _muted),
                  ),
                ],
              ),
            ),
          ),
          Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 22),
            decoration: const BoxDecoration(
              color: _strip,
              border: Border(
                top: BorderSide(color: AppColors.border),
                bottom: BorderSide(color: AppColors.border),
              ),
            ),
            child: Row(
              children: [
                Expanded(child: Text('Item', style: _head)),
                SizedBox(
                  width: _wQty,
                  child: Text('Qty', textAlign: TextAlign.center, style: _head),
                ),
                SizedBox(
                  width: _wRate,
                  child: Text('Rate', textAlign: TextAlign.right, style: _head),
                ),
                SizedBox(
                  width: _wAmount,
                  child: Text(
                    'Amount',
                    textAlign: TextAlign.right,
                    style: _head,
                  ),
                ),
                const SizedBox(width: _wDelete),
              ],
            ),
          ),
          if (n == 0)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 30),
              child: Center(
                child: Text(
                  'No items yet. Add an item, or pick from your products.',
                  style: _inter(13, color: _muted),
                ),
              ),
            ),
          for (var i = 0; i < n; i++) ...[
            if (i > 0) const Divider(height: 1, color: AppColors.border),
            _QuoteLine(
              key: ValueKey(i),
              item: e.items[i],
              catalog: _sellables,
              shop: shop,
              focusTick: i == _focusLine ? _focusTick : null,
              onChanged: (item) => _updateLine(i, item),
              onPicked: (p, v, {required scanned}) =>
                  _pickIntoLine(i, p, v, scanned: scanned),
              onRemove: () => _removeLine(i),
              onNext: () => _nextAfter(i),
            ),
          ],
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
            decoration: const BoxDecoration(
              color: _strip,
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: Row(
              children: [
                _pill('Add item', Icons.add_rounded, _busy ? null : _addLine),
                const SizedBox(width: 10),
                _pill(
                  'From products',
                  Icons.inventory_2_outlined,
                  _busy ? null : _pickProducts,
                ),
                const Spacer(),
                Text(
                  'Tip: Adjust quantities inline',
                  style: _inter(12, color: _muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The list's name, renamed in place. Enter or leaving the box keeps the
  /// new name; Esc keeps the old one (and doesn't reach full screen).
  Widget _titleEditor() => Focus(
    onKeyEvent: (node, event) {
      if (event is KeyDownEvent &&
          event.logicalKey == LogicalKeyboardKey.escape) {
        _finishRename(cancel: true);
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    },
    child: TextField(
      controller: _titleCtrl,
      focusNode: _titleFocus,
      style: _inter(15, weight: FontWeight.w700),
      onSubmitted: (_) => _finishRename(),
      decoration: _boxDecoration().copyWith(
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      ),
    ),
  );

  /// Subtotal and GST on the left, the total on the right. Prices include
  /// GST, so the subtotal is the total less the GST inside it.
  Widget _summaryBar() {
    final preview = Quotation(
      id: '',
      items: e.filledItems,
      gstOn: e.gstOn,
      createdAt: DateTime(0),
      updatedAt: DateTime(0),
    );
    final rates = {
      for (final i in e.filledItems)
        if (i.taxPercent > 0) i.taxPercent,
    }.toList()..sort();
    final gstLabel = rates.isEmpty
        ? shop.taxLabel
        : '${shop.taxLabel} (${rates.map((r) => '${_plain(r)}%').join(', ')})';
    return Container(
      padding: const EdgeInsets.fromLTRB(28, 14, 28, 14),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          Text('Subtotal', style: _inter(14, color: _muted)),
          const SizedBox(width: 10),
          Text(
            shop.money(preview.subtotal),
            style: _inter(14.5, weight: FontWeight.w600),
          ),
          const SizedBox(width: 30),
          SizedBox(
            width: 22,
            height: 22,
            child: Checkbox(
              value: e.gstOn,
              onChanged: (v) => e.update(() => e.gstOn = v ?? true),
              activeColor: AppColors.accentBlue,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
              side: const BorderSide(color: Color(0xFF94A3B8), width: 1.4),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () => e.update(() => e.gstOn = !e.gstOn),
            child: Text(gstLabel, style: _inter(14, color: _muted)),
          ),
          const SizedBox(width: 10),
          Text(
            shop.money(preview.gstAmount),
            style: _inter(
              14.5,
              weight: FontWeight.w600,
              color: e.gstOn ? AppColors.textDark : const Color(0xFF94A3B8),
            ),
          ),
          const Spacer(),
          Container(width: 1, height: 46, color: AppColors.border),
          const SizedBox(width: 26),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('Total amount', style: _inter(13, weight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text('Inclusive of taxes', style: _inter(12, color: _muted)),
            ],
          ),
          const SizedBox(width: 20),
          Text(
            shop.money(preview.total),
            style: GoogleFonts.inter(
              fontSize: 36,
              fontWeight: FontWeight.w600,
              color: AppColors.textDark,
              letterSpacing: -0.8,
              height: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}

/// What the template picker was opened for.
enum _Out { print, pdf, share }

/// The template picker that Print, Save as PDF and Share all open first:
/// the quotation as it would come out in each template, the last one used
/// outlined. Clicking a template closes it with that one; Enter takes the
/// outlined one, Esc cancels.
class _TemplatePicker extends StatefulWidget {
  const _TemplatePicker({
    required this.action,
    required this.initial,
    required this.render,
  });

  final _Out action;
  final String initial;
  final Future<Uint8List> Function(String template) render;

  @override
  State<_TemplatePicker> createState() => _TemplatePickerState();
}

class _TemplatePickerState extends State<_TemplatePicker> {
  /// Each template's first page as a picture, once drawn.
  final Map<String, Uint8List> _previews = {};
  final Set<String> _failed = {};

  @override
  void initState() {
    super.initState();
    _drawPreviews();
  }

  /// One template at a time, so each preview shows as soon as it is ready.
  Future<void> _drawPreviews() async {
    for (final t in QuotationPdf.templates) {
      try {
        final pdf = await widget.render(t);
        final page = await Printing.raster(
          pdf,
          pages: const [0],
          dpi: 48,
        ).first;
        final png = await page.toPng();
        if (!mounted) return;
        setState(() => _previews[t] = png);
      } catch (_) {
        if (!mounted) return;
        setState(() => _failed.add(t));
      }
    }
  }

  String get _verb => switch (widget.action) {
    _Out.print => 'print it',
    _Out.pdf => 'save it as a PDF',
    _Out.share => 'share it on WhatsApp',
  };

  @override
  Widget build(BuildContext context) {
    void pickInitial() => Navigator.pop(context, widget.initial);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter): pickInitial,
        const SingleActivator(LogicalKeyboardKey.numpadEnter): pickInitial,
      },
      child: Focus(
        autofocus: true,
        child: _dialogShell(
          context: context,
          title: 'Choose a template',
          icon: Icons.dashboard_customize_outlined,
          width: 760,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 14, 22, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Click a template to $_verb.',
                  style: _inter(13, color: _muted),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 14,
                  runSpacing: 14,
                  children: [
                    for (final t in QuotationPdf.templates) _card(t),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _card(String template) {
    final last = template == widget.initial;
    final png = _previews[template];
    return SizedBox(
      width: 226,
      child: Material(
        color: Colors.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: last ? AppColors.primary : AppColors.border,
            width: last ? 2 : 1,
          ),
        ),
        child: InkWell(
          onTap: () => Navigator.pop(context, template),
          child: Column(
            children: [
              Container(
                height: 250,
                width: double.infinity,
                color: _page,
                padding: const EdgeInsets.all(12),
                alignment: Alignment.center,
                child: png != null
                    ? Container(
                        decoration: BoxDecoration(
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Image.memory(
                          png,
                          fit: BoxFit.contain,
                          filterQuality: FilterQuality.medium,
                        ),
                      )
                    : _failed.contains(template)
                    ? const Icon(Icons.broken_image_outlined, color: _muted)
                    : const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Row(
                  children: [
                    Text(template, style: _inter(13.5, weight: FontWeight.w600)),
                    const Spacer(),
                    if (last)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: _chip,
                          borderRadius: BorderRadius.circular(100),
                        ),
                        child: Text(
                          'Last used',
                          style: _inter(
                            11,
                            weight: FontWeight.w600,
                            color: AppColors.accentBlue,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Puts the file at [path] on the Windows clipboard the way Explorer's Copy
/// does, so Ctrl+V in a WhatsApp chat attaches it. False if Windows refused.
bool _copyFileToClipboard(String path) {
  // DROPFILES, then the path in UTF-16 ending in two nulls.
  final units = '$path\u0000\u0000'.codeUnits;
  final header = ffi.sizeOf<win32.DROPFILES>();
  final mem = win32.GlobalAlloc(win32.GHND, header + units.length * 2);
  if (mem.address == 0) return false;
  final p = win32.GlobalLock(mem);
  if (p.address == 0) {
    win32.GlobalFree(mem);
    return false;
  }
  p.cast<win32.DROPFILES>().ref
    ..pFiles = header
    ..fWide = 1;
  final chars = ffi.Pointer<ffi.Uint16>.fromAddress(p.address + header);
  for (var i = 0; i < units.length; i++) {
    chars[i] = units[i];
  }
  win32.GlobalUnlock(mem);
  if (win32.OpenClipboard(win32.GetForegroundWindow()) == 0) {
    win32.GlobalFree(mem);
    return false;
  }
  win32.EmptyClipboard();
  final placed = win32.SetClipboardData(win32.CF_HDROP, mem.address) != 0;
  win32.CloseClipboard();
  // Once placed, the clipboard owns the memory.
  if (!placed) win32.GlobalFree(mem);
  return placed;
}

/// A phone number the way wa.me wants it, as bills do it: digits only,
/// country code first, no plus. A local number gets the shop's [dialCode];
/// one typed with '+', or longer than a local number and already starting
/// with the dial code, is taken as international. A leading 0 or 00 is
/// dropped first. Empty when nothing usable is left.
String _waNumber(String phone, String dialCode) {
  var digits = phone.replaceAll(RegExp(r'[^\d]'), '');
  if (digits.startsWith('00')) return digits.substring(2);
  if (digits.startsWith('0')) digits = digits.substring(1);
  if (digits.isEmpty) return '';
  final cc = dialCode.replaceAll(RegExp(r'[^\d]'), '');
  final international =
      phone.trim().startsWith('+') ||
      (digits.length > 10 && digits.startsWith(cc));
  return international ? digits : '$cc$digits';
}

/// Whether a [scanned] code is the [stored] barcode, as the billing screen
/// decides it: the scanner may add the EAN-13 check digit to the 12 digits
/// BillCat stores, or (set up as UPC-A) drop the leading 0.
bool _barcodeMatches(String stored, String scanned) {
  if (stored.isEmpty) return false;
  if (stored == scanned) return true;
  // Only a 12-digit code is printed as EAN-13, and the scanner adds back
  // exactly its check digit; a short code must not take every scan that
  // begins with it.
  if (!RegExp(r'^\d{12}$').hasMatch(stored)) return false;
  var sum = 0;
  for (var i = 0; i < 12; i++) {
    final d = stored.codeUnitAt(i) - 0x30;
    sum += i.isEven ? d : d * 3;
  }
  final ean = '$stored${(10 - sum % 10) % 10}';
  if (scanned == ean) return true;
  if (scanned.length == 12 && '0$scanned' == ean) return true;
  return false;
}

/// A customer's number the way Billing keeps them (its box takes digits
/// only): digits, without the shop's country code in front of a 10-digit
/// number, so '+91 98204 51190' is kept as 9820451190.
String _customerPhone(String typed, String dialCode) {
  final digits = typed.replaceAll(RegExp(r'\D'), '');
  final cc = dialCode.replaceAll(RegExp(r'\D'), '');
  if (cc.isNotEmpty &&
      digits.length == cc.length + 10 &&
      digits.startsWith(cc)) {
    return digits.substring(cc.length);
  }
  return digits;
}

/// Text that reads as a scanned code rather than a typed name, as the
/// billing screen tells them apart.
bool _looksLikeCode(String s) =>
    s.length >= 6 && RegExp(r'^[0-9A-Za-z\-]+$').hasMatch(s);

/// Capitals only, for a GSTIN.
class _UpperCase extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) => newValue.copyWith(text: newValue.text.toUpperCase());
}

Future<bool> _confirm(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
  bool danger = false,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      title: Text(
        title,
        style: GoogleFonts.manrope(fontSize: 16, fontWeight: FontWeight.w800),
      ),
      content: Text(body, style: _inter(13.5, color: _soft)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text('Cancel', style: _inter(13, color: _muted)),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: ElevatedButton.styleFrom(
            backgroundColor: danger ? AppColors.error : AppColors.primary,
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          child: Text(action, style: _inter(13, weight: FontWeight.w600, color: Colors.white)),
        ),
      ],
    ),
  );
  return ok == true;
}

/// The frame every quotation dialog shares: a title bar with a close button.
Widget _dialogShell({
  required BuildContext context,
  required String title,
  required IconData icon,
  required double width,
  required Widget child,
}) => Dialog(
  backgroundColor: Colors.white,
  surfaceTintColor: Colors.transparent,
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
  child: SizedBox(
    width: width,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(22, 14, 10, 14),
          decoration: const BoxDecoration(
            color: _page,
            borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
            border: Border(bottom: BorderSide(color: AppColors.border)),
          ),
          child: Row(
            children: [
              Icon(icon, size: 18, color: AppColors.textDark),
              const SizedBox(width: 10),
              Text(
                title,
                style: GoogleFonts.manrope(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textDark,
                ),
              ),
              const Spacer(),
              IconButton(
                tooltip: 'Close',
                icon: const Icon(Icons.close_rounded, size: 18, color: _muted),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
        Flexible(child: child),
      ],
    ),
  ),
);

/// What can be quoted, sorted by name: each product, or each of its
/// variants when it has them (the unit that is sold).
List<(Product, ProductVariant?)> _sellableList(
  List<Product> products,
  Map<String, List<ProductVariant>> variantsByProduct,
) => [
  for (final p in [...products]
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())))
    if ((variantsByProduct[p.id] ?? const []).isEmpty)
      (p, null)
    else
      for (final v in variantsByProduct[p.id]!) (p, v),
];

/// Whether [m] answers the search [q] (lower case): its name, variant,
/// SKU or barcode.
bool _sellableMatches((Product, ProductVariant?) m, String q) => [
  m.$1.name,
  m.$2?.label ?? '',
  m.$1.sku,
  m.$1.barcodeNo,
  m.$2?.sku ?? '',
  m.$2?.barcodeNo ?? '',
].any((s) => s.toLowerCase().contains(q));

/// Whether the code [q] (lower case), scanned or typed, is [m]'s barcode or
/// SKU, a scan matched the way the billing screen matches one.
bool _sellableHasCode((Product, ProductVariant?) m, String q) {
  final (barcode, sku) = m.$2 == null
      ? (m.$1.barcodeNo, m.$1.sku)
      : (m.$2!.barcodeNo, m.$2!.sku);
  return _barcodeMatches(barcode.toLowerCase(), q) ||
      (sku.isNotEmpty && sku.toLowerCase() == q);
}

/// A line's boxes: plain text until the mouse is over them or they are
/// being typed in, as the list's design shows its lines.
InputDecoration _lineDecoration({String hint = ''}) => InputDecoration(
  hintText: hint.isEmpty ? null : hint,
  hintStyle: _inter(13.5, color: const Color(0xFF94A3B8)),
  isDense: true,
  filled: true,
  fillColor: Colors.transparent,
  hoverColor: _strip,
  // Flutter adds 4 of its own beside an outlined box's text, so the text
  // sits 8 in from the box's edge.
  contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
  border: _outline(Colors.transparent),
  enabledBorder: _outline(Colors.transparent),
  focusedBorder: _outline(AppColors.primary, 1.4),
);

/// One line of the list, edited where it stands: the item's name (typing it
/// lists matching products to pick, as Billing's custom item does; anything
/// else is the item's own name), its GST rate, quantity and rate (GST
/// included). The page keeps the line; every change goes back through
/// [onChanged].
class _QuoteLine extends StatefulWidget {
  const _QuoteLine({
    super.key,
    required this.item,
    required this.catalog,
    required this.shop,
    required this.focusTick,
    required this.onChanged,
    required this.onPicked,
    required this.onRemove,
    required this.onNext,
  });

  final QuotationItem item;

  /// Everything that can be quoted: each product, or each of its variants.
  final List<(Product, ProductVariant?)> catalog;
  final QuotationShop shop;

  /// Set, and changed, when the page wants the cursor in this line's name.
  final int? focusTick;
  final ValueChanged<QuotationItem> onChanged;

  /// A product picked from the matches, or [scanned]: named by its barcode
  /// or SKU and Enter.
  final void Function(
    Product product,
    ProductVariant? variant, {
    required bool scanned,
  })
  onPicked;
  final VoidCallback onRemove;

  /// Enter in the rate.
  final VoidCallback onNext;

  @override
  State<_QuoteLine> createState() => _QuoteLineState();
}

class _QuoteLineState extends State<_QuoteLine> {
  late final _name = TextEditingController(text: widget.item.name);
  late final _qtyCtrl = TextEditingController(
    text: _qty(widget.item.quantity),
  );
  late final _rateCtrl = TextEditingController(
    text: _rateLabel(widget.item.rate),
  );
  final _nameFocus = FocusNode();
  final _qtyFocus = FocusNode();
  final _rateFocus = FocusNode();

  /// The name has been typed in since the last pick, so its matches show.
  bool _searching = false;

  /// The match the arrow keys are on; -1 for none, so Enter keeps what was
  /// typed as the item's own name.
  int _highlight = -1;

  QuotationItem get item => widget.item;

  @override
  void initState() {
    super.initState();
    _nameFocus.addListener(_nameFocusChanged);
    _qtyFocus.addListener(_qtyFocusChanged);
    _rateFocus.addListener(_rateFocusChanged);
    if (widget.focusTick != null) _focusName();
  }

  @override
  void didUpdateWidget(_QuoteLine old) {
    super.didUpdateWidget(old);
    // The boxes follow the line when it changes from outside: a product
    // picked, the stepper, a line removed above this one. The name always
    // (what is typed is the line's name already); the quantity and rate
    // only when not being typed in, so a half-typed '12.' isn't undone.
    if (_name.text != item.name) _name.text = item.name;
    if (!_qtyFocus.hasFocus && _qtyCtrl.text != _qty(item.quantity)) {
      _qtyCtrl.text = _qty(item.quantity);
    }
    if (!_rateFocus.hasFocus && _rateCtrl.text != _rateLabel(item.rate)) {
      _rateCtrl.text = _rateLabel(item.rate);
    }
    if (widget.focusTick != null && widget.focusTick != old.focusTick) {
      _focusName();
    }
  }

  @override
  void dispose() {
    // Listeners off first: a focused box losing its focus here must not
    // write to a controller already disposed.
    _nameFocus.removeListener(_nameFocusChanged);
    _qtyFocus.removeListener(_qtyFocusChanged);
    _rateFocus.removeListener(_rateFocusChanged);
    _nameFocus.dispose();
    _qtyFocus.dispose();
    _rateFocus.dispose();
    _name.dispose();
    _qtyCtrl.dispose();
    _rateCtrl.dispose();
    super.dispose();
  }

  /// The rate as the list shows it, ₹4,850.00; empty for none yet.
  String _rateLabel(double v) => v == 0 ? '' : widget.shop.money(v);

  static void _selectAll(TextEditingController c) =>
      c.selection = TextSelection(baseOffset: 0, extentOffset: c.text.length);

  void _focusName() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _nameFocus.requestFocus();
    });
  }

  void _nameFocusChanged() {
    if (!_nameFocus.hasFocus && (_searching || _highlight >= 0)) {
      setState(() {
        _searching = false;
        _highlight = -1;
      });
    }
  }

  void _qtyFocusChanged() {
    if (_qtyFocus.hasFocus) {
      _selectAll(_qtyCtrl);
    } else {
      // A box left empty, or at 0, goes back to the line's quantity.
      _qtyCtrl.text = _qty(item.quantity);
    }
  }

  void _rateFocusChanged() {
    if (_rateFocus.hasFocus) {
      // The plain figure to type over; the money format once done.
      _rateCtrl.text = item.rate == 0 ? '' : _plain(item.rate);
      _selectAll(_rateCtrl);
    } else {
      _rateCtrl.text = _rateLabel(item.rate);
    }
  }

  void _setQty(double q) {
    _qtyCtrl.text = _qty(q);
    widget.onChanged(item.copyWith(quantity: q));
  }

  /// Up to six products matching the name typed, while it is being typed.
  List<(Product, ProductVariant?)> get _matches {
    final q = _name.text.trim().toLowerCase();
    if (!_searching || q.isEmpty) return const [];
    final out = <(Product, ProductVariant?)>[];
    for (final m in widget.catalog) {
      if (!_sellableMatches(m, q)) continue;
      out.add(m);
      if (out.length == 6) break;
    }
    return out;
  }

  void _pick((Product, ProductVariant?) m, {required bool scanned}) {
    setState(() {
      _searching = false;
      _highlight = -1;
    });
    widget.onPicked(m.$1, m.$2, scanned: scanned);
    // A pick goes on to the quantity, ready to type over; after a scan the
    // page has already put the cursor where the next scan goes.
    if (!scanned) _qtyFocus.requestFocus();
  }

  /// ↓ and ↑ move through the matches, Enter takes the one they are on, Esc
  /// closes them (and doesn't reach full screen).
  KeyEventResult _nameKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final matches = _matches;
    if (matches.isEmpty) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowDown) {
      setState(() => _highlight = (_highlight + 1) % matches.length);
    } else if (key == LogicalKeyboardKey.arrowUp) {
      setState(
        () => _highlight = _highlight <= 0
            ? matches.length - 1
            : _highlight - 1,
      );
    } else if (key == LogicalKeyboardKey.escape) {
      setState(() {
        _searching = false;
        _highlight = -1;
      });
    } else if ((key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.numpadEnter) &&
        _highlight >= 0 &&
        _highlight < matches.length) {
      if (event is KeyDownEvent) _pick(matches[_highlight], scanned: false);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  /// Enter in the name: a barcode or SKU (a scanner) adds its product;
  /// anything else is the item's own name, and the rate is next.
  void _nameSubmitted(String text) {
    final code = text.trim().toLowerCase();
    if (code.isNotEmpty) {
      for (final m in widget.catalog) {
        if (_sellableHasCode(m, code)) {
          _pick(m, scanned: true);
          return;
        }
      }
    }
    setState(() {
      _searching = false;
      _highlight = -1;
    });
    _rateFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final shop = widget.shop;
    final matches = _matches;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          // 22 like the header, less the boxes' own 8 of padding, so the
          // text lines up under Item and Rate.
          padding: const EdgeInsets.fromLTRB(14, 8, 22, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Focus(
                      onKeyEvent: _nameKey,
                      child: TextField(
                        controller: _name,
                        focusNode: _nameFocus,
                        style: _inter(14, weight: FontWeight.w500),
                        // Long enough for any item; a pasted essay would
                        // only stretch the line (and the PDF) for nothing.
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(200),
                        ],
                        decoration: _lineDecoration(
                          hint: 'Type an item, or search your products',
                        ),
                        onChanged: (text) {
                          setState(() {
                            _searching = true;
                            _highlight = -1;
                          });
                          widget.onChanged(item.copyWith(name: text));
                        },
                        // Enter moves the cursor itself (to the rate, or a
                        // line for the next scan).
                        onEditingComplete: () {},
                        onSubmitted: _nameSubmitted,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Row(
                        children: [
                          if (item.sku.isNotEmpty) ...[
                            Text(item.sku, style: _mono(11, color: _muted)),
                            Text('  ·  ', style: _inter(11, color: _muted)),
                          ],
                          _gstMenu(),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: _QuotationPageState._wQty,
                child: Center(child: _stepper()),
              ),
              // 8 wider than the header's Rate, and Amount 8 narrower, so the
              // figure inside the box ends where the heading does.
              SizedBox(
                width: _QuotationPageState._wRate + 8,
                child: TextField(
                  controller: _rateCtrl,
                  focusNode: _rateFocus,
                  textAlign: TextAlign.right,
                  style: _inter(13.5, color: _soft),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                  ],
                  decoration: _lineDecoration(hint: shop.money(0)),
                  onChanged: (text) => widget.onChanged(
                    item.copyWith(rate: double.tryParse(text.trim()) ?? 0),
                  ),
                  onEditingComplete: () {},
                  onSubmitted: (_) => widget.onNext(),
                ),
              ),
              SizedBox(
                width: _QuotationPageState._wAmount - 8,
                child: Text(
                  shop.money(item.amount),
                  textAlign: TextAlign.right,
                  style: _inter(13.5, weight: FontWeight.w700),
                ),
              ),
              SizedBox(
                width: _QuotationPageState._wDelete,
                child: Center(
                  child: IconButton(
                    tooltip: 'Remove',
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      size: 19,
                      color: _soft,
                    ),
                    onPressed: widget.onRemove,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (matches.isNotEmpty) _matchList(matches),
      ],
    );
  }

  /// The products matching the name, under the line. Part of the name's tap
  /// region, so clicking one doesn't first take the cursor out of the name
  /// (which would close the list before the click lands).
  Widget _matchList(List<(Product, ProductVariant?)> matches) =>
      TextFieldTapRegion(
        child: Container(
          margin: const EdgeInsets.fromLTRB(22, 0, 22, 12),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.border),
            boxShadow: const [
              BoxShadow(
                color: Color(0x14000000),
                blurRadius: 12,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var k = 0; k < matches.length; k++)
                _matchRow(matches[k], highlighted: k == _highlight),
            ],
          ),
        ),
      );

  Widget _matchRow(
    (Product, ProductVariant?) m, {
    required bool highlighted,
  }) {
    final (p, v) = m;
    final stock = v?.stock ?? p.stock;
    final sku = v != null && v.sku.isNotEmpty ? v.sku : p.sku;
    return Material(
      color: highlighted ? _strip : Colors.white,
      child: InkWell(
        onTap: () => _pick(m, scanned: false),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      v == null ? p.name : '${p.name} (${v.label})',
                      style: _inter(13, weight: FontWeight.w500),
                    ),
                    if (sku.isNotEmpty) Text(sku, style: _mono(10.5, color: _muted)),
                  ],
                ),
              ),
              Text(
                stock > 0 ? '$stock in stock' : 'Out of stock',
                style: _inter(11.5, color: _muted),
              ),
              const SizedBox(width: 16),
              SizedBox(
                width: 96,
                child: Text(
                  widget.shop.money(v?.price ?? p.price),
                  textAlign: TextAlign.right,
                  style: _inter(13, weight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The line's GST rate, changed from a short menu.
  Widget _gstMenu() {
    final rates = {..._rates, item.taxPercent}.toList()..sort();
    return PopupMenuButton<double>(
      tooltip: '${widget.shop.taxLabel} rate of this item',
      initialValue: item.taxPercent,
      position: PopupMenuPosition.under,
      color: Colors.white,
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      onSelected: (r) => widget.onChanged(item.copyWith(taxPercent: r)),
      itemBuilder: (_) => [
        for (final r in rates)
          PopupMenuItem<double>(
            value: r,
            height: 34,
            child: Text(
              '${_plain(r)}%',
              style: _inter(12.5, weight: FontWeight.w500),
            ),
          ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${widget.shop.taxLabel} ${_plain(item.taxPercent)}%',
              style: _inter(11.5, color: _muted),
            ),
            const Icon(
              Icons.arrow_drop_down_rounded,
              size: 16,
              color: _muted,
            ),
          ],
        ),
      ),
    );
  }

  Widget _stepper() {
    final q = item.quantity;
    Widget btn(IconData icon, VoidCallback? onTap) => InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Icon(
          icon,
          size: 15,
          color: onTap == null ? _line : AppColors.textDark,
        ),
      ),
    );
    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 3),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          btn(
            Icons.remove_rounded,
            q > 1 ? () => _setQty(max(1.0, q - 1)) : null,
          ),
          // Whole quantities, typed straight in as well.
          SizedBox(
            width: 40,
            child: TextField(
              controller: _qtyCtrl,
              focusNode: _qtyFocus,
              textAlign: TextAlign.center,
              style: _inter(13.5, weight: FontWeight.w600),
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(5),
              ],
              decoration: const InputDecoration(
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
              onChanged: (text) {
                final n = int.tryParse(text);
                if (n != null && n > 0) {
                  widget.onChanged(item.copyWith(quantity: n.toDouble()));
                }
              },
              onEditingComplete: () {},
              onSubmitted: (_) => _rateFocus.requestFocus(),
            ),
          ),
          btn(Icons.add_rounded, () => _setQty(q + 1)),
        ],
      ),
    );
  }
}

/// From products: search Inventory and add to the list. Stays open for
/// several picks; out-of-stock items can be quoted too.
class _ProductPicker extends StatefulWidget {
  const _ProductPicker({
    required this.products,
    required this.variantsByProduct,
    required this.money,
    required this.onPick,
  });

  final List<Product> products;
  final Map<String, List<ProductVariant>> variantsByProduct;
  final String Function(double) money;
  final void Function(Product product, ProductVariant? variant) onPick;

  @override
  State<_ProductPicker> createState() => _ProductPickerState();
}

class _ProductPickerState extends State<_ProductPicker> {
  final _search = TextEditingController();
  final Map<String, int> _added = {};

  /// The last code Enter found nothing for, said under the list.
  String? _missed;

  /// Everything that can be sold: a product, or each of its variants.
  late final List<(Product, ProductVariant?)> _all = _sellableList(
    widget.products,
    widget.variantsByProduct,
  );

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<(Product, ProductVariant?)> get _matches {
    final q = _search.text.trim().toLowerCase();
    if (q.isEmpty) return _all;
    return [
      for (final m in _all)
        if (_sellableMatches(m, q)) m,
    ];
  }

  void _pick((Product, ProductVariant?) m) {
    widget.onPick(m.$1, m.$2);
    final key = m.$2?.id ?? m.$1.id;
    setState(() => _added[key] = (_added[key] ?? 0) + 1);
  }

  /// Enter adds the barcode/SKU match (a scanner), else the first. A scan
  /// is matched the way the billing screen matches one.
  void _pickTyped(String raw) {
    final q = raw.trim().toLowerCase();
    if (q.isEmpty) return;
    (Product, ProductVariant?)? exact;
    for (final m in _all) {
      if (_sellableHasCode(m, q)) {
        exact = m;
        break;
      }
    }
    final hit = exact ?? (_matches.isEmpty ? null : _matches.first);
    if (hit == null) {
      // As the billing screen's scans: a scanned code is cleared so the
      // next scan starts clean (instead of adding on to it); a typed name
      // stays to fix.
      setState(() {
        _missed = raw.trim();
        if (_looksLikeCode(raw.trim())) _search.clear();
      });
      return;
    }
    _pick(hit);
    _search.clear();
    setState(() => _missed = null);
  }

  @override
  Widget build(BuildContext context) {
    final matches = _matches;
    final total = _added.values.fold<int>(0, (s, n) => s + n);
    return _dialogShell(
      context: context,
      title: 'From products',
      icon: Icons.inventory_2_outlined,
      width: 560,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 16, 22, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _search,
              autofocus: true,
              style: _inter(14),
              onChanged: (_) => setState(() => _missed = null),
              // Keeps the cursor in the box after Enter, so the next scan
              // lands here too instead of nowhere.
              onEditingComplete: () {},
              onSubmitted: _pickTyped,
              decoration: _boxDecoration(
                hint: 'Search by name, SKU or barcode',
              ).copyWith(
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
              ),
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 380),
              child: matches.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 30),
                      child: Center(
                        child: Text(
                          'No product matches',
                          style: _inter(13, color: _muted),
                        ),
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      itemCount: matches.length,
                      separatorBuilder: (_, _) =>
                          const Divider(height: 1, color: AppColors.border),
                      itemBuilder: (_, i) {
                        final (p, v) = matches[i];
                        final added = _added[v?.id ?? p.id] ?? 0;
                        final stock = v?.stock ?? p.stock;
                        final sku = v != null && v.sku.isNotEmpty ? v.sku : p.sku;
                        return InkWell(
                          onTap: () => _pick(matches[i]),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        v == null
                                            ? p.name
                                            : '${p.name} (${v.label})',
                                        style: _inter(
                                          13.5,
                                          weight: FontWeight.w500,
                                        ),
                                      ),
                                      if (sku.isNotEmpty)
                                        Text(
                                          sku,
                                          style: _mono(11, color: _muted),
                                        ),
                                    ],
                                  ),
                                ),
                                Text(
                                  stock > 0 ? '$stock in stock' : 'Out of stock',
                                  style: _inter(11.5, color: _muted),
                                ),
                                const SizedBox(width: 16),
                                SizedBox(
                                  width: 96,
                                  child: Text(
                                    widget.money(v?.price ?? p.price),
                                    textAlign: TextAlign.right,
                                    style: _inter(13, weight: FontWeight.w600),
                                  ),
                                ),
                                SizedBox(
                                  width: 44,
                                  child: added > 0
                                      ? Text(
                                          '+$added',
                                          textAlign: TextAlign.right,
                                          style: _inter(
                                            12.5,
                                            weight: FontWeight.w700,
                                            color: AppColors.success,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.add_circle_outline_rounded,
                                          size: 18,
                                          color: _muted,
                                        ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _missed != null
                        ? 'No product found for "$_missed"'
                        : total == 0
                        ? 'Click a product to add it'
                        : '$total added to the list',
                    overflow: TextOverflow.ellipsis,
                    style: _inter(
                      12.5,
                      color: _missed != null ? AppColors.error : _muted,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 22,
                      vertical: 14,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: Text(
                    'Done',
                    style: _inter(
                      13.5,
                      weight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Add customer: one of the shop's saved customers, by name or phone.
class _CustomerPicker extends StatefulWidget {
  const _CustomerPicker();

  @override
  State<_CustomerPicker> createState() => _CustomerPickerState();
}

class _CustomerPickerState extends State<_CustomerPicker> {
  final _search = TextEditingController();
  List<Customer>? _customers;

  @override
  void initState() {
    super.initState();
    LocalDbService.getCustomers().then((all) {
      if (!mounted) return;
      setState(
        () => _customers = all
          ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())),
      );
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _search.text.trim().toLowerCase();
    final all = _customers;
    final matches = all == null
        ? const <Customer>[]
        : [
            for (final c in all)
              if (q.isEmpty ||
                  c.name.toLowerCase().contains(q) ||
                  (c.phone ?? '').contains(q))
                c,
          ];
    return _dialogShell(
      context: context,
      title: 'Add customer',
      icon: Icons.person_add_alt_1_outlined,
      width: 480,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 16, 22, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _search,
              autofocus: true,
              style: _inter(14),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) {
                if (matches.isNotEmpty) Navigator.pop(context, matches.first);
              },
              decoration: _boxDecoration(
                hint: 'Search saved customers by name or phone',
              ).copyWith(
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
              ),
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 360),
              child: all == null
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 30),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : matches.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 30),
                      child: Center(
                        child: Text(
                          all.isEmpty
                              ? 'No saved customers yet. Type the customer in.'
                              : 'No customer matches',
                          style: _inter(13, color: _muted),
                        ),
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      itemCount: matches.length,
                      separatorBuilder: (_, _) =>
                          const Divider(height: 1, color: AppColors.border),
                      itemBuilder: (_, i) {
                        final c = matches[i];
                        return InkWell(
                          onTap: () => Navigator.pop(context, c),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        c.name,
                                        style: _inter(
                                          13.5,
                                          weight: FontWeight.w500,
                                        ),
                                      ),
                                      if ((c.address ?? '').isNotEmpty)
                                        Text(
                                          c.address!,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: _inter(11.5, color: _muted),
                                        ),
                                    ],
                                  ),
                                ),
                                Text(
                                  c.phone ?? '',
                                  style: _inter(12.5, color: _soft),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// DRAFTED QUOTATION and QUOTATION HISTORY on the bottom bar: the saved
/// drafts, or the printed quotations, to open again or delete.
Future<void> showQuotationList(
  BuildContext context, {
  required QuotationEditor editor,
  required bool drafts,
  required void Function(String message, {bool isError}) toast,
}) => showDialog<void>(
  context: context,
  builder: (_) =>
      _QuotationListDialog(editor: editor, drafts: drafts, toast: toast),
);

class _QuotationListDialog extends StatefulWidget {
  const _QuotationListDialog({
    required this.editor,
    required this.drafts,
    required this.toast,
  });

  final QuotationEditor editor;
  final bool drafts;
  final void Function(String message, {bool isError}) toast;

  @override
  State<_QuotationListDialog> createState() => _QuotationListDialogState();
}

class _QuotationListDialogState extends State<_QuotationListDialog> {
  final _search = TextEditingController();
  List<Quotation>? _rows;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final all = await LocalDbService.getQuotations();
    if (!mounted) return;
    setState(
      () => _rows = [
        for (final q in all)
          if (q.isDraft == widget.drafts) q,
      ],
    );
  }

  String _money(double v) =>
      widget.editor.shop?.money(v) ?? v.toStringAsFixed(2);

  Future<void> _open(Quotation q) async {
    final e = widget.editor;
    // Opening the one on screen again would also drop its unsaved edits.
    if (e.dirty && !e.isBlank) {
      final ok = await _confirm(
        context,
        title: 'Open ${q.number}?',
        body:
            'The quotation on screen has changes not saved as a draft. '
            'They will be lost.',
        action: 'Open',
      );
      if (!ok) return;
    }
    e.load(q);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _delete(Quotation q) async {
    final ok = await _confirm(
      context,
      title: 'Delete ${q.number}?',
      body:
          'It goes to the Recycle Bin (Settings → Data), where it can be '
          'restored.',
      action: 'Delete',
      danger: true,
    );
    if (!ok) return;
    await LocalDbService.softDeleteQuotation(q.id);
    ConnectivityService.instance.syncNow();
    final e = widget.editor;
    if (e.id == q.id && e.shop != null) await e.startNew(e.shop!);
    widget.toast('${q.number} deleted');
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final q = _search.text.trim().toLowerCase();
    final rows = _rows;
    final shown = rows == null
        ? const <Quotation>[]
        : [
            for (final r in rows)
              if (q.isEmpty ||
                  r.number.toLowerCase().contains(q) ||
                  (r.to['name'] ?? '').toLowerCase().contains(q) ||
                  (r.to['phone'] ?? '').contains(q))
                r,
          ];
    return _dialogShell(
      context: context,
      title: widget.drafts ? 'Drafted quotations' : 'Quotation history',
      icon: widget.drafts ? Icons.edit_note_rounded : Icons.history_rounded,
      width: 640,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 16, 22, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _search,
              autofocus: true,
              style: _inter(14),
              onChanged: (_) => setState(() {}),
              decoration: _boxDecoration(
                hint: 'Search by number, customer or phone',
              ).copyWith(
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
              ),
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 420),
              child: rows == null
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 30),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : shown.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 36),
                      child: Center(
                        child: Text(
                          rows.isEmpty
                              ? (widget.drafts
                                    ? 'No drafts yet. Press Draft on a '
                                          'quotation to keep it here.'
                                    : 'No printed quotations yet.')
                              : 'No quotation matches',
                          style: _inter(13, color: _muted),
                        ),
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      itemCount: shown.length,
                      separatorBuilder: (_, _) =>
                          const Divider(height: 1, color: AppColors.border),
                      itemBuilder: (_, i) {
                        final r = shown[i];
                        final open = widget.editor.id == r.id;
                        final name = (r.to['name'] ?? '').trim();
                        return InkWell(
                          onTap: () => _open(r),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(6, 10, 0, 10),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Text(
                                            r.number,
                                            style: _mono(
                                              12.5,
                                              weight: FontWeight.w700,
                                            ),
                                          ),
                                          if (open) ...[
                                            const SizedBox(width: 8),
                                            Text(
                                              'on screen',
                                              style: _inter(
                                                11,
                                                weight: FontWeight.w600,
                                                color: AppColors.accentBlue,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        name.isEmpty ? 'No customer' : name,
                                        style: _inter(12.5, color: _soft),
                                      ),
                                    ],
                                  ),
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      _money(r.total),
                                      style: _inter(
                                        13.5,
                                        weight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${r.items.length} item'
                                      '${r.items.length == 1 ? '' : 's'}'
                                      '  ·  ${_dmy(r.updatedAt)}',
                                      style: _inter(11.5, color: _muted),
                                    ),
                                  ],
                                ),
                                const SizedBox(width: 6),
                                IconButton(
                                  tooltip: 'Delete',
                                  icon: const Icon(
                                    Icons.delete_outline_rounded,
                                    size: 19,
                                    color: _soft,
                                  ),
                                  onPressed: () => _delete(r),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
