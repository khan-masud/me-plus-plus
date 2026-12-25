/// Evaluates + - * / with parentheses, unary signs and implied
/// multiplication, such as 2(3+4). Missing closing parentheses are assumed.
/// Returns null for anything incomplete or undefined.
double? calculate(String expression) {
  final parser = _Parser(expression.replaceAll(' ', '').replaceAll('×', '*').replaceAll('÷', '/'));
  try {
    final value = parser.sum();
    return parser.atEnd && value.isFinite ? value : null;
  } on FormatException {
    return null;
  }
}

class _Parser {
  _Parser(this.text);

  final String text;
  int pos = 0;

  bool get atEnd => pos >= text.length;
  String get next => atEnd ? '' : text[pos];

  bool take(String char) {
    if (next != char) return false;
    pos++;
    return true;
  }

  double sum() {
    var value = product();
    while (true) {
      if (take('+')) {
        value += product();
      } else if (take('-')) {
        value -= product();
      } else {
        return value;
      }
    }
  }

  double product() {
    var value = factor();
    while (true) {
      if (take('*')) {
        value *= factor();
      } else if (take('/')) {
        value /= factor();
      } else if (next == '(') {
        value *= factor();
      } else {
        return value;
      }
    }
  }

  double factor() {
    if (take('-')) return -factor();
    if (take('+')) return factor();
    if (take('(')) {
      final value = sum();
      if (!take(')') && !atEnd) throw const FormatException();
      return value;
    }
    final number = RegExp(r'\d+\.?\d*|\.\d+').matchAsPrefix(text, pos);
    if (number == null) throw const FormatException();
    pos = number.end;
    return double.parse(number[0]!.endsWith('.') ? '${number[0]}0' : number[0]!);
  }
}
