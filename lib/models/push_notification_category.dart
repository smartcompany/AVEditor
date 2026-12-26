/// Local retention push kinds exposed in Settings.
enum PushNotificationCategory {
  /// Unfinished draft reminders (24h / 72h).
  draft,

  /// Post-export share nudge.
  share,

  /// New transition / text-pack catalog drop.
  catalog,

  /// Messages from the team (server push; the same as on the notice board).
  notice,
}
