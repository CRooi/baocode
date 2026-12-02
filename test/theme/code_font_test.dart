import 'package:baocode/ide/terminal/terminal_render_metrics.dart';
import 'package:baocode/ide/terminal/terminal_render_theme.dart';
import 'package:baocode/theme/app_theme.dart';
import 'package:baocode/theme/code_font.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() {
    CodeFont.families.value = CodeFont.defaultFamilies;
    CodeFont.size.value = CodeFont.defaultSize;
    CodeFont.ligatures.value = true;
    CodeFont.uiScale.value = CodeFont.defaultUiScale;
    CodeFont.terminalSize.value = null;
    CodeFont.terminalFamilies.value = null;
    CodeFont.uiWeight.value = CodeFont.defaultUiWeight;
  });

  test('the window\'s text weight: 300, 400 or 500, else the default; the '
      'theme draws body text at it', () {
    expect(CodeFont.parseUiWeight(null), 400);
    expect(CodeFont.parseUiWeight(300), 300);
    expect(CodeFont.parseUiWeight(500.0), 500);
    expect(CodeFont.parseUiWeight(700), 400);
    expect(CodeFont.parseUiWeight('300'), 400);
    expect(CodeFont.uiWeightSetting(400), isNull);
    expect(CodeFont.uiWeightSetting(300), 300);

    CodeFont.uiWeight.value = 300;
    final theme = buildAppTheme();
    final text = ThemeData.localize(
      theme,
      theme.typography.geometryThemeFor(ScriptCategory.englishLike),
    ).textTheme;
    expect(text.bodyMedium!.fontWeight, FontWeight.w300);
    expect(text.bodyMedium!.letterSpacing, 0);
    expect(text.titleMedium!.fontWeight, isNot(FontWeight.w300));
  });

  test('the terminal font follows the code font unless it names its own', () {
    expect(CodeFont.parseTerminalFamilies(null), isNull);
    expect(CodeFont.parseTerminalFamilies(' , '), isNull);
    expect(CodeFont.parseTerminalFamilies('Monaco, Menlo'), [
      'Monaco',
      'Menlo',
    ]);
    expect(CodeFont.terminalFamiliesSetting(null), isNull);
    expect(
      CodeFont.terminalFamiliesSetting(['Monaco', 'Menlo']),
      'Monaco, Menlo',
    );

    CodeFont.families.value = ['Iosevka'];
    expect(vscodeTerminalFontFamily(), startsWith('Iosevka, '));
    CodeFont.terminalFamilies.value = ['SF Mono', 'Menlo'];
    expect(vscodeTerminalFontFamily(), startsWith("'SF Mono', Menlo, "));
  });

  test('a family list: comma-separated or an array, quotes and blanks '
      'dropped; none left is the default', () {
    expect(CodeFont.parseFamilies(null), CodeFont.defaultFamilies);
    expect(CodeFont.parseFamilies(''), CodeFont.defaultFamilies);
    expect(CodeFont.parseFamilies(' , "" '), CodeFont.defaultFamilies);
    expect(CodeFont.parseFamilies('JetBrains Mono, Fira Code'), [
      'JetBrains Mono',
      'Fira Code',
    ]);
    expect(CodeFont.parseFamilies("'Iosevka', Consolas"), [
      'Iosevka',
      'Consolas',
    ]);
    expect(CodeFont.parseFamilies(['Iosevka', 3, 'Menlo']), [
      'Iosevka',
      'Menlo',
    ]);
  });

  test('the family setting is unwritten for the default', () {
    expect(CodeFont.familiesSetting(CodeFont.defaultFamilies), isNull);
    expect(CodeFont.familiesSetting(['Iosevka', 'Menlo']), 'Iosevka, Menlo');
  });

  test('a size: a number clamped to 8 to 32; unset is the default', () {
    expect(CodeFont.parseSize(null), CodeFont.defaultSize);
    expect(CodeFont.parseSize('big'), CodeFont.defaultSize);
    expect(CodeFont.parseSize(4), CodeFont.minSize);
    expect(CodeFont.parseSize(40), CodeFont.maxSize);
    expect(CodeFont.parseSize(16), 16);
    expect(CodeFont.sizeSetting(CodeFont.defaultSize), isNull);
    expect(CodeFont.sizeSetting(16), 16);
  });

  test('a size drawn at the editor\'s moves by the user\'s choice, and is '
      'the base at the default', () {
    expect(CodeFont.sized(13), CodeFont.defaultSize);
    CodeFont.size.value = 16;
    expect(CodeFont.sized(13), 16);
    expect(CodeFont.sized(12), 15);
    CodeFont.size.value = CodeFont.defaultSize;
    expect(CodeFont.sized(12), 12 + CodeFont.defaultSize - 13);
  });

  test('the code style: the family, its fallbacks and the size; ligatures '
      'come with it', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    CodeFont.families.value = ['Iosevka', 'Menlo'];
    CodeFont.size.value = 16;
    final style = AppFonts.codeStyle(13);
    expect(style.fontFamily, 'Iosevka');
    expect(style.fontFamilyFallback, ['Menlo']);
    expect(style.fontSize, 16);
    expect(style.fontFeatures, isNull);
    CodeFont.ligatures.value = false;
    expect(AppFonts.codeStyle(13).fontFeatures, isNotNull);
  });

  test(
    'Linux code and terminal share an explicit monospace fallback stack',
    () {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      const systemFamilies = [
        'DejaVu Sans Mono',
        'Liberation Mono',
        'Noto Sans Mono',
        'monospace',
      ];

      for (final configured in [
        CodeFont.defaultFamilies,
        ['Custom Font', 'Custom Fallback'],
      ]) {
        CodeFont.families.value = configured;
        final style = AppFonts.codeStyle(13);
        expect(style.fontFamily, configured.first);
        expect(style.fontFamilyFallback, [
          ...configured.skip(1),
          ...systemFamilies,
        ]);
        expect(
          AppFonts.uiCodeStyle(13).fontFamilyFallback,
          style.fontFamilyFallback,
        );
        expect(parseFontFamilies(vscodeTerminalFontFamily()), [
          ...configured,
          ...systemFamilies,
        ]);
        expect(CodeFont.families.value, configured);
      }
    },
  );

  test('ligatures are on unless settings.json says off, and off turns '
      'their features off', () {
    expect(CodeFont.parseLigatures(null), isTrue);
    expect(CodeFont.parseLigatures(false), isFalse);
    expect(CodeFont.ligaturesSetting(true), isNull);
    expect(CodeFont.ligaturesSetting(false), false);
    expect(CodeFont.features, isNull);
    CodeFont.ligatures.value = false;
    final features = CodeFont.features!.map((f) => f.feature).toList();
    expect(features, ['liga', 'calt']);
  });

  test('the window\'s text scale: a percentage from 90 to 150; the default is '
      'unwritten', () {
    expect(CodeFont.parseUiScale(null), CodeFont.defaultUiScale);
    expect(CodeFont.parseUiScale(89), CodeFont.defaultUiScale);
    expect(CodeFont.parseUiScale(151), CodeFont.defaultUiScale);
    expect(CodeFont.parseUiScale(111), 111);
    expect(CodeFont.parseUiScale(125), 125);
    expect(CodeFont.uiScaleSetting(CodeFont.defaultUiScale), isNull);
    expect(CodeFont.uiScaleSetting(125), 125);
  });

  test('the terminal\'s size: unset follows the window\'s text, a number is '
      'clamped to 8 to 32', () {
    expect(CodeFont.parseTerminalSize(null), isNull);
    expect(CodeFont.parseTerminalSize('big'), isNull);
    expect(CodeFont.parseTerminalSize(4), CodeFont.minSize);
    expect(CodeFont.parseTerminalSize(15), 15);
    expect(CodeFont.terminalSizeSetting(null), isNull);
    expect(CodeFont.terminalSizeSetting(15), 15);
  });

  test('the terminal draws at the window\'s text size unless its own is set, '
      'which the window\'s scale does not move', () {
    const window = TextScaler.linear(1.5);
    const system = TextScaler.linear(1.25);
    final follows = vscodeTerminalFontSize(window, system);
    expect(follows, window.scale(CodeFont.uiSized(terminalBaseFontSize)));
    CodeFont.terminalSize.value = 16;
    expect(vscodeTerminalFontSize(window, system), 20);
    expect(vscodeTerminalFontSize(), 16);
  });

  test('follow sets the notifiers now, and again as settings.json changes', () {
    final settings = ValueNotifier<int>(0);
    final values = <String, Object?>{};
    CodeFont.follow(settings, (key) => values[key]);
    expect(CodeFont.families.value, CodeFont.defaultFamilies);
    expect(CodeFont.size.value, CodeFont.defaultSize);

    values[CodeFont.familySettingKey] = 'Iosevka';
    values[CodeFont.sizeSettingKey] = 18;
    values[CodeFont.ligaturesSettingKey] = false;
    values[CodeFont.uiScaleSettingKey] = 150;
    values[CodeFont.terminalSizeSettingKey] = 15;
    values[CodeFont.terminalFamilySettingKey] = 'Monaco';
    settings.value++;
    expect(CodeFont.terminalFamilies.value, ['Monaco']);
    expect(CodeFont.families.value, ['Iosevka']);
    expect(CodeFont.size.value, 18);
    expect(CodeFont.ligatures.value, isFalse);
    expect(CodeFont.uiScale.value, 150);
    expect(CodeFont.terminalSize.value, 15);
    settings.dispose();
  });
}
