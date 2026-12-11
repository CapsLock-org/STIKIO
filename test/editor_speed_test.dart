import 'package:flutter_test/flutter_test.dart';

import 'package:stikio/screens/editor_screen.dart';

void main() {
  test('formatSpeed : ×1 pour la vitesse réelle, virgule française', () {
    expect(formatSpeed(1), '×1');
    expect(formatSpeed(0.98), '×1');
    expect(formatSpeed(2), '×2');
    expect(formatSpeed(0.5), '×0,5');
    expect(formatSpeed(1.4142), '×1,4');
    expect(formatSpeed(0.7071), '×0,7');
  });
}
