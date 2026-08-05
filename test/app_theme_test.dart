import 'package:flutter_test/flutter_test.dart';
import 'package:nipino_manabu/theme/app_theme.dart';

void main() {
  group('AppTheme.levelColor', () {
    test('maps each JLPT level to its dedicated color', () {
      expect(AppTheme.levelColor('N5'), AppColors.n5Color);
      expect(AppTheme.levelColor('N4'), AppColors.n4Color);
      expect(AppTheme.levelColor('N3'), AppColors.n3Color);
      expect(AppTheme.levelColor('N2'), AppColors.n2Color);
      expect(AppTheme.levelColor('N1'), AppColors.n1Color);
    });

    test('is case-insensitive', () {
      expect(AppTheme.levelColor('n5'), AppColors.n5Color);
      expect(AppTheme.levelColor('n1'), AppColors.n1Color);
    });

    test('falls back to brand red for unknown levels', () {
      expect(AppTheme.levelColor(''), AppColors.red);
      expect(AppTheme.levelColor('N9'), AppColors.red);
      expect(AppTheme.levelColor('unknown'), AppColors.red);
    });
  });
}
