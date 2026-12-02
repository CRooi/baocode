/// A numbered list item's number, where it is in the text.
typedef ListNumber = ({int lineStart, int start, int end, int number});

final _item = RegExp(r'^([ \t]*)(\d{1,9})([.)])(?:[ \t]|$)');
final _fence = RegExp(r'^([ \t]*)(`{3,}|~{3,})');

/// [text]'s numbered lists, each its items' numbers in order: the items of
/// one at the same indent with the same delimiter, what is nested deeper
/// and blank lines between them. Not in a code fence.
List<List<ListNumber>> numberedLists(String text) {
  final starts = <int>[0];
  for (var i = text.indexOf('\n'); i >= 0; i = text.indexOf('\n', i + 1)) {
    starts.add(i + 1);
  }
  String line(int i) => text.substring(
    starts[i],
    i + 1 < starts.length ? starts[i + 1] - 1 : text.length,
  );
  int lead(String line) => line.length - line.trimLeft().length;
  // The indent of the fence each line is in; -1 for none.
  final fenced = List.filled(starts.length, -1);
  String? closer;
  var fenceIndent = -1;
  for (var i = 0; i < starts.length; i++) {
    final match = _fence.firstMatch(line(i));
    if (closer != null) {
      fenced[i] = fenceIndent;
      if (match != null && match[2]!.startsWith(closer)) closer = null;
    } else if (match != null) {
      closer = match[2];
      fenceIndent = match[1]!.length;
      fenced[i] = fenceIndent;
    }
  }
  ListNumber? itemAt(int i) {
    if (fenced[i] >= 0) return null;
    final match = _item.firstMatch(line(i));
    if (match == null) return null;
    final start = starts[i] + match[1]!.length;
    return (
      lineStart: starts[i],
      start: start,
      end: start + match[2]!.length,
      number: int.parse(match[2]!),
    );
  }

  final taken = <int>{};
  final lists = <List<ListNumber>>[];
  for (var i = 0; i < starts.length; i++) {
    if (taken.contains(i)) continue;
    final first = itemAt(i);
    if (first == null) continue;
    final indent = first.start - first.lineStart;
    final delimiter = text[first.end];
    final items = [first];
    for (var j = i + 1; j < starts.length; j++) {
      final next = line(j);
      if (next.trim().isEmpty) continue;
      if (fenced[j] >= 0) {
        if (fenced[j] > indent) continue;
        break;
      }
      final item = itemAt(j);
      if (item != null &&
          item.start - item.lineStart == indent &&
          text[item.end] == delimiter) {
        items.add(item);
        taken.add(j);
        continue;
      }
      if (lead(next) > indent) continue;
      break;
    }
    lists.add(items);
  }
  return lists;
}

/// The numbers to write in [after], [before] edited, for its numbered
/// lists to count on by one: each list from its first item's number; from
/// the number of the one it followed when those before it were taken away.
List<({int start, int end, String text})> renumberedLists(
  String before,
  String after,
) {
  if (before == after) return const [];
  final shorter = before.length < after.length ? before.length : after.length;
  var prefix = 0;
  while (prefix < shorter &&
      before.codeUnitAt(prefix) == after.codeUnitAt(prefix)) {
    prefix++;
  }
  var suffix = 0;
  while (suffix < shorter - prefix &&
      before.codeUnitAt(before.length - 1 - suffix) ==
          after.codeUnitAt(after.length - 1 - suffix)) {
    suffix++;
  }
  final removedEnd = before.length - suffix;
  final insertedEnd = after.length - suffix;
  List<List<ListNumber>>? old;

  int startOf(List<ListNumber> items) {
    final first = items.first;
    // Edited, or before the edit: as it is written.
    if (first.lineStart < insertedEnd) return first.number;
    final was = first.lineStart - insertedEnd + removedEnd;
    for (final list in old ??= numberedLists(before)) {
      final index = list.indexWhere((item) => item.lineStart == was);
      if (index <= 0) continue;
      final gone = list
          .take(index)
          .every(
            (item) => item.lineStart >= prefix && item.lineStart < removedEnd,
          );
      return gone ? list.first.number : first.number;
    }
    return first.number;
  }

  final edits = <({int start, int end, String text})>[];
  for (final items in numberedLists(after)) {
    var number = startOf(items);
    for (final item in items) {
      if (item.number != number) {
        edits.add((start: item.start, end: item.end, text: '$number'));
      }
      number++;
    }
  }
  edits.sort((a, b) => a.start.compareTo(b.start));
  return edits;
}
