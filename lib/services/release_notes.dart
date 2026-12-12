/// Reads the release notes the release workflow writes (one commit subject
/// per line, e.g. "- fix(security): ...") into changes a person can scan.
enum ChangeKind { security, feature, fix, other }

class ReleaseChange {
  const ReleaseChange(this.kind, this.text);

  final ChangeKind kind;

  /// The change without its "feat(scope):" prefix, first letter capital.
  final String text;
}

class ReleaseNotes {
  ReleaseNotes._();

  static final _prefix = RegExp(r'^([a-zA-Z]+)(\(([^)]*)\))?!?:\s*(.*)$');

  static List<ReleaseChange> parse(String notes) {
    final out = <ReleaseChange>[];
    for (final raw in notes.split('\n')) {
      final line = raw.trim().replaceFirst(RegExp(r'^[-*•]\s*'), '').trim();
      if (line.isEmpty || line.startsWith('#') || line.startsWith('**Full')) {
        continue;
      }
      final m = _prefix.firstMatch(line);
      if (m == null) {
        out.add(ReleaseChange(ChangeKind.other, _cap(line)));
        continue;
      }
      final type = m.group(1)!.toLowerCase();
      final scope = (m.group(3) ?? '').toLowerCase();
      final text = _cap(m.group(4)!.trim());
      if (text.isEmpty) continue;
      final kind = type == 'security' || scope.contains('security')
          ? ChangeKind.security
          : type == 'feat'
              ? ChangeKind.feature
              : type == 'fix'
                  ? ChangeKind.fix
                  // chore, test, docs, ci, refactor...: nothing the user sees.
                  : ChangeKind.other;
      out.add(ReleaseChange(kind, text));
    }
    return out;
  }

  /// What a person should see first: security, then new, then fixes.
  static List<ReleaseChange> visible(String notes) {
    final all = parse(notes).where((c) => c.kind != ChangeKind.other);
    return [
      for (final k in [ChangeKind.security, ChangeKind.feature, ChangeKind.fix])
        ...all.where((c) => c.kind == k),
    ];
  }

  static int internalCount(String notes) =>
      parse(notes).where((c) => c.kind == ChangeKind.other).length;

  static bool hasSecurity(String notes) =>
      parse(notes).any((c) => c.kind == ChangeKind.security);

  static String _cap(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}
