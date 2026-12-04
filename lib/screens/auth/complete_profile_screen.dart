import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../services/connectivity_service.dart';
import '../../services/local_db_service.dart';
import '../../widgets/auth_ui.dart';
import '../billing/billing_screen.dart';

class CompleteProfileScreen extends StatefulWidget {
  const CompleteProfileScreen({super.key});
  @override
  State<CompleteProfileScreen> createState() => _CompleteProfileScreenState();
}

class _CompleteProfileScreenState extends State<CompleteProfileScreen> {
  final _formKey    = GlobalKey<FormState>();
  final _bizCtrl    = TextEditingController();
  final _ownerCtrl  = TextEditingController();
  final _phoneCtrl  = TextEditingController();
  final _addrCtrl   = TextEditingController();
  final _postalCtrl = TextEditingController();
  final _gstinCtrl  = TextEditingController();
  final _referralCtrl = TextEditingController();

  String  _country     = 'India';
  String  _countryCode = '+91';
  String  _countryFlag = '🇮🇳';
  String  _currency    = 'INR';
  String  _category    = 'Retail & General Store';
  String? _state;
  String? _logoPath;
  bool    _isLoading   = false;

  static const _codes = [
    (flag:'🇮🇳', code:'+91',  name:'India'),
    (flag:'🇺🇸', code:'+1',   name:'United States'),
    (flag:'🇬🇧', code:'+44',  name:'United Kingdom'),
    (flag:'🇦🇪', code:'+971', name:'UAE'),
    (flag:'🇸🇬', code:'+65',  name:'Singapore'),
    (flag:'🇦🇺', code:'+61',  name:'Australia'),
    (flag:'🇨🇦', code:'+1',   name:'Canada'),
    (flag:'🇩🇪', code:'+49',  name:'Germany'),
    (flag:'🇫🇷', code:'+33',  name:'France'),
    (flag:'🇯🇵', code:'+81',  name:'Japan'),
    (flag:'🇧🇷', code:'+55',  name:'Brazil'),
    (flag:'🇵🇰', code:'+92',  name:'Pakistan'),
    (flag:'🇧🇩', code:'+880', name:'Bangladesh'),
    (flag:'🇸🇦', code:'+966', name:'Saudi Arabia'),
    (flag:'🇲🇾', code:'+60',  name:'Malaysia'),
  ];

  static const _countryList = [
    'India','United States','United Kingdom','UAE','Singapore',
    'Australia','Canada','Germany','France','Japan','Brazil',
    'Pakistan','Bangladesh','Saudi Arabia','Malaysia',
  ];

  static const _currencies = [
    (sym:'₹',   code:'INR', name:'Indian Rupee'),
    (sym:'\$',  code:'USD', name:'US Dollar'),
    (sym:'€',   code:'EUR', name:'Euro'),
    (sym:'£',   code:'GBP', name:'British Pound'),
    (sym:'د.إ', code:'AED', name:'UAE Dirham'),
    (sym:'S\$', code:'SGD', name:'Singapore Dollar'),
    (sym:'A\$', code:'AUD', name:'Australian Dollar'),
    (sym:'C\$', code:'CAD', name:'Canadian Dollar'),
    (sym:'¥',   code:'JPY', name:'Japanese Yen'),
    (sym:'R\$', code:'BRL', name:'Brazilian Real'),
  ];

  static const _businessCategories = [
    'Retail & General Store', 'Grocery & Kirana', 'Supermarket',
    'Pharmacy & Medical', 'Electronics & Mobile', 'Clothing & Textile',
    'Footwear', 'Hardware & Electrical', 'Restaurant & Café',
    'Bakery & Sweets', 'Jewellery', 'Stationery & Books',
    'Cosmetics & Beauty', 'Furniture & Home', 'Wholesale & Distribution',
    'Other',
  ];

  /// Indian states and union territories, A to Z, with their 2-digit GST
  /// state code: named exactly as the Settings profile saves them, and
  /// shown as Settings shows them, e.g. 'Maharashtra (27)'.
  static const _stateCodes = {
    'Andaman and Nicobar Islands': '35', 'Andhra Pradesh': '37',
    'Arunachal Pradesh': '12', 'Assam': '18', 'Bihar': '10',
    'Chandigarh': '04', 'Chhattisgarh': '22',
    'Dadra and Nagar Haveli and Daman and Diu': '26', 'Delhi': '07',
    'Goa': '30', 'Gujarat': '24', 'Haryana': '06', 'Himachal Pradesh': '02',
    'Jammu and Kashmir': '01', 'Jharkhand': '20', 'Karnataka': '29',
    'Kerala': '32', 'Ladakh': '38', 'Lakshadweep': '31',
    'Madhya Pradesh': '23', 'Maharashtra': '27', 'Manipur': '14',
    'Meghalaya': '17', 'Mizoram': '15', 'Nagaland': '13', 'Odisha': '21',
    'Puducherry': '34', 'Punjab': '03', 'Rajasthan': '08', 'Sikkim': '11',
    'Tamil Nadu': '33', 'Telangana': '36', 'Tripura': '16',
    'Uttar Pradesh': '09', 'Uttarakhand': '05', 'West Bengal': '19',
  };

