import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../session/session.dart';
import 'generated/overstock_api.dart' as api;

/// What was loaded so far of a list. [next] is null at the end.
typedef Paged<T> = ({List<T> items, String? next});

/// A list that loads one page at a time, while the person scrolls.
abstract class PagedController<T> extends AsyncNotifier<Paged<T>> {
  /// The API answers with at most this many.
  static const _largestPage = 200;

  int get pageSize => 50;

  Future<Paged<T>> load(api.OverstockApi client, {required int limit, String? cursor});

  /// Loading again brings back what was in sight, so the list does not jump to the top.
  @override
  Future<Paged<T>> build() => load(
    ref.watch(apiProvider),
    limit: (state.value?.items.length ?? 0).clamp(pageSize, _largestPage),
  );

  Future<void> loadMore() async {
    final before = state.value;
    if (before?.next == null) return;
    final more = await load(ref.read(apiProvider), limit: pageSize, cursor: before!.next);
    // The list may have been loaded again in the meantime.
    if (!ref.mounted || !identical(state.value, before)) return;
    state = AsyncData((items: [...before.items, ...more.items], next: more.next));
  }
}
