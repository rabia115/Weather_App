import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app/main.dart';

void main() {
  test('weather code mapping', () {
    expect(wc(0).$2, 'Saaf aasman');
    expect(wc(95).$2, 'Aandhi / bijli');
  });
}
