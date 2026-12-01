import 'package:flutter_test/flutter_test.dart';
import 'package:many_hands/ui.dart';

void main() {
  test('phone numbers are formatted the way the database rules expect', () {
    expect(formatPhone('5551234567'), '(555) 123-4567');
    expect(validPhone(formatPhone('1-555-123-4567')), isTrue);
    expect(validPhone('555-0101'), isFalse);
  });

  test('initials', () {
    expect(initials("Liam O'Connor"), 'LO');
    expect(initials('Cher'), 'C');
  });
}
