import 'package:crowdin_sdk/src/common/gen_l10n_types.dart';
import 'package:crowdin_sdk/src/crowdin_extractor.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_arb.dart';

void main() {
  group('Plural forms (CLDR keywords and exact matches)', () {
    Extractor extractor = Extractor();

    String? pluralText(String locale, String value, int count) {
      final arb = {
        '@@locale': locale,
        'key': value,
        '@key': {
          'placeholders': {
            'count': {'type': 'int'}
          }
        },
      };
      return extractor
          .getText(locale, AppResourceBundle(arb), 'key', {'count': count});
    }

    test('uses the "one" branch for count 1', () {
      const value =
          '{count, plural, one {{count} Bewertung} other {{count} Bewertungen}}';
      expect(pluralText('de', value, 1), '1 Bewertung');
      expect(pluralText('de', value, 2), '2 Bewertungen');
    });

    test('uses the "zero" branch for count 0', () {
      const value = '{count, plural, zero{nulle} one{viens} other{daudz}}';
      expect(pluralText('lv', value, 0), 'nulle');
      expect(pluralText('lv', value, 1), 'viens');
      expect(pluralText('lv', value, 5), 'daudz');
    });

    test('uses the "two" branch for count 2', () {
      const value = '{count, plural, one{ena} two{dve} few{tri} other{več}}';
      expect(pluralText('sl', value, 2), 'dve');
    });

    test('does not match "=1" inside "=10"', () {
      const value = '{count, plural, =10{ten} =1{exactly one} other{many}}';
      expect(pluralText('en', value, 1), 'exactly one');
    });

    test('lets the last part for a case win, as in gen-l10n', () {
      const value = '{count, plural, =1{1 x} one{{count} x} other{{count} xs}}';
      expect(pluralText('hr', value, 21), '21 x');
      expect(pluralText('hr', value, 1), '1 x');
      expect(pluralText('hr', value, 5), '5 xs');

      const reversed =
          '{count, plural, one{{count} x} =1{1 x} other{{count} xs}}';
      expect(pluralText('hr', reversed, 21), '1 x');
    });

    test('does not match a keyword inside another branch text', () {
      const value =
          '{count, plural, one{many thanks} few{kilka} many{wiele} other{inne}}';
      expect(pluralText('pl', value, 5), 'wiele');
    });

    test('keeps the text around the plural expression', () {
      const value =
          'Du hast {count, plural, one{eine Nachricht} other{{count} Nachrichten}} erhalten';
      expect(pluralText('de', value, 1), 'Du hast eine Nachricht erhalten');
      expect(pluralText('de', value, 3), 'Du hast 3 Nachrichten erhalten');
    });
  });

  group('findPlaceholders test', () {
    Extractor extractor = Extractor();

    test('should return correct placeholders for plurals', () {
      Message message = Message(AppResourceBundle(testArb), 'nThings', false);
      var result = extractor.findPlaceholders('en', message, message.value);
      expect(result, "{count,plural, =0{no nulls} other{null nulls}}");
    });

    test('get correct text for message with plural', () {
      var thing = "wombat";
      var result1 = extractor.getText('en', AppResourceBundle(testArb),
          'nThings', {'count': 0, 'thing': thing});
      expect(result1, "no wombats");
      var result2 = extractor.getText('en', AppResourceBundle(testArb),
          'nThings', {'count': 1, 'thing': thing});
      expect(result2, "1 wombats");
      var result3 = extractor.getText('en', AppResourceBundle(testArb),
          'nThings', {'count': 5, 'thing': thing});
      expect(result3, "5 wombats");
    });

    test('get correct text for message with variable and plural', () {
      var variable = "Some text";
      var thing = "wombat";
      var result1 = extractor.getText(
          'en',
          AppResourceBundle(testArb),
          'variable_nThings',
          {'count': 0, 'variable': variable, 'thing': thing});
      expect(result1, "Some text no wombats");
      var result2 = extractor.getText(
          'en',
          AppResourceBundle(testArb),
          'variable_nThings',
          {'count': 1, 'variable': variable, 'thing': thing});
      expect(result2, "Some text 1 wombats");
      var result3 = extractor.getText(
          'en',
          AppResourceBundle(testArb),
          'variable_nThings',
          {'count': 4, 'variable': variable, 'thing': thing});
      expect(result3, "Some text 4 wombats");
    });

    test('should return message.value for message without placeholders', () {
      Message message = Message(AppResourceBundle(testArb), 'example', false);
      var result = extractor.findPlaceholders('en', message, message.value);
      expect(result, message.value);
    });
  });

  group('findNumberPlaceholder test', () {
    Extractor extractor = Extractor();

    test('should return correct placeholders for plurals', () {
      Message message = Message(AppResourceBundle(testArb), 'nThings', false);
      var result = extractor.findPlaceholders('en', message, message.value);
      expect(result, "{count,plural, =0{no nulls} other{null nulls}}");
    });

    test('should return message.value for message without placeholders', () {
      Message message = Message(AppResourceBundle(testArb), 'example', false);
      var result = extractor.findPlaceholders('en', message, message.value);
      expect(result, message.value);
    });

    test('should return correct placeholders for number param', () {
      Message message = Message(AppResourceBundle(testArb), 'counter', true);
      var counterValue = 10;
      var result = extractor.findPlaceholders(
          'en', message, message.value, {'value': counterValue});
      expect(result, "Counter: $counterValue");
    });
  });

  group('CrowdinFormatter select tests', () {
    Extractor extractor = Extractor();
    Message message = Message(AppResourceBundle(testArb), 'select_test', false);

    test('should return proper values for selections', () {
      var result1 = extractor
          .findPlaceholders('en', message, message.value, {'choice': 'first'});
      expect(result1, 'First selection');

      var result2 = extractor
          .findPlaceholders('en', message, message.value, {'choice': 'second'});
      expect(result2, 'Second selection');
    });

    test('should return "other" value for not existing selection', () {
      var result = extractor.findPlaceholders(
          'en', message, message.value, {'choice': 'not existing choice'});
      expect(result, 'No selection chosen');
    });
  });

  group('Placeholders without metadata', () {
    Extractor extractor = Extractor();

    test('should infer and substitute simple placeholders without @metadata',
        () {
      var otaArb = {
        "@@locale": "en",
        "pageInfo": "Page {current} of {total}",
      };

      final result = extractor.getText(
        'en',
        AppResourceBundle(otaArb),
        'pageInfo',
        {'current': 3, 'total': 10},
      );

      expect(result, 'Page 3 of 10');
    });

    test('should handle multiple placeholders without metadata', () {
      var otaArb = {
        "@@locale": "en",
        "greeting": "Hello {userName}, you have {count} messages",
      };

      final result = extractor.getText(
        'en',
        AppResourceBundle(otaArb),
        'greeting',
        {'userName': 'John', 'count': 10},
      );

      expect(result, 'Hello John, you have 10 messages');
    });

    test('should handle mixed: some placeholders with metadata, some without',
        () {
      var mixedArb = {
        "@@locale": "en",
        "greeting": "Hello {userName}, you are {age} years old",
        "@greeting": {
          "placeholders": {
            "userName": {"type": "String"}
          }
        }
      };

      final result = extractor.getText(
        'en',
        AppResourceBundle(mixedArb),
        'greeting',
        {'userName': 'Alice', 'age': 25},
      );

      expect(result, 'Hello Alice, you are 25 years old');
    });

    test('should infer placeholders from select expressions without metadata',
        () {
      var selectArb = {
        "@@locale": "en",
        "gender": "{choice, select, male{He} female{She} other{They}}",
      };

      final bundle = AppResourceBundle(selectArb);
      final message = Message(bundle, 'gender', false);

      expect(message.placeholders.containsKey('choice'), true);
      expect(message.placeholders['choice']?.isSelect, true);

      final resultMale =
          extractor.getText('en', bundle, 'gender', {'choice': 'male'});
      expect(resultMale, 'He');
    });
  });
}
