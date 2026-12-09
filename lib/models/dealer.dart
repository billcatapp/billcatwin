class Dealer {
  final String id;
  final String name;
  final String phone;

  /// Dealer's GST number (15 characters), empty when not entered.
  final String gstin;

  /// Where the dealer is, empty when not entered.
  final String address;

  /// Dealer's email and state, empty when not entered (Add Dealer).
  final String email;
  final String state;
  final String notes;
  final String createdAt;

  const Dealer({
    required this.id,
    required this.name,
    this.phone = '',
    this.gstin = '',
    this.address = '',
    this.email = '',
    this.state = '',
    this.notes = '',
    this.createdAt = '',
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'phone': phone,
    'gstin': gstin,
    'address': address,
    'email': email,
    'state': state,
    'notes': notes,
    'created_at': createdAt,
  };

  static Dealer fromMap(Map<String, dynamic> m) => Dealer(
    id: m['id'] as String,
    name: m['name'] as String,
    phone: (m['phone'] as String?) ?? '',
    gstin: (m['gstin'] as String?) ?? '',
    address: (m['address'] as String?) ?? '',
    email: (m['email'] as String?) ?? '',
    state: (m['state'] as String?) ?? '',
    notes: (m['notes'] as String?) ?? '',
    createdAt: (m['created_at'] as String?) ?? '',
  );
}
