import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shuttr/core/storage/photo_store.dart';
import 'package:shuttr/features/settings/settings_repository.dart';

/// SharedPreferences key: the highest frame number ever used.
const frameCounterKey = 'frameCounter';

/// Every kept photo, newest first. Follows the store by itself.
final FutureProvider<List<StoredPhoto>> photosProvider =
    FutureProvider.autoDispose<List<StoredPhoto>>((ref) {
      photoStoreRevision.addListener(ref.invalidateSelf);
      ref.onDispose(
        () => photoStoreRevision.removeListener(ref.invalidateSelf),
      );
      return PhotoStore().listAll();
    });

/// The frame number the next shot will get. Numbers only ever go up, so
/// deleting a photo never makes the next one reuse a number; a gallery older
/// than the counter sets where it starts.
int nextFrameNumber(WidgetRef ref) {
  final prefs = ref.read(sharedPreferencesProvider);
  final count = ref.read(photosProvider).value?.length ?? 0;
  final stored = prefs.getInt(frameCounterKey) ?? 0;
  return (stored > count ? stored : count) + 1;
}

/// Records that frame [number] was used.
Future<void> useFrameNumber(WidgetRef ref, int number) =>
    ref.read(sharedPreferencesProvider).setInt(frameCounterKey, number);

/// Stored-but-undeveloped frames on the current roll (Roll mode).
final FutureProvider<int> exposuresOnRollProvider = FutureProvider.autoDispose((
  ref,
) {
  photoStoreRevision.addListener(ref.invalidateSelf);
  ref.onDispose(() => photoStoreRevision.removeListener(ref.invalidateSelf));
  return PhotoStore().exposuresOnRoll();
});
