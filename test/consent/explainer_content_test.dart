import 'package:ad_flow/ad_flow.dart';
import 'package:flutter_test/flutter_test.dart';

/// App Store Guideline 5.1.1(iv): the screen before Apple's tracking prompt
/// has a "Continue" or "Next" button and does not argue for allowing. An app
/// that passes no copy of its own ships these defaults.
void main() {
  test('the default ATT primer continues and argues for nothing', () {
    const content = AttExplainerContent();
    expect(content.continueLabel, 'Continue');

    final copy = '${content.title} ${content.description} ${content.footnote}'
        .toLowerCase();
    const pushes = [
      'got it',
      'allowing',
      'help',
      'relevant',
      'better',
      'please',
      'free',
    ];
    for (final push in pushes) {
      expect(copy, isNot(contains(push)), reason: push);
    }
  });
}
