enum PhoneNumberLabel {
  mobile,
  home,
  work,
  other,
}

class ContactPhoneNumber {
  const ContactPhoneNumber({
    required this.id,
    required this.contactId,
    required this.value,
    required this.normalizedValue,
    this.label = PhoneNumberLabel.mobile,
    this.isPrimary = false,
  }) : assert(id != ''),
       assert(contactId != ''),
       assert(value != ''),
       assert(normalizedValue != '');

  /// Stable identifier independent from the phone number value.
  final String id;
  final String contactId;
  final String value;
  final String normalizedValue;
  final PhoneNumberLabel label;
  final bool isPrimary;
}
