import 'dart:math' as math;

import '../models/app_models.dart';

class CalculatorEvalResult {
  const CalculatorEvalResult({this.value, this.error});

  final double? value;
  final String? error;

  bool get isOk => value != null && error == null;
}

/// Safe custom recursive-descent math parser (zero dynamic eval).
/// Supports basic arithmetic, parentheses, DEG/RAD trig & inverse trig,
/// log10/ln, sqrt, powers, factorial, and constants pi/e (#68, #69).
class SafeCalculatorEngine {
  const SafeCalculatorEngine._();

  static CalculatorEvalResult evaluate(
    String expression, {
    bool degrees = true,
  }) {
    final cleaned = expression.trim().replaceAll('×', '*').replaceAll('÷', '/');
    if (cleaned.isEmpty) {
      return const CalculatorEvalResult(error: 'Enter an expression');
    }

    try {
      final tokens = _tokenize(cleaned);
      if (tokens.isEmpty) {
        return const CalculatorEvalResult(error: 'Enter an expression');
      }
      final parser = _Parser(tokens, degrees: degrees);
      final val = parser.parseExpression();
      if (!parser.isAtEnd) {
        return const CalculatorEvalResult(error: 'Unexpected trailing syntax');
      }
      if (val.isNaN || val.isInfinite) {
        return const CalculatorEvalResult(
          error: 'Math domain or overflow error',
        );
      }
      return CalculatorEvalResult(value: val);
    } on FormatException catch (e) {
      return CalculatorEvalResult(error: e.message);
    } catch (_) {
      return const CalculatorEvalResult(error: 'Invalid expression');
    }
  }

  /// Splits top-level additive terms like "120 + 45.50 + 30" into exact Money
  /// drafts for Split & Save (#76). Returns null if non-additive or invalid.
  static List<Money>? splitAdditiveCentavos(
    String expression, {
    bool degrees = true,
  }) {
    final trimmed = expression.trim();
    if (trimmed.isEmpty) return null;
    int depth = 0;
    final parts = <String>[];
    int start = 0;
    for (int i = 0; i < trimmed.length; i++) {
      final ch = trimmed[i];
      if (ch == '(') depth++;
      if (ch == ')') depth--;
      if (ch == '+' && depth == 0) {
        parts.add(trimmed.substring(start, i));
        start = i + 1;
      }
    }
    parts.add(trimmed.substring(start));
    if (parts.length < 2) return null;

    final result = <Money>[];
    for (final p in parts) {
      final eval = evaluate(p, degrees: degrees);
      if (!eval.isOk || eval.value! <= 0) return null;
      final cents = (eval.value! * 100).round();
      if (cents <= 0 || cents > Money.maxCentavos) return null;
      result.add(Money(cents));
    }
    return result;
  }

  static List<String> _tokenize(String input) {
    final tokens = <String>[];
    int i = 0;
    while (i < input.length) {
      final ch = input[i];
      if (ch.trim().isEmpty) {
        i++;
        continue;
      }
      if ('+-*/^()!'.contains(ch)) {
        tokens.add(ch);
        i++;
        continue;
      }
      if (_isDigit(ch) || ch == '.') {
        int start = i;
        int dots = 0;
        while (i < input.length && (_isDigit(input[i]) || input[i] == '.')) {
          if (input[i] == '.') dots++;
          if (dots > 1) throw const FormatException('Invalid number format');
          i++;
        }
        final numStr = input.substring(start, i);
        if (numStr == '.') throw const FormatException('Incomplete decimal');
        tokens.add(numStr);
        continue;
      }
      if (_isAlpha(ch)) {
        int start = i;
        while (i < input.length && (_isAlpha(input[i]) || _isDigit(input[i]))) {
          i++;
        }
        tokens.add(input.substring(start, i).toLowerCase());
        continue;
      }
      throw FormatException('Unsupported character: $ch');
    }
    return tokens;
  }

  static bool _isDigit(String c) =>
      c.codeUnitAt(0) >= 48 && c.codeUnitAt(0) <= 57;
  static bool _isAlpha(String c) {
    final u = c.codeUnitAt(0);
    return (u >= 65 && u <= 90) || (u >= 97 && u <= 122);
  }
}

class _Parser {
  _Parser(this.tokens, {required this.degrees});

  final List<String> tokens;
  final bool degrees;
  int pos = 0;

  bool get isAtEnd => pos >= tokens.length;
  String get current => tokens[pos];

  double parseExpression() {
    var left = parseTerm();
    while (!isAtEnd && (current == '+' || current == '-')) {
      final op = tokens[pos++];
      final right = parseTerm();
      left = op == '+' ? left + right : left - right;
    }
    return left;
  }

  double parseTerm() {
    var left = parsePower();
    while (!isAtEnd && (current == '*' || current == '/')) {
      final op = tokens[pos++];
      final right = parsePower();
      if (op == '/') {
        if (right == 0) throw const FormatException('Cannot divide by zero');
        left = left / right;
      } else {
        left = left * right;
      }
    }
    return left;
  }

  double parsePower() {
    final base = parseUnary();
    if (!isAtEnd && current == '^') {
      pos++;
      final exp = parsePower();
      final res = math.pow(base, exp).toDouble();
      if (res.isNaN || res.isInfinite) {
        throw const FormatException('Power overflow or invalid domain');
      }
      return res;
    }
    return base;
  }

  double parseUnary() {
    if (!isAtEnd && current == '-') {
      pos++;
      return -parseUnary();
    }
    if (!isAtEnd && current == '+') {
      pos++;
      return parseUnary();
    }
    return parsePostfix();
  }

