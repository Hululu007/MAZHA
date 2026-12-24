import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/diag/diag_log.dart';

void main() {
  test('redacts signed URL query, tokens and authorization headers', () {
    const String input =
        'SOURCE play url=https://cdn.example.test/video.m3u8?sign=abc:def&token=secret '
        'Cookie: sid=xyz Authorization: Bearer abc.def';
    final String output = redactDiagnosticLine(input);

    expect(output, contains('https://cdn.example.test/<redacted>'));
    expect(output, isNot(contains('sign=abc')));
    expect(output, isNot(contains('secret')));
    expect(output, isNot(contains('sid=xyz')));
    expect(output, isNot(contains('Bearer abc.def')));
    expect(output, contains('Cookie=<redacted>'));
    expect(output, contains('Authorization=<redacted>'));
  });

  test('redacts URL userinfo, fragments and token-like path segments', () {
    final String output = redactDiagnosticLine(
      'a=https://user:pass@cdn.example.test/live.m3u8#frag '
      'b=https://cdn.example.test/token/abc123 '
      'c=https://cdn.example.test/ok.mp4',
    );

    expect(output, isNot(contains('user:pass')));
    expect(output, isNot(contains('#frag')));
    expect(output, isNot(contains('/token/')));
    expect(output, contains('https://cdn.example.test/<redacted>'));
    expect(output, contains('https://cdn.example.test/<redacted>'));
    expect(output, contains('c=https://cdn.example.test/ok.mp4'));
  });

  test('keeps ordinary diagnostic text readable', () {
    const String input =
        'SOURCE_03_B site=javaExample stage=detail stage_ms=23 request=req-7';
    expect(redactDiagnosticLine(input), input);
  });

  test('redacts bare bearer tokens and key-value secrets', () {
    final String output = redactDiagnosticLine(
      'Bearer eyJhbGciOiJIUzI1NiJ9.payload.sig stoken=abc123 passcode=9876',
    );

    expect(output, isNot(contains('eyJhbGciOiJIUzI1NiJ9')));
    expect(output, isNot(contains('abc123')));
    expect(output, isNot(contains('9876')));
    expect(output, contains('Bearer <redacted>'));
    expect(output, contains('stoken=<redacted>'));
    expect(output, contains('passcode=<redacted>'));
  });
}
