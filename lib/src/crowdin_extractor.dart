import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart' as intl;
import 'package:crowdin_sdk/src/common/message_parser.dart';

import 'common/gen_l10n_types.dart';
import 'common/localizations_utils.dart';

///finds message parameters
class Extractor {
  String? getText(
    String locale,
    AppResourceBundle arb,
    String key, [
    Map<String, dynamic> args = const {},
  ]) {
    final message = Message(arb, key, false);
    if (message.isPlural) {
      return _getPlural(locale, message, args);
    } else if (message.placeholders.isNotEmpty) {
      return findPlaceholders(locale, message, message.value, args);
    } else {
      return message.value;
    }
  }

  @visibleForTesting
  String? findPlaceholders(
    String locale,
    Message message,
    String? buffer, [
    Map<String, dynamic> args = const {},
  ]) {
    if (buffer == null) return null;
    final countPlaceholder =
        message.isPlural ? message.getCountPlaceholder() : null;
    var placeholders = message.placeholders;
    for (var i = 0; i < placeholders.length; i++) {
      final placeholder = placeholders.values.toList()[i];
      final value = args[placeholder.name];
      final optionals = {
        for (final op in placeholder.optionalParameters) op.name: op.value
      };
      String result;
      if (placeholder.isDate) {
        result = intl.DateFormat(placeholder.format, locale)
            .format(value as DateTime);
      } else if (placeholder.isNumber || placeholder == countPlaceholder) {
        result = _findNumberPlaceholder(
          optionals: optionals,
          locale: locale,
          placeholder: placeholder,
          placeholderValue: value,
        );
      } else if (placeholder.isSelect) {
        result = _findSelection(message, locale, value);
        return result;
      } else {
        result = value.toString();
      }
      buffer = buffer?.replaceAll('{${placeholder.name}}', result);
    }
    return buffer;
  }

  String _findSelection(Message message, String locale, String select) {
    final node =
        message.parsedMessages[LocaleInfo.fromString(locale)]?.children[0];

    final Node selectParts = node!.children[5];
    final Node selectedPart = selectParts.children.firstWhere(
        (element) => element.children[0].value == select,
        orElse: () => selectParts.children
            .firstWhere((element) => element.children[0].value == 'other'));
    final String selectedValue =
        selectedPart.children[2].children[0].value ?? 'other';
    return selectedValue;
  }

  String _findNumberPlaceholder({
    required Map<String, dynamic> optionals,
    required Placeholder placeholder,
    required dynamic placeholderValue,
    required String locale,
  }) {
    final name = optionals['name'] as String?;
    final symbol = optionals['symbol'] as String?;
    final decimalDigits = optionals['decimalDigits'] as int?;
    final customPattern = optionals['customPattern'] as String?;
    switch (placeholder.format) {
      case 'compact':
        return intl.NumberFormat.compact(locale: locale)
            .format(placeholderValue);
      case 'compactCurrency':
        return intl.NumberFormat.compactCurrency(
          locale: locale,
          name: name,
          symbol: symbol,
          decimalDigits: decimalDigits,
        ).format(placeholderValue);
      case 'compactSimpleCurrency':
        return intl.NumberFormat.compactSimpleCurrency(
          locale: locale,
          name: name,
          decimalDigits: decimalDigits,
        ).format(placeholderValue);
      case 'compactLong':
        return intl.NumberFormat.compactLong(locale: locale)
            .format(placeholderValue);
      case 'currency':
        return intl.NumberFormat.currency(
          locale: locale,
          name: name,
          symbol: symbol,
          decimalDigits: decimalDigits,
          customPattern: customPattern,
        ).format(placeholderValue);
      case 'decimalPattern':
        return intl.NumberFormat.decimalPattern().format(placeholderValue);
      case 'decimalPercentPattern':
        return intl.NumberFormat.decimalPercentPattern(
          locale: locale,
          decimalDigits: decimalDigits,
        ).format(placeholderValue);
      case 'percentPattern':
        return intl.NumberFormat.percentPattern().format(placeholderValue);
      case 'scientificPattern':
        return intl.NumberFormat.scientificPattern().format(placeholderValue);
      case 'simpleCurrency':
        return intl.NumberFormat.simpleCurrency(
          locale: locale,
          name: name,
          decimalDigits: decimalDigits,
        ).format(placeholderValue);
      default:
        return placeholderValue.toString();
    }
  }

  static const _pluralCases = {
    '0': 'zero',
    '1': 'one',
    '2': 'two',
    'zero': 'zero',
    'one': 'one',
    'two': 'two',
    'few': 'few',
    'many': 'many',
    'other': 'other',
  };

  String? _getPlural(
    String locale,
    Message message, [
    Map<String, dynamic> args = const {},
  ]) {
    final countName = message.getCountPlaceholder().name;
    final root = message.parsedMessages.values.firstOrNull;
    final plural = root?.children
        .where((node) =>
            node.type == ST.pluralExpr && node.children[1].value == countName)
        .firstOrNull;
    // Unparsable message or a plural nested in a select: null falls back to
    // the bundled translation.
    if (plural == null) return null;

    final value = message.value;
    final prefix = value.substring(0, plural.children.first.positionInMessage);
    final suffix = value.substring(plural.children.last.positionInMessage + 1);

    final branches = <String, String?>{};
    for (final part in plural.children[5].children) {
      final isExact = part.children[0].type == ST.equalSign;
      final pluralCase = _pluralCases[part.children[isExact ? 1 : 0].value];
      if (pluralCase == null) continue;

      final openBrace = part.children[isExact ? 2 : 1];
      final closeBrace = part.children.last;
      final body = value.substring(
          openBrace.positionInMessage + 1, closeBrace.positionInMessage);
      // The last part for a case wins, as in gen-l10n: a later part
      // overwrites an earlier one, e.g. `one{…}` after `=1{…}`.
      branches[pluralCase] =
          findPlaceholders(locale, message, '$prefix$body$suffix', args);
    }

    return intl.Intl.pluralLogic(
      args[countName] as num,
      locale: locale,
      zero: branches['zero'],
      one: branches['one'],
      two: branches['two'],
      few: branches['few'],
      many: branches['many'],
      other: branches['other']!,
    );
  }
}