  double parsePostfix() {
    var val = parsePrimary();
    while (!isAtEnd && current == '!') {
      pos++;
      if (val < 0 || val != val.truncateToDouble() || val > 170) {
        throw const FormatException('Factorial requires integer 0..170');
      }
      double acc = 1;
      for (int k = 2; k <= val.toInt(); k++) {
        acc *= k;
      }
      val = acc;
    }
    return val;
  }

  double parsePrimary() {
    if (isAtEnd) throw const FormatException('Incomplete expression');
    final tok = tokens[pos++];

    if (tok == '(') {
      final val = parseExpression();
      if (isAtEnd || tokens[pos] != ')') {
        throw const FormatException('Missing closing parenthesis');
      }
      pos++;
      return val;
    }

    final numVal = double.tryParse(tok);
    if (numVal != null) return numVal;

    if (tok == 'pi') return math.pi;
    if (tok == 'e') return math.e;

    // Function call: fn(expr)
    if (isAtEnd || tokens[pos] != '(') {
      throw FormatException('Expected "(" after $tok');
    }
    pos++; // consume '('
    final arg = parseExpression();
    if (isAtEnd || tokens[pos] != ')') {
      throw const FormatException('Missing closing parenthesis');
    }
    pos++; // consume ')'

    final rad = degrees ? arg * math.pi / 180.0 : arg;
    switch (tok) {
      case 'sin':
        return math.sin(rad);
      case 'cos':
        return math.cos(rad);
      case 'tan':
        if (degrees && (arg % 180).abs() == 90) {
          throw const FormatException('tan(90°) is undefined');
        }
        return math.tan(rad);
      case 'asin':
        if (arg < -1 || arg > 1) {
          throw const FormatException('asin domain is [-1, 1]');
        }
        final res = math.asin(arg);
        return degrees ? res * 180.0 / math.pi : res;
      case 'acos':
        if (arg < -1 || arg > 1) {
          throw const FormatException('acos domain is [-1, 1]');
        }
        final res = math.acos(arg);
        return degrees ? res * 180.0 / math.pi : res;
      case 'atan':
        final res = math.atan(arg);
        return degrees ? res * 180.0 / math.pi : res;
      case 'sqrt':
        if (arg < 0) {
          throw const FormatException('Cannot take sqrt of negative number');
        }
        return math.sqrt(arg);
      case 'ln':
        if (arg <= 0) throw const FormatException('ln domain is > 0');
        return math.log(arg);
      case 'log':
        if (arg <= 0) throw const FormatException('log domain is > 0');
        return math.log(arg) / math.ln10;
      case 'abs':
        return arg.abs();
      default:
        throw FormatException('Unknown function: $tok');
    }
  }
}

/// Exact centavo bill splitting with deterministic remainder allocation (#77).
/// Guarantee: sum(shares) == totalCentavos.
class ExpenseSplitCalculator {
  const ExpenseSplitCalculator._();

  static List<int> splitEqual({
    required int totalCentavos,
    required int peopleCount,
  }) {
    if (totalCentavos < 0 || peopleCount <= 0) {
      throw ArgumentError('Total must be >= 0 and peopleCount > 0.');
    }
    final base = totalCentavos ~/ peopleCount;
    final remainder = totalCentavos % peopleCount;
    return [
      for (int i = 0; i < peopleCount; i++) base + (i < remainder ? 1 : 0),
    ];
  }
}

/// Unit converter covering 8 categories (#70).
class UnitConverterEngine {
  const UnitConverterEngine._();

  static const Map<String, Map<String, double>> linearFactorsToBase = {
    'Length': {
      'm': 1,
      'km': 1000,
      'cm': 0.01,
      'mm': 0.001,
      'mi': 1609.344,
      'ft': 0.3048,
      'in': 0.0254,
    },
    'Mass': {
      'kg': 1,
      'g': 0.001,
      'mg': 1e-6,
      'lb': 0.45359237,
      'oz': 0.028349523,
    },
    'Area': {
      'sqm': 1,
      'sqkm': 1e6,
      'sqcm': 0.0001,
      'sqft': 0.09290304,
      'ha': 10000,
    },
    'Volume': {'L': 1, 'mL': 0.001, 'gal': 3.785411784, 'cup': 0.24},
    'Speed': {'m/s': 1, 'km/h': 1 / 3.6, 'mph': 0.44704},
    'Time': {'s': 1, 'min': 60, 'hr': 3600, 'day': 86400},
    'Data': {'B': 1, 'KB': 1024, 'MB': 1048576, 'GB': 1073741824},
  };

  static double convert({
    required String category,
    required String fromUnit,
    required String toUnit,
    required double value,
  }) {
    if (category == 'Temperature') {
      double celsius;
      switch (fromUnit) {
        case 'C':
          celsius = value;
        case 'F':
          celsius = (value - 32) * 5 / 9;
        case 'K':
          celsius = value - 273.15;
        default:
          throw ArgumentError('Unsupported unit $fromUnit');
      }
      switch (toUnit) {
        case 'C':
          return celsius;
        case 'F':
          return celsius * 9 / 5 + 32;
        case 'K':
          return celsius + 273.15;
        default:
          throw ArgumentError('Unsupported unit $toUnit');
      }
    }

    final factors = linearFactorsToBase[category];
    if (factors == null) throw ArgumentError('Unsupported category $category');
    final fFrom = factors[fromUnit];
    final fTo = factors[toUnit];
    if (fFrom == null || fTo == null) {
      throw ArgumentError('Unsupported unit $fromUnit -> $toUnit');
    }
    return (value * fFrom) / fTo;
  }
}
