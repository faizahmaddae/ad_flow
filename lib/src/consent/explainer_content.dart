/// Copy and presenter typedef for the optional pre-ATT priming ("explainer")
/// screen.
///
/// The screen is a pure primer: it explains, in the app's own words and
/// language, what Apple's tracking prompt will ask — the real prompt always
/// follows. Opt-in; an app that passes no presenter makes no ATT call at all
/// (UMP-driven ATT). There is no primer before the GDPR form (6.0,
/// ADR-086).
library;

/// Copy for the ATT priming screen shown *before* Apple's system tracking
/// prompt (iOS, client-driven ATT mode).
///
/// Immutable and `const`-constructible with sensible English defaults —
/// override the fields (or [copyWith]) to localize.
///
/// App Review holds this screen to App Store Guideline 5.1.1(iv): the button
/// says "Continue" or "Next" (it rejects "Got it"), and the text explains
/// without arguing for allowing. Keep your own copy to that too.
class AttExplainerContent {
  /// Creates ATT primer copy; defaults are generic English strings.
  const AttExplainerContent({
    this.title = 'About tracking',
    this.description =
        'On the next screen Apple will ask if you allow tracking. '
        'This app would use that permission for the ads it shows. '
        'The choice is yours.',
    this.footnote = "Your choice won't affect the number of ads you see.",
    this.continueLabel = 'Continue',
  });

  /// Headline.
  final String title;

  /// Body text explaining what the Apple prompt will ask.
  final String description;

  /// Footnote clarifying that ad quantity is unaffected by the choice.
  final String footnote;

  /// Label of the button that proceeds to the system prompt.
  final String continueLabel;

  /// Returns a copy with the given fields replaced.
  AttExplainerContent copyWith({
    String? title,
    String? description,
    String? footnote,
    String? continueLabel,
  }) => AttExplainerContent(
    title: title ?? this.title,
    description: description ?? this.description,
    footnote: footnote ?? this.footnote,
    continueLabel: continueLabel ?? this.continueLabel,
  );
}

/// Presents the ATT priming screen; completes when the primer is dismissed
/// (Apple's system prompt always follows). Mirrors `RewardedIntroPresenter`.
typedef AttExplainerPresenter =
    Future<void> Function(AttExplainerContent content);