  @override
  void initState() {
    super.initState();
    _markSetupPending();
  }

  /// Until Next goes through, this account's Setup counts as unfinished,
  /// and main.dart opens Setup again on the next start instead of Billing:
  /// closing BillCat part-way through must not leave the profile empty.
  Future<void> _markSetupPending() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;
    try {
      await LocalDbService.initForUser(userId);
      await LocalDbService.saveSettings({'setup_pending': '1'});
    } catch (_) {}
  }

  @override
  void dispose() {
    for (final c in [_bizCtrl,_ownerCtrl,_phoneCtrl,_addrCtrl,_postalCtrl,_gstinCtrl,_referralCtrl]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickLogo() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.image);
    if (r?.files.single.path != null) {
      setState(() => _logoPath = r!.files.single.path);
    }
  }

  void _next() async {
    final invalid = _formKey.currentState!.validateGranularly();
    if (invalid.isNotEmpty) {
      // Next sits at the foot of a long page: bring the first problem — the
      // 'Required' under Business name, or what's wrong with the GSTIN —
      // into view.
      Scrollable.ensureVisible(
        invalid.first.context,
        alignment: 0.5,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
      return;
    }
    setState(() => _isLoading = true);
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    final userId = user?.id;

    // 1. This PC first, so whatever happens online the shop opens with its
    //    own name, address, phone, State, GSTIN and currency — and Settings
    //    → Profile shows them (they sync to the cloud from here).
    if (userId != null) {
      try {
        await LocalDbService.initForUser(userId);
        final current = await LocalDbService.getSettings();
        final curr = _currencies.firstWhere((c) => c.code == _currency);
        final addressParts = [
          _addrCtrl.text.trim(),
        ].where((s) => s.isNotEmpty).join(', ');
        final postal = _postalCtrl.text.trim();
        final fullAddress =
            postal.isEmpty ? addressParts : '$addressParts - $postal';
        final signInEmail = (user?.email ?? '').trim();
        await LocalDbService.saveSettings({
          if (_bizCtrl.text.trim().isNotEmpty)
            'store_name': _bizCtrl.text.trim(),
          if (fullAddress.isNotEmpty) 'store_address': fullAddress,
          if (_phoneCtrl.text.trim().isNotEmpty)
            'store_phone': '$_countryCode ${_phoneCtrl.text.trim()}',
          if (_state != null && _state!.isNotEmpty)
            'store_state': _state!,
          if (_gstinCtrl.text.trim().isNotEmpty)
            'store_gstin': _gstinCtrl.text.trim().toUpperCase(),
          // The business email starts as the sign-in email (Setup has no
          // email field); Settings → Profile can change it.
          if (signInEmail.isNotEmpty &&
              (current['store_email'] ?? '').trim().isEmpty)
            'store_email': signInEmail,
          'currency_code': curr.code,
          'currency_symbol': curr.sym,
        });
      } catch (_) {}
    }

    // 2. The logo. A failed upload just leaves it out, as before.
    String? logoUrl;
    if (_logoPath != null && userId != null) {
      try {
        final bytes = await File(_logoPath!).readAsBytes();
        final ext   = _logoPath!.split('.').last.toLowerCase();
        await client.storage.from('logos').uploadBinary(
          '$userId.$ext', bytes,
          fileOptions: const FileOptions(upsert: true),
        );
        logoUrl = client.storage.from('logos').getPublicUrl('$userId.$ext');
        await LocalDbService.saveSettings({'logo_url': logoUrl});
      } catch (_) {}
    }

    // 3. The account's own details (owner name, nationality, pincode, …),
    //    which Settings → Profile reads from the account.
    try {
      await client.auth.updateUser(UserAttributes(data: {
        'business_name': _bizCtrl.text.trim(),
        'owner_name':    _ownerCtrl.text.trim(),
        'phone':         '$_countryCode ${_phoneCtrl.text.trim()}',
        'address':       _addrCtrl.text.trim(),
        'country':       _country,
        'postal_code':   _postalCtrl.text.trim(),
        'currency':      _currency,
        'business_category': _category,
        'state':         _state ?? '',
        'gstin':         _gstinCtrl.text.trim().toUpperCase(),
        'referral_code': _referralCtrl.text.trim().toUpperCase(),
        if (logoUrl != null) 'logo_url': logoUrl,
      }));
    } catch (e) {
      final reason = e is AuthException ? e.message : '$e';
      // Offline: stay, so Next can try again once the internet is back —
      // moving on would lose these details. Anything else carries on as
      // before; this PC already has the shop's details.
      if (authErrorText(reason) != reason) {
        if (!mounted) return;
        setState(() => _isLoading = false);
        showAuthBanner(
          context,
          "No internet connection. Your details are saved on this PC — "
          "press Next again once you're online.",
        );
        return;
      }
    }

    // 4. Finished: Setup won't open again on the next start.
    if (userId != null) {
      try {
        await LocalDbService.saveSettings({'setup_pending': '0'});
      } catch (_) {}
      ConnectivityService.instance.syncNow();
    }

    if (!mounted) return;
    Navigator.pushAndRemoveUntil(context,
        MaterialPageRoute(builder: (_) => const BillingScreen()), (_) => false);
  }

  void _pickCode() async {
    final i = await showDialog<int>(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: SizedBox(width: 320, child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20,20,20,12),
            child: Text('Country Code', style: GoogleFonts.inter(
                fontSize: 15, fontWeight: FontWeight.w700, color: AuthPalette.ink)),
          ),
          const Divider(height: 1, color: AuthPalette.line),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 340),
            child: ListView.builder(
              shrinkWrap: true, itemCount: _codes.length,
              itemBuilder: (_, i) {
                final c = _codes[i];
                final sel = _countryCode == c.code && _countryFlag == c.flag;
                return ListTile(
                  dense: true,
                  hoverColor: AuthPalette.field,
                  leading: Text(c.flag, style: const TextStyle(fontSize: 20)),
                  title: Text('${c.name}  ${c.code}',
                      style: GoogleFonts.inter(fontSize: 13,
                          fontWeight: sel ? FontWeight.w600 : FontWeight.w400,
                          color: sel ? AuthPalette.greenDark : AuthPalette.ink)),
                  trailing: sel ? Container(width: 8, height: 8,
                      decoration: const BoxDecoration(color: AuthPalette.green, shape: BoxShape.circle)) : null,
                  onTap: () => Navigator.pop(context, i),
                );
              },
            ),
          ),
          const SizedBox(height: 10),
        ])),
      ),
    );
    if (i != null) setState(() {
      _countryCode = _codes[i].code;
      _countryFlag = _codes[i].flag;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: AuthSplitLayout(
        brandFlex: 1,
        formFlex: 2,
        // Arriving from the code screen, its panels morph into these.
        swap: true,
        brand: const AuthBrandPanel(
          step: 2,
          line1: 'One last',
          line2: 'step.',
          headlineSize: 48,
          footer: AuthSecureNote(),
        ),
        form: AuthGradientPanel(
          alignment: Alignment.topCenter,
          padding: const EdgeInsets.fromLTRB(44, 36, 44, 36),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Setup your business profile',
                    style: AuthText.title.copyWith(fontSize: 34),
                  ),
                  const SizedBox(height: 20),
                  _profileCard(),
                  const SizedBox(height: 18),
                  _locationCard(),
                  const SizedBox(height: 18),
                  _currencyCard(),
                  const SizedBox(height: 18),
                  _nextCard(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── Cards ────────────────────────────────────────────────────────────────────

  /// The logo beside the business and owner names, then the category.
  Widget _profileCard() => AuthSectionCard(
    icon: Icons.storefront_outlined,
    title: 'Business Profile',
    child: Row(
      children: [
        _logoPicker(),
        const SizedBox(width: 24),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _field(
                      'Business name',
                      _bizCtrl,
                      hint: 'BillCat Store',
                      validator: (v) => v!.trim().isEmpty ? 'Required' : null,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: _field('Owner name', _ownerCtrl, hint: 'Good Name'),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              _labelled(
                'Business category',
                AuthSelect(
                  value: _category,
                  options: [for (final c in _businessCategories) (c, c)],
                  onChanged: (v) => setState(() => _category = v),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  /// Phone number and street address, then country and postal code.
  Widget _locationCard() => AuthSectionCard(
    icon: Icons.location_on_outlined,
    title: 'Location',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _labelled(
                'Phone number',
                Row(
                  children: [
                    _codeBox(),
                    const SizedBox(width: 12),
                    Expanded(
                      child: AuthTextField(
                        controller: _phoneCtrl,
                        hint: '98765 00000',
                        keyboardType: TextInputType.phone,
                        // Enter moves on to the next field.
                        textInputAction: TextInputAction.next,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(12),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _field(
                'Street address',
                _addrCtrl,
                hint: '123 Market Road, Suite 400',
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _labelled(
                'Country',
                AuthSelect(
                  value: _country,
                  options: [for (final c in _countryList) (c, c)],
                  onChanged: (v) => setState(() => _country = v),
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _field(
                'Postal code',
                _postalCtrl,
                hint: '400001',
                formatters: [FilteringTextInputFormatter.digitsOnly],
              ),
            ),
          ],
        ),
      ],
    ),
  );

  /// Default currency, state and GSTIN side by side.
  Widget _currencyCard() => AuthSectionCard(
    icon: Icons.currency_exchange_rounded,
    title: 'Currency',
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _labelled(
            'Default currency',
            AuthSelect(
              value: _currency,
              options: [
                for (final c in _currencies)
                  (c.code, '${c.code} (${c.sym}) — ${c.name}'),
              ],
              onChanged: (v) => setState(() => _currency = v),
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: _labelled(
            'State',
            // Typing a state's first letter jumps to it.
            AuthSelect(
              value: _state ?? '',
              hint: 'Select state',
              options: [
                for (final s in _stateCodes.entries) (s.key, '${s.key} (${s.value})'),
              ],
              onChanged: (v) => setState(() => _state = v),
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: _field(
            'GSTIN (optional)',
            _gstinCtrl,
            hint: '27AABCU9603R1ZM',
            // State code, PAN and check character, and that it is from the
            // State beside it.
            validator: (v) => gstinProblem(v ?? '', state: _state ?? ''),
            formatters: [
              FilteringTextInputFormatter.allow(RegExp('[0-9A-Za-z]')),
              LengthLimitingTextInputFormatter(15),
            ],
            capitalization: TextCapitalization.characters,
          ),
        ),
      ],
    ),
  );

  /// The optional referral code, with Next at its bottom right.
  Widget _nextCard() => AuthSectionCard(
    padding: const EdgeInsets.fromLTRB(26, 22, 26, 22),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: _field(
            'Referral code (optional)',
            _referralCtrl,
            hint: 'BILLCAT50',
            capitalization: TextCapitalization.characters,
          ),
        ),
        const SizedBox(width: 18),
        AuthPrimaryButton(
          label: 'Next',
          width: 150,
          onPressed: _isLoading ? null : _next,
          loading: _isLoading,
        ),
      ],
    ),
  );

  // ── Helpers ──────────────────────────────────────────────────────────────────

  /// The round logo picker: the picked image, or a storefront until one is
  /// chosen, with a camera badge. Tapping it opens [_pickLogo].
  Widget _logoPicker() => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: _pickLogo,
          child: Stack(
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AuthPalette.field,
                  border: Border.all(color: AuthPalette.fieldBorder, width: 2),
                  image: _logoPath != null
                      ? DecorationImage(
                          image: FileImage(File(_logoPath!)),
                          fit: BoxFit.cover,
                        )
                      : null,
                ),
                child: _logoPath == null
                    ? const Icon(
                        Icons.storefront_outlined,
                        size: 38,
                        color: AuthPalette.greenDark,
                      )
                    : null,
              ),
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AuthPalette.fieldBorder,
                      width: 1.2,
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x1F1B1F17),
                        blurRadius: 8,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.camera_alt_rounded,
                    size: 16,
                    color: AuthPalette.ink,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 10),
      Text('LOGO', style: AuthText.label),
    ],
  );

  /// The country-code picker beside the phone number, in a box shaped like
  /// the fields: the flag's letters and the code. Tapping it opens
  /// [_pickCode].
  Widget _codeBox() => MouseRegion(
    cursor: SystemMouseCursors.click,
    child: GestureDetector(
      onTap: _pickCode,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 112,
        // Padded like AuthDropdown, so it stands as tall as the fields.
        child: InputDecorator(
          decoration: authInputDecoration().copyWith(
            contentPadding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '$_countryLetters  $_countryCode',
                  style: AuthText.input,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.fade,
                ),
              ),
              const Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 18,
                color: AuthPalette.ink,
              ),
            ],
          ),
        ),
      ),
    ),
  );

  /// The letters [_countryFlag] spells, e.g. 'IN': each regional-indicator
  /// symbol of the flag emoji maps to 'A'..'Z'.
  String get _countryLetters => String.fromCharCodes([
    for (final r in _countryFlag.runes)
      if (r >= 0x1F1E6 && r <= 0x1F1FF) 0x41 + r - 0x1F1E6,
  ]);

  /// [field] under its label.
  Widget _labelled(String label, Widget field) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [AuthLabel(label), field],
  );

  Widget _field(
    String label,
    TextEditingController ctrl, {
    String hint = '',
    String? Function(String?)? validator,
    List<TextInputFormatter>? formatters,
    TextCapitalization capitalization = TextCapitalization.none,
  }) => _labelled(
    label,
    AuthTextField(
      controller: ctrl,
      hint: hint,
      validator: validator,
      inputFormatters: formatters,
      textCapitalization: capitalization,
      // Enter moves on to the next field (the last one, to Next).
      textInputAction: TextInputAction.next,
    ),
  );
}
